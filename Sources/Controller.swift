import AppKit

/// Watches wallpaper, Space and display changes and keeps each Space's wallpaper replaced by a processed
/// copy (or restores the original when disabled). macOS only lets an app set the wallpaper of the Space
/// currently shown, so every Space is handled when it becomes visible; other Spaces are pre-rendered so that
/// switching to them only needs the (fast) set call.
/// Main-thread only.
final class Controller {
    private let settings: Settings
    private let registry: Registry
    private let renders: RenderQueue

    private var lastGeometry: [String: ScreenGeometry] = [:]
    private var lastSignature: [String: String] = [:]
    private var lastApply: [String: (original: String, at: Date)] = [:]
    private var lastNote: [String: String] = [:]
    private var evaluateScheduled = false
    private var forceNext = false
    private var pendingReason = ""
    private var pollTimer: Timer?
    private var watcher: StoreWatcher?
    private var displayWork: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []
    /// Processed files the current settings call for, one per managed Space (from the last pre-render pass).
    private var expectedFiles = Set<String>()
    private var cleanupWork: DispatchWorkItem?
    /// Wait after a pre-render pass before cleaning, so its renders and the resulting set calls can finish.
    private let cleanupDelay: TimeInterval = 120
    /// Files modified more recently than this are never removed.
    private let cleanupGrace: TimeInterval = 600

    init(settings: Settings, registry: Registry, renders: RenderQueue) {
        self.settings = settings
        self.registry = registry
        self.renders = renders
    }

    func start() {
        let ws = NSWorkspace.shared.notificationCenter
        observers.append(ws.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.requestEvaluate(force: true, reason: "space changed")
        })
        observers.append(ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self?.displaysChanged(reason: "wake") }
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.debounceDisplaysChanged()
        })
        watcher = StoreWatcher(path: WallpaperStore.directory.path) { [weak self] in
            self?.requestEvaluate(force: true, reason: "wallpaper store changed")
        }
        watcher?.start()
        pollTimer = Timer.scheduledTimer(withTimeInterval: settings.pollInterval, repeats: true) { [weak self] _ in
            self?.requestEvaluate(force: false, reason: "poll")
        }
        requestEvaluate(force: true, reason: "launch")
        prerender(reason: "launch")
    }

    /// Called by the menu after any setting changes.
    func settingsChanged(_ what: String) {
        Log.info("setting changed: \(what)")
        lastSignature.removeAll()
        requestEvaluate(force: true, reason: what)
        prerender(reason: what)
    }

    // MARK: - Scheduling

    func requestEvaluate(force: Bool, reason: String) {
        forceNext = forceNext || force
        if force || pendingReason.isEmpty { pendingReason = reason }
        guard !evaluateScheduled else { return }
        evaluateScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            self.evaluateScheduled = false
            let force = self.forceNext, reason = self.pendingReason
            self.forceNext = false
            self.pendingReason = ""
            self.evaluateAll(force: force, reason: reason)
        }
    }

    /// A resolution change produces a burst of notifications; act once it settles.
    private func debounceDisplaysChanged() {
        displayWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.displaysChanged(reason: "display parameters changed") }
        displayWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    private func displaysChanged(reason: String) {
        lastSignature.removeAll()
        requestEvaluate(force: true, reason: reason)
        prerender(reason: reason)
    }

    // MARK: - Evaluation

    private func evaluateAll(force: Bool, reason: String) {
        let spaces = SpaceTracker.shared.snapshot()
        var loaded = false
        var store: WallpaperStore?
        let storeLoader: () -> WallpaperStore? = {
            if !loaded { store = WallpaperStore.load(); loaded = true }
            return store
        }
        for screen in NSScreen.screens {
            evaluate(screen, spaces: spaces, store: storeLoader, force: force)
        }
    }

    private func evaluate(_ screen: NSScreen, spaces: [String: SpaceTracker.DisplaySpaces]?,
                          store: () -> WallpaperStore?, force: Bool) {
        guard let geo = Screens.geometry(for: screen, settings: settings),
              let state = WorkspaceState.read(screen) else { return }
        if lastGeometry[geo.uuid] != geo {
            lastGeometry[geo.uuid] = geo
            Log.info("[\(geo.name)] \(geo.summary)")
        }
        let spaceID = spaces?[geo.uuid]?.current
        let signature = [spaceID ?? "-", state.signature, "\(geo.pixelWidth)x\(geo.pixelHeight)",
                         "\(geo.barHeightPx)", "\(settings.revision)"].joined(separator: "|")
        if !force && lastSignature[geo.uuid] == signature { return }
        lastSignature[geo.uuid] = signature

        // The store entry describes this wallpaper only when it points at the same file.
        let choice = spaceID.flatMap { store()?.choice(space: $0, display: geo.uuid) }
        let matching = choice?.url?.path == state.url.path ? choice : nil
        if let c = matching, !c.isPlainImage {
            note(geo, "skip: wallpaper is \(c.isShuffle ? "a rotating set" : c.provider), not a single picture")
            return
        }
        let storeSaysTile = Placement.fromStoreID(matching?.placementID) == .tile
        let isOurs = AppPaths.isGenerated(state.url)

        let intent: Intent
        if isOurs {
            let name = state.url.lastPathComponent
            guard var record = registry[name] else { note(geo, "skip: processed file \(name) has no record"); return }
            let now = Applied(placement: state.placement, fill: state.fill ?? record.applied.fill)
            let storeID = matching?.placementID
            let storeChanged = record.appliedStoreID != nil && storeID != nil && record.appliedStoreID != storeID
            if now == record.applied && !storeChanged {
                intent = record.intent
                if record.appliedStoreID == nil, let sid = storeID {
                    record.appliedStoreID = sid
                    registry[name] = record
                }
            } else {
                // The user picked another placement or fill colour for this Space in System Settings.
                intent = Intent(original: record.intent.original, placement: storeSaysTile ? .tile : state.placement,
                                fill: state.fill ?? record.intent.fill)
                Log.info("[\(geo.name)] System Settings changed: \(record.intent.placement.rawValue) -> \(intent.placement.rawValue), fill \(intent.fill)")
            }
        } else {
            if let last = lastApply[geo.uuid], last.original == state.url.path, Date().timeIntervalSince(last.at) < 4 {
                return   // our own change has not reached the wallpaper agent yet
            }
            guard Originals.isUsable(state.url) else { note(geo, "skip: not a usable picture: \(state.url.path)"); return }
            guard Originals.frameCount(state.url) == 1 else {
                note(geo, "skip: multi-image (dynamic) picture not supported yet: \(state.url.lastPathComponent)")
                return
            }
            intent = Intent(original: state.url.path, placement: storeSaysTile ? .tile : state.placement, fill: state.fill ?? .black)
        }

        if !settings.enabled || !settings.manages(geo) {
            if isOurs { restore(intent, screen: screen, geo: geo, spaceID: spaceID) }
            return
        }
        guard let job = RenderJob.make(intent, geo, settings) else {
            note(geo, "skip: original no longer exists: \(intent.original)")
            return
        }
        if isOurs && state.url.lastPathComponent == job.fileName { return }   // already up to date

        let file = AppPaths.generated.appendingPathComponent(job.fileName)
        if FileManager.default.fileExists(atPath: file.path) {
            apply(file, intent: intent, screen: screen, geo: geo, spaceID: spaceID)
        } else {
            renders.submit(job, priority: .visible) { [weak self] result in
                if case .success = result { self?.requestEvaluate(force: true, reason: "render finished") }
            }
        }
    }

    private func apply(_ file: URL, intent: Intent, screen: NSScreen, geo: ScreenGeometry, spaceID: String?) {
        guard stillOnSpace(spaceID, geo) else { return }
        let applied = Applied.forIntent(intent)
        do {
            try NSWorkspace.shared.setDesktopImageURL(file, for: screen, options: applied.workspaceOptions)
        } catch {
            Log.error("[\(geo.name)] cannot set wallpaper \(file.lastPathComponent): \(error)")
            return
        }
        registry[file.lastPathComponent] = Registry.Record(intent: intent, applied: applied, appliedStoreID: nil)
        lastApply[geo.uuid] = (intent.original, Date())
        lastNote[geo.uuid] = nil
        Log.info("[\(geo.name)] Space \(spaceID ?? "?"): \(URL(fileURLWithPath: intent.original).lastPathComponent) -> \(file.lastPathComponent) [\(intent.placement.rawValue), fill \(intent.fill)]")
    }

    private func restore(_ intent: Intent, screen: NSScreen, geo: ScreenGeometry, spaceID: String?) {
        guard stillOnSpace(spaceID, geo) else { return }
        let url = URL(fileURLWithPath: intent.original)
        guard FileManager.default.fileExists(atPath: url.path) else {
            Log.error("[\(geo.name)] cannot restore, original missing: \(url.path)")
            return
        }
        do {
            try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: Applied.forIntent(intent).workspaceOptions)
        } catch {
            Log.error("[\(geo.name)] cannot restore \(url.lastPathComponent): \(error)")
            return
        }
        lastApply[geo.uuid] = (intent.original, Date())
        Log.info("[\(geo.name)] Space \(spaceID ?? "?"): restored original \(url.lastPathComponent)")
    }

    /// The set call affects whichever Space is visible when it runs; skip if the user switched meanwhile.
    private func stillOnSpace(_ spaceID: String?, _ geo: ScreenGeometry) -> Bool {
        guard let spaceID, let now = SpaceTracker.shared.snapshot()?[geo.uuid]?.current else { return true }
        if now != spaceID {
            requestEvaluate(force: true, reason: "Space changed during update")
            return false
        }
        return true
    }

    private func note(_ geo: ScreenGeometry, _ message: String) {
        guard lastNote[geo.uuid] != message else { return }
        lastNote[geo.uuid] = message
        Log.info("[\(geo.name)] \(message)")
    }

    // MARK: - Pre-rendering

    /// Renders the processed file for every Space (not only the visible one) in the background, so that
    /// switching to a Space only needs the set call. Uses the wallpaper store; does nothing if it is unreadable.
    func prerender(reason: String) {
        guard settings.enabled, let spaces = SpaceTracker.shared.snapshot(), let store = WallpaperStore.load() else { return }
        var queued = 0
        var expected = Set<String>()
        for screen in NSScreen.screens {
            guard let geo = Screens.geometry(for: screen, settings: settings),
                  settings.manages(geo), let ds = spaces[geo.uuid] else { continue }
            for space in ds.all {
                guard let c = store.choice(space: space, display: geo.uuid), c.isPlainImage, let url = c.url else { continue }
                let intent: Intent
                if AppPaths.isGenerated(url) {
                    guard let record = registry[url.lastPathComponent] else { continue }
                    intent = record.intent
                } else {
                    guard let p = Placement.fromStoreID(c.placementID), Originals.isUsable(url), Originals.frameCount(url) == 1 else { continue }
                    intent = Intent(original: url.path, placement: p, fill: c.fill ?? .black)
                }
                guard let job = RenderJob.make(intent, geo, settings) else { continue }
                expected.insert(job.fileName)
                guard !FileManager.default.fileExists(atPath: AppPaths.generated.appendingPathComponent(job.fileName).path) else { continue }
                renders.submit(job, priority: .background) { _ in }
                queued += 1
            }
        }
        expectedFiles = expected
        if queued > 0 { Log.info("pre-rendering \(queued) wallpaper(s) for other Spaces (\(reason)) with \(renders.workers) worker(s)") }
        scheduleCleanup()
    }

    // MARK: - Cleanup

    private func scheduleCleanup() {
        cleanupWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.cleanUnusedFiles() }
        cleanupWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + cleanupDelay, execute: work)
    }

    /// Deletes processed files that no Space uses and the current settings do not call for. Keeps anything the
    /// wallpaper store references (any Space, any display), the files of the last pre-render pass, renders in
    /// progress and recently written files. Skips the pass entirely when the store cannot be read or does not
    /// list the wallpapers on screen, since that would mean its format is not understood.
    private func cleanUnusedFiles() {
        guard settings.enabled, let store = WallpaperStore.load() else { return }
        var keep = store.referencedGeneratedFiles()
        for screen in NSScreen.screens {
            guard let url = NSWorkspace.shared.desktopImageURL(for: screen), AppPaths.isGenerated(url) else { continue }
            guard keep.contains(url.lastPathComponent) else {
                // The next pre-render pass (launch, wake, display or setting change) tries again.
                Log.info("cleanup skipped: \(url.lastPathComponent) is on screen but not found in the wallpaper store")
                return
            }
        }
        keep.formUnion(expectedFiles)
        keep.formUnion(renders.pendingFileNames)
        let result = Cleanup.removeUnused(in: AppPaths.generated, keeping: keep, grace: cleanupGrace)
        let orphans = registry.orphanedNames(existingIn: AppPaths.generated).filter { !keep.contains($0) }
        registry.remove(orphans)
        if !result.removed.isEmpty || !orphans.isEmpty {
            let mb = String(format: "%.1f", Double(result.bytes) / 1_048_576)
            Log.info("cleanup: removed \(result.removed.count) unused processed file(s) (\(mb) MB), \(orphans.count) stale record(s); kept \(keep.count)")
        }
    }
}

/// FSEvents watcher for the wallpaper store directory (catches both in-place writes and atomic replaces).
final class StoreWatcher {
    private var stream: FSEventStreamRef?
    private let path: String
    private let handler: () -> Void

    init(path: String, handler: @escaping () -> Void) {
        self.path = path
        self.handler = handler
    }

    func start() {
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            Unmanaged<StoreWatcher>.fromOpaque(info).takeUnretainedValue().handler()
        }
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer)
        guard let s = FSEventStreamCreate(kCFAllocatorDefault, callback, &context, [path] as CFArray,
                                          FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.2, flags) else {
            Log.error("cannot watch \(path); relying on polling")
            return
        }
        FSEventStreamSetDispatchQueue(s, DispatchQueue.main)
        FSEventStreamStart(s)
        stream = s
    }

    deinit {
        if let s = stream {
            FSEventStreamStop(s)
            FSEventStreamInvalidate(s)
            FSEventStreamRelease(s)
        }
    }
}
