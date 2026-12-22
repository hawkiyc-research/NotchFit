import AppKit

/// Changes every desktop and all of "Your Photos" in one go: to processed versions, or back to the user's photos.
///
/// Apps can set only the wallpaper of the Space on screen, so this edits the files in which macOS records wallpapers
/// (see SystemFiles) and restarts macOS's wallpaper programs once. Both files are backed up first, read back
/// afterwards, and put back if macOS did not take the change. If nothing needs to change, nothing is written.
/// Without permission for the list, only the desktops are changed. Main-thread only.
final class Batch {
    enum Direction: Equatable {
        /// With `findLost`, photos that NotchFit processed before and that are missing from the list are added again.
        case processed(findLost: Bool)
        case originals
    }

    struct Report {
        var desktops = 0            // desktops on connected screens that changed
        var replaced = 0            // entries of the list that now show the other version
        var added = 0, removed = 0
        var listError: String?
        /// Pictures left as they are because the photo's file is gone.
        var photosGone: [String] = []
        var changed = false
    }

    private typealias Path = DesktopStoreEditor.Path

    private enum Kind {
        case photo(String)                         // the user's own picture, by content
        case processed(String, Registry.Record?)   // a NotchFit file, by name
        case unreadable
    }

    /// Contents of both files at one moment.
    private struct Snapshot {
        var storeData: Data
        var root: [String: Any]
        var listData: Data?
        var entries: [YourPhotos.Entry] = []
        var listError: String?
    }

    private enum Row { case keep(Any), new(URL, Date) }

    private struct Work {
        var report = Report()
        var desktops: [Path: (from: URL, to: URL)] = [:]
        var rows: [Row] = []
        var listChanges = false
        /// System copies of entries that leave the list.
        var oldCopies: [URL] = []
        var jobs: [String: (job: RenderJob, intent: Intent)] = [:]
    }

    private let registry: Registry
    private let hashes: ContentHashes
    private let renders: RenderQueue
    private let settings: Settings
    private let files: SystemFiles
    private let maxTries = 3
    private let verifyTime: TimeInterval = 8
    private(set) var running = false
    /// Without the user's permission the list is not touched, not even to read it: macOS would show its own prompt.
    var mayUseList: () -> Bool = { true }

    init(registry: Registry, hashes: ContentHashes, renders: RenderQueue, settings: Settings, files: SystemFiles = SystemFiles()) {
        self.registry = registry
        self.hashes = hashes
        self.renders = renders
        self.settings = settings
        self.files = files
    }

    func run(_ direction: Direction, completion: @escaping (Result<Report, Error>) -> Void) {
        guard !running else { return }
        running = true
        attempt(direction, 1) { [weak self] result in
            self?.running = false
            switch result {
            case .success(let r):
                Log.info("batch \(direction): \(r.changed ? "done" : "nothing to change"); \(r.desktops) desktop(s); list: \(r.replaced) replaced, \(r.added) added, \(r.removed) removed"
                         + (r.listError.map { "; list not changed: \($0)" } ?? "") + (r.photosGone.isEmpty ? "" : "; photo gone: \(r.photosGone.joined(separator: ", "))"))
            case .failure(let e): Log.error("batch \(direction) failed: \(e)")
            }
            completion(result)
        }
    }

    private func attempt(_ direction: Direction, _ number: Int, _ completion: @escaping (Result<Report, Error>) -> Void) {
        prepare(direction) { [self] result in
            switch result {
            case .failure(let e): completion(.failure(e))
            case .success(let (snapshot, work)):
                do {
                    guard let now = read(), now.storeData == snapshot.storeData || sameTargets(now, work),
                          now.entries.map(\.source) == snapshot.entries.map(\.source) else { throw SystemFiles.Failure.changedMeanwhile }
                    try commit(work, now) { result in
                        if case .success = result, work.report.listError == nil { self.recordList(work, direction) }
                        completion(result)
                    }
                } catch SystemFiles.Failure.changedMeanwhile where number < maxTries {
                    Log.info("the wallpaper settings changed while the batch was prepared; starting again")
                    attempt(direction, number + 1, completion)
                } catch { completion(.failure(error)) }
            }
        }
    }

    /// Which versions the list now offers, for the changes the Controller makes later.
    private func recordList(_ work: Work, _ direction: Direction) {
        let listed = direction == .originals ? [] : Set(work.jobs.keys)
        registry.updateAll { name, r in
            r.kept = listed.contains(name) ? true : nil
            r.replaced = listed.contains(name) ? true : nil
        }
    }

    // MARK: - Reading

    private func read() -> Snapshot? {
        guard let data = try? Data(contentsOf: files.store), let root = DesktopStoreEditor.root(data) else { return nil }
        var s = Snapshot(storeData: data, root: root)
        guard mayUseList() else { s.listError = "no permission for the folder"; return s }
        do {
            let list = try Data(contentsOf: files.list)
            switch YourPhotos.parse(list) {
            case .success(let e): s.listData = list; s.entries = e
            case .failure(let e): s.listError = e.description
            }
        } catch { s.listError = error.localizedDescription }
        return s
    }

    private func sameTargets(_ now: Snapshot, _ work: Work) -> Bool {
        let shown = Dictionary(DesktopStoreEditor.pictures(now.root).map { ($0.path, $0.choice.url!) }, uniquingKeysWith: { a, _ in a })
        return work.desktops.allSatisfy { shown[$0.key] == $0.value.from }
    }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
    private func file(_ name: String) -> URL { AppPaths.generated.appendingPathComponent(name).standardizedFileURL }

    /// What a picture is. The content decides; the mark covers copies saved by other programs, the location covers
    /// files that are gone.
    private func classify(content: URL?, source: URL) -> Kind {
        var digest: String?
        if let content, case .known(let d) = hashes.lookup(content) { digest = d }
        if let digest, let name = registry.name(forDigest: digest) { return .processed(name, registry[name]) }
        if let name = AppPaths.isGenerated(source) ? source.lastPathComponent : content.flatMap(ProcessedMark.name(in:)) {
            return .processed(name, registry[name])
        }
        return digest.map { .photo($0) } ?? .unreadable
    }

    /// The photo a processed file was made from: its file if that is still there, and its content.
    private func photo(of record: Registry.Record) -> (url: URL?, digest: String?) {
        let url = URL(fileURLWithPath: record.intent.original).standardizedFileURL
        if case .known(let d) = hashes.lookup(url) { return (url, d) }
        return (nil, record.originalDigest)
    }

    // MARK: - Working out the change

    private func prepare(_ direction: Direction, completion: @escaping (Result<(Snapshot, Work), Error>) -> Void) {
        guard let snapshot = read() else { completion(.failure(SystemFiles.Failure.unknownFormat("the desktop store"))); return }
        let pictures = DesktopStoreEditor.pictures(snapshot.root)
        let unhashed = registry.namesWithoutDigest.map(file).filter(exists)
        let records = registry.allNames.compactMap { registry[$0] }
        let shown = Set(pictures.compactMap(\.choice.url)).filter(exists)
        hashes.compute(Array(shown) + snapshot.entries.compactMap(\.content) + unhashed
                       + records.map { URL(fileURLWithPath: $0.intent.original).standardizedFileURL }) { [self] in
            for f in unhashed { if case .known(let d) = hashes.lookup(f) { registry.update(f.lastPathComponent) { $0.digest = d } } }
            tagUntaggedFiles()
            switch direction {
            case .originals:
                completion(.success((snapshot, workBack(snapshot, pictures))))
            case .processed(let findLost):
                let work = workForward(snapshot, pictures, findLost: findLost)
                render(Array(work.jobs.values)) { failed in
                    completion(failed.isEmpty ? .success((snapshot, work)) : .failure(failed[0]))
                }
            }
        }
    }

    /// Processed files made by versions that did not store the source with the file get it now.
    private func tagUntaggedFiles() {
        for name in registry.allNames {
            guard let r = registry[name], exists(file(name)), SourceTag.read(file(name)) == nil, let d = photo(of: r).digest else { continue }
            SourceTag.write(.init(intent: r.intent, originalDigest: d), to: file(name))
        }
    }

    private func workBack(_ s: Snapshot, _ pictures: [DesktopStoreEditor.Entry]) -> Work {
        var work = Work()
        work.report.listError = s.listError
        var gone = Set<String>()
        for e in pictures {
            guard let url = e.choice.url, case .processed(_, let r?) = classify(content: exists(url) ? url : nil, source: url) else { continue }
            if let original = photo(of: r).url { work.desktops[e.path] = (url, original) } else { gone.insert(r.intent.original) }
        }
        var seen = Set<String>()
        for e in s.entries {
            switch classify(content: e.content, source: e.source) {
            case .processed(_, let r?):
                let p = photo(of: r)
                guard let url = p.url, let d = p.digest else { gone.insert(r.intent.original); work.rows.append(.keep(e.raw)); continue }
                drop(e, &work)
                if seen.insert(d).inserted { work.rows.append(.new(url, e.added ?? Date())); work.report.replaced += 1 } else { work.report.removed += 1 }
            case .photo(let d):
                if seen.insert(d).inserted { work.rows.append(.keep(e.raw)) } else { drop(e, &work); work.report.removed += 1 }
            case .processed(let name, nil) where AppPaths.isGenerated(e.source) && !exists(e.source):
                Log.info("list entry \(name) has neither its file nor a known photo; removed")
                drop(e, &work)
                work.report.removed += 1
            default: work.rows.append(.keep(e.raw))
            }
        }
        work.report.desktops = countLive(work.desktops.keys, s.root)
        work.report.photosGone = gone.map { ($0 as NSString).lastPathComponent }.sorted()
        return work
    }

    private func drop(_ e: YourPhotos.Entry, _ work: inout Work) {
        work.listChanges = true
        if let c = e.copy, c.deletingLastPathComponent().standardizedFileURL.path == files.copies.standardizedFileURL.path { work.oldCopies.append(c) }
    }

    private struct Live { let geo: ScreenGeometry, spaces: [String] }

    private func liveScreens(managedOnly: Bool) -> [Live] {
        guard let spaces = SpaceTracker.shared.snapshot() else { return [] }
        return NSScreen.screens.compactMap { s in
            guard let g = Screens.geometry(for: s, settings: settings), !managedOnly || settings.manages(g), let ds = spaces[g.uuid] else { return nil }
            return Live(geo: g, spaces: ds.all)
        }
    }

    private func countLive<S: Sequence>(_ paths: S, _ root: [String: Any]) -> Int where S.Element == Path {
        let changed = Set(paths)
        return liveScreens(managedOnly: false).reduce(0) { n, l in
            n + l.spaces.filter { changed.contains(DesktopStoreEditor.path(root, space: $0, display: l.geo.uuid)) }.count
        }
    }

    private func workForward(_ s: Snapshot, _ pictures: [DesktopStoreEditor.Entry], findLost: Bool) -> Work {
        var work = Work()
        work.report.listError = s.listError
        var gone = Set<String>()
        let screens = liveScreens(managedOnly: true)
        let choices = Dictionary(pictures.map { ($0.path, $0.choice) }, uniquingKeysWith: { a, _ in a })
        let mainDisplay = Screens.uuid(CGMainDisplayID())

        // 1. The desktops, and what macOS gives to new ones.
        var styles: [String: Intent] = [:]   // by photo content; the first screen decides
        var style: Intent?
        for l in screens {
            var paths = l.spaces.map { DesktopStoreEditor.path(s.root, space: $0, display: l.geo.uuid) }
            paths.append(["Displays", l.geo.uuid])
            if l.geo.uuid == mainDisplay { paths += l.spaces.map { ["Spaces", $0, "Default"] } + [["SystemDefault"]] }
            for path in paths where work.desktops[path] == nil {
                guard let c = choices[path], let url = c.url else { continue }
                let intent: Intent, digest: String
                switch classify(content: exists(url) ? url : nil, source: url) {
                case .processed(_, let r?):
                    let p = photo(of: r)
                    guard p.url != nil, let d = p.digest else { gone.insert(r.intent.original); continue }
                    (intent, digest) = (r.intent, d)
                case .photo(let d):
                    guard let placement = Placement.fromStoreID(c.placementID), canProcess(url) else { continue }
                    (intent, digest) = (Intent(original: url.path, placement: placement, fill: c.fill ?? .black), d)
                default: continue
                }
                let job = RenderJob.make(intent, originalDigest: digest, l.geo, settings)
                work.jobs[job.fileName] = (job, intent)
                style = style ?? intent
                styles[digest] = styles[digest] ?? intent
                if url.standardizedFileURL != file(job.fileName) { work.desktops[path] = (url, file(job.fileName)) }
            }
        }
        work.report.desktops = countLive(work.desktops.keys, s.root)

        // 2. The list, for the screen whose pictures it offers.
        guard s.listData != nil, let geo = (screens.first { $0.geo.isBuiltIn } ?? screens.first)?.geo else { return work }
        let lastUsed = registry.allNames.compactMap { registry[$0] }.max { ($0.used ?? .distantPast) < ($1.used ?? .distantPast) }?.intent
        func processed(_ url: URL, _ digest: String) -> URL {
            // A photo NotchFit never showed is laid out like the desktops are.
            var intent = styles[digest] ?? registry.latest(originalDigest: digest)?.record.intent
                ?? Intent(original: url.path, placement: (style ?? lastUsed)?.placement ?? .fill, fill: (style ?? lastUsed)?.fill ?? .black)
            intent.original = url.path
            let job = RenderJob.make(intent, originalDigest: digest, geo, settings)
            if work.jobs[job.fileName] == nil { work.jobs[job.fileName] = (job, intent) }
            return file(job.fileName)
        }
        var seen = Set<String>()
        for e in s.entries {
            let url: URL, digest: String
            switch classify(content: e.content, source: e.source) {
            case .photo(let d):
                // The chosen file may be gone while macOS still has its copy; NotchFit could not put it back later.
                guard exists(e.source), canProcess(e.source) else { work.rows.append(.keep(e.raw)); continue }
                (url, digest) = (e.source.standardizedFileURL, d)
            case .processed(let name, let r):
                let p = r.map(photo(of:))
                guard let u = p?.url, let d = p?.digest else {
                    if let r { gone.insert(r.intent.original) }
                    if exists(e.source) || !AppPaths.isGenerated(e.source) { work.rows.append(.keep(e.raw)) }
                    else { Log.info("list entry \(name) has neither its file nor a known photo; removed"); drop(e, &work); work.report.removed += 1 }
                    continue
                }
                (url, digest) = (u, d)
            case .unreadable: work.rows.append(.keep(e.raw)); continue
            }
            guard seen.insert(digest).inserted else { drop(e, &work); work.report.removed += 1; continue }
            let target = processed(url, digest)
            let lasting = e.owner == nil || e.owner!.hasPrefix("com.apple.")
            if e.source == target, lasting, e.copy.map(exists) == true { work.rows.append(.keep(e.raw)); continue }
            drop(e, &work)
            work.rows.append(.new(target, e.added ?? Date()))
            work.report.replaced += 1
        }
        // Photos on the desktops always belong in the list; earlier ones only when repairing what older versions lost.
        var lost = styles.map { (URL(fileURLWithPath: $0.value.original).standardizedFileURL, $0.key) }
        if findLost { lost += registry.allNames.compactMap { registry[$0].map(photo(of:)) }.compactMap { p in p.url.flatMap { u in p.digest.map { (u, $0) } } } }
        for (url, digest) in lost.sorted(by: { $0.0.path < $1.0.path }) where canProcess(url) && seen.insert(digest).inserted {
            work.rows.append(.new(processed(url, digest), Date()))
            work.listChanges = true
            work.report.added += 1
        }
        work.report.photosGone = gone.map { ($0 as NSString).lastPathComponent }.sorted()
        return work
    }

    private func canProcess(_ url: URL) -> Bool { Originals.isUsable(url) && Originals.frameCount(url) == 1 }

    /// Renders with a bounded number of jobs under way, so that a long list never fills the queue.
    private func render(_ jobs: [(job: RenderJob, intent: Intent)], completion: @escaping ([Error]) -> Void) {
        var waiting = jobs.map(\.job).filter { !exists(file($0.fileName)) }, active = 0, failed: [Error] = []
        if !waiting.isEmpty { Log.info("batch: making \(waiting.count) processed picture(s) with \(renders.workers) worker(s)") }
        func finish() {
            let made = jobs.map { file($0.job.fileName) }
            hashes.compute(made) { [self] in
                for (job, intent) in jobs {
                    guard case .known(let digest) = hashes.lookup(file(job.fileName)) else { continue }
                    var r = registry[job.fileName] ?? Registry.Record(intent: intent, applied: Applied.forIntent(intent), used: Date())
                    (r.digest, r.originalDigest, r.intent) = (digest, job.originalDigest, intent)
                    (r.applied, r.appliedStoreID) = (Applied.forIntent(intent), nil)
                    registry[job.fileName] = r
                }
                completion(failed)
            }
        }
        func next() {
            while active < renders.workers, let job = waiting.popLast() {
                active += 1
                renders.submit(job, priority: .visible) { result in
                    active -= 1
                    if case .failure(let e) = result { failed.append(e) }
                    next()
                }
            }
            if active == 0 && waiting.isEmpty { finish() }
        }
        next()
    }

    // MARK: - Changing the files

    private func commit(_ work: Work, _ now: Snapshot, completion: @escaping (Result<Report, Error>) -> Void) throws {
        var report = work.report
        guard !work.desktops.isEmpty || work.listChanges else { completion(.success(report)); return }
        guard let root = DesktopStoreEditor.replacing(now.root, work.desktops.mapValues(\.to)), let store = DesktopStoreEditor.data(root) else {
            throw SystemFiles.Failure.unknownFormat("the desktop store")
        }
        try files.backUp(store: now.storeData, list: now.listData)

        var newCopies: [URL] = [], list: Data?
        func undoCopies() { newCopies.forEach { try? FileManager.default.removeItem(at: $0) } }
        do {
            if work.listChanges, let listData = now.listData {
                var rows: [Any] = []
                for row in work.rows {
                    switch row {
                    case .keep(let raw): rows.append(raw)
                    case .new(let url, let added):
                        let copy = files.copies.appendingPathComponent(UUID().uuidString + "." + url.pathExtension)
                        // On APFS this shares the data with the original and takes no extra space.
                        do { try FileManager.default.copyItem(at: url, to: copy) } catch { throw SystemFiles.Failure.cannotWrite("copy of \(url.lastPathComponent): \(error.localizedDescription)") }
                        newCopies.append(copy)
                        guard let data = YourPhotos.row(source: url, copy: copy, added: added) else { throw SystemFiles.Failure.cannotWrite("entry for \(url.lastPathComponent)") }
                        rows.append(data)
                    }
                }
                guard let data = YourPhotos.replacing(listData, with: rows) else { throw SystemFiles.Failure.unknownFormat("the list") }
                list = data
            }
            try write(store: work.desktops.isEmpty ? nil : store, list: list)
        } catch {
            undoCopies()
            try? write(store: now.storeData, list: list == nil ? nil : now.listData)
            throw error
        }
        files.reload(list != nil)

        let wanted = list.flatMap { try? YourPhotos.parse($0).get().map(\.source) }
        var rewritten = false
        let start = Date()
        func problem() -> String? {
            guard let s = read() else { return "the desktop store cannot be read" }
            let shown = Dictionary(DesktopStoreEditor.pictures(s.root).map { ($0.path, $0.choice.url!) }, uniquingKeysWith: { a, _ in a })
            let wrong = work.desktops.filter { shown[$0.key] != $0.value.to.standardizedFileURL }.count
            if wrong > 0 { return "\(wrong) of \(work.desktops.count) desktop entries were not taken" }
            if let wanted, s.entries.map(\.source) != wanted {
                if s.entries.count != wanted.count { return "the list has \(s.entries.count) entries instead of the \(wanted.count) expected" }
                return "\(zip(s.entries.map(\.source), wanted).filter { $0 != $1 }.count) of \(wanted.count) list entries were not taken"
            }
            return nil
        }
        // macOS may write its old state once more while it quits, so the result must hold for a moment.
        var goodSince: Date?
        func check() {
            guard let trouble = problem() else {
                goodSince = goodSince ?? Date()
                guard Date().timeIntervalSince(goodSince!) >= 1.5 else { again(); return }
                work.oldCopies.forEach { try? FileManager.default.removeItem(at: $0) }
                report.changed = true
                completion(.success(report))
                return
            }
            goodSince = nil
            if Date().timeIntervalSince(start) > verifyTime {
                Log.error("putting the wallpaper files back: \(trouble)")
                try? write(store: now.storeData, list: list == nil ? nil : now.listData)
                files.reload(list != nil)
                undoCopies()
                completion(.failure(SystemFiles.Failure.notTaken(trouble)))
                return
            }
            if !rewritten, Date().timeIntervalSince(start) > verifyTime / 2 {
                rewritten = true
                Log.info("writing the wallpaper files once more: \(trouble)")
                try? write(store: work.desktops.isEmpty ? nil : store, list: list)
                files.reload(list != nil)
            }
            again()
        }
        func again() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: check) }
        again()
    }

    private func write(store: Data?, list: Data?) throws {
        if let list { try SystemFiles.write(list, to: files.list) }
        if let store { try SystemFiles.write(store, to: files.store) }
    }
}
