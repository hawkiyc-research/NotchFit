import Foundation

/// Bounded, de-duplicating render pool. Rendering is CPU-bound and runs in native code (ImageIO / Core
/// Graphics) that does not hold any interpreter lock, so threads give real parallelism here.
/// All public methods must be called on the main thread; completions are delivered on the main thread.
final class RenderQueue {
    enum Priority { case visible, background }

    private let queue = OperationQueue()
    private var waiting: [String: [(Result<URL, Error>) -> Void]] = [:]
    private let maxPending: Int
    let workers: Int

    /// Worker count: detected cores minus the reserved cores (default 6), capped by a memory budget.
    /// One render holds the screen canvas, the decoded picture and the encoder buffers; 400 MB per worker is
    /// a deliberately high estimate (a 4112x2658 canvas is 44 MB, a 45-megapixel picture decoded at full size
    /// for Center/Tile is about 180 MB). The budget is a quarter of physical memory.
    static func workerCount(reservedCores: Int) -> (count: Int, reason: String) {
        let cores = ProcessInfo.processInfo.activeProcessorCount
        let byCores = max(1, cores - reservedCores)
        let perWorker: UInt64 = 400 << 20
        let budget = ProcessInfo.processInfo.physicalMemory / 4
        let byMemory = max(1, Int(budget / perWorker))
        let count = min(byCores, byMemory)
        let reason = "cores=\(cores) reserved=\(reservedCores) byCores=\(byCores) memGB=\(ProcessInfo.processInfo.physicalMemory >> 30) byMemory=\(byMemory)"
        return (count, reason)
    }

    init(workers: Int, maxPending: Int = 64) {
        self.workers = max(1, workers)
        self.maxPending = maxPending
        queue.maxConcurrentOperationCount = self.workers
        queue.qualityOfService = .userInitiated
        queue.name = "notchfit.render"
    }

    /// File names of renders that are queued or running.
    var pendingFileNames: Set<String> { Set(waiting.keys) }

    func submit(_ job: RenderJob, priority: Priority, completion: @escaping (Result<URL, Error>) -> Void) {
        let key = job.fileName
        if waiting[key] != nil {             // already rendering this exact file
            waiting[key]?.append(completion)
            return
        }
        guard waiting.count < maxPending else {  // backpressure: drop background work when saturated
            Log.error("render queue full (\(maxPending)); skipped \(URL(fileURLWithPath: job.original).lastPathComponent)")
            completion(.failure(RenderError.encodeFailed("queue full")))
            return
        }
        waiting[key] = [completion]
        let op = BlockOperation { [weak self] in
            let start = Date()
            let result = Result { try Renderer.render(job, into: AppPaths.generated) }
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            DispatchQueue.main.async {
                switch result {
                case .success(let url): Log.info("rendered \(url.lastPathComponent) from \(URL(fileURLWithPath: job.original).lastPathComponent) [\(job.placement.rawValue), \(job.fitBelowBar ? "below bar" : "under bar"), \(ms) ms]")
                case .failure(let e): Log.error("render failed for \(job.original): \(e)")
                }
                let callbacks = self?.waiting.removeValue(forKey: key) ?? []
                callbacks.forEach { $0(result) }
            }
        }
        op.queuePriority = priority == .visible ? .veryHigh : .low
        queue.addOperation(op)
    }
}

/// Remembers, for every processed file, which original and settings it came from (JSON in Application Support).
final class Registry {
    struct Record: Codable {
        var intent: Intent
        var applied: Applied
        /// Placement identifier the wallpaper store showed right after this app set the file; a different
        /// identifier later means the user changed the placement in System Settings.
        var appliedStoreID: String?
        /// When the file was last set; decides which records of deleted files are kept.
        var used: Date?
        /// SHA-256 of the processed file and of the photo it was made from.
        var digest: String?
        var originalDigest: String?
        /// The processed file has a lasting entry in "Your Photos" (see PhotoList).
        var kept: Bool?
        /// The photo's own entry in "Your Photos" has been replaced by the processed file.
        var replaced: Bool?
    }

    private var records: [String: Record] = [:]
    private let url: URL

    init(url: URL = AppPaths.registry) {
        self.url = url
        if let data = try? Data(contentsOf: url), let r = try? JSONDecoder().decode([String: Record].self, from: data) {
            records = r
        }
    }

    subscript(name: String) -> Record? {
        get { records[name] }
        set {
            records[name] = newValue
            save()
        }
    }

    /// Changes a record if there is one.
    func update(_ name: String, _ change: (inout Record) -> Void) {
        guard var record = records[name] else { return }
        change(&record)
        self[name] = record
    }

    /// The processed file with this content.
    func name(forDigest digest: String) -> String? { records.first { $0.value.digest == digest }?.key }

    var namesWithoutDigest: [String] { records.filter { $0.value.digest == nil }.map(\.key) }

    /// Rebuilds missing records from the source each processed file carries (see SourceTag). Returns their names.
    func recover(from folder: URL) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        var found: [String] = []
        for name in names where Cleanup.isProcessedFileName(name) && records[name] == nil {
            let file = folder.appendingPathComponent(name)
            guard let info = SourceTag.read(file) else { continue }
            let modified = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
            records[name] = Record(intent: info.intent, applied: Applied.forIntent(info.intent), appliedStoreID: nil,
                                   used: modified, originalDigest: info.originalDigest)
            found.append(name)
        }
        if !found.isEmpty { save() }
        return found
    }

    /// The most recently used record of a photo, by the photo's content.
    func latest(originalDigest: String) -> (name: String, record: Record)? {
        records.filter { $0.value.originalDigest == originalDigest }
            .max { ($0.value.used ?? .distantPast) < ($1.value.used ?? .distantPast) }
            .map { ($0.key, $0.value) }
    }

    func latest(originalPath: String) -> (name: String, record: Record)? {
        records.filter { $0.value.intent.original == originalPath }
            .max { ($0.value.used ?? .distantPast) < ($1.value.used ?? .distantPast) }
            .map { ($0.key, $0.value) }
    }

    /// Marks the photo's own entry in "Your Photos" as replaced (or not) for every record of that photo.
    func setReplaced(originalDigest: String, _ value: Bool) {
        for (name, record) in records where record.originalDigest == originalDigest { records[name]?.replaced = value ? true : nil }
        save()
    }

    func updateAll(_ change: (String, inout Record) -> Void) {
        for name in records.keys { change(name, &records[name]!) }
        save()
    }

    var allNames: [String] { Array(records.keys) }

    /// Whether the photo's own entry in "Your Photos" has already been replaced.
    func isReplaced(originalDigest: String) -> Bool {
        records.values.contains { $0.originalDigest == originalDigest && $0.replaced == true }
    }

    func originalIsListed(_ path: String) {
        for (name, record) in records where record.intent.original == path && record.replaced == true { records[name]?.replaced = nil }
        save()
    }

    /// Files offered in "Your Photos", most recently used first.
    func keptNames(limit: Int) -> Set<String> {
        let kept = records.filter { $0.value.kept == true }.sorted { ($0.value.used ?? .distantPast) > ($1.value.used ?? .distantPast) }
        return Set(kept.prefix(limit).map(\.key))
    }

    /// Records outlive their files: System Settings may still offer a deleted processed picture, and the record
    /// is the only way back to the photo. Only the `limit` most recently used of those are kept.
    /// Returns the number dropped.
    func prune(existingIn folder: URL, keeping keep: Set<String>, limit: Int) -> Int {
        let gone = records.filter { name, _ in
            !keep.contains(name) && !FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path)
        }
        guard gone.count > limit else { return 0 }
        let drop = gone.sorted { ($0.value.used ?? .distantPast) > ($1.value.used ?? .distantPast) }.dropFirst(limit)
        drop.forEach { records.removeValue(forKey: $0.key) }
        save()
        return drop.count
    }

    /// For batches on copies (see `batchOnly`): records change in memory only.
    var readOnly = false

    private func save() {
        guard !readOnly else { return }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(records) else { return }
        do { try data.write(to: url, options: .atomic) } catch { Log.error("cannot save registry: \(error)") }
    }
}
