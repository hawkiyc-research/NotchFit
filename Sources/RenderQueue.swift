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

    /// Drops the records of the given files (one save for the whole batch).
    func remove(_ names: [String]) {
        var changed = false
        for name in names where records.removeValue(forKey: name) != nil { changed = true }
        if changed { save() }
    }

    /// Names of records whose processed file is gone (removed by hand, or by an older version).
    func orphanedNames(existingIn folder: URL) -> [String] {
        records.keys.filter { !FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }
    }

    private func save() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(records) else { return }
        do { try data.write(to: url, options: .atomic) } catch { Log.error("cannot save registry: \(error)") }
    }
}
