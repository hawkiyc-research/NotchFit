import AppKit

/// Watches wallpaper, Space and display changes and keeps each Space's wallpaper replaced by a processed
/// copy (or restores the original when disabled). Batch changes all Spaces at once at launch and when settings
/// change; this class handles what happens in between, such as a new photo, a new Space or another display. For
/// that it sets the wallpaper of the Space on screen, the only one macOS lets an app set, when it becomes visible.
/// Main-thread only.
final class Controller {
    private let settings: Settings
    private let registry: Registry
    private let renders: RenderQueue
    private let hashes: ContentHashes
    private let keepListed: PhotoList.Keeper
    private let batch: Batch
    /// While a batch runs, it alone changes wallpapers.
    private(set) var paused = false
    /// Set by "Quit NotchFit": every desktop gets its photo back first, then `onRestored` quits the app.
    private(set) var quitting = false
    var onRestored: (() -> Void)?
    private var quitTimer: Timer?
    /// Whether NotchFit processes wallpapers now; when not, it puts the photos back.
    private var active: Bool { settings.enabled && !quitting }

    private var lastGeometry: [String: ScreenGeometry] = [:]
    private var lastSignature: [String: String] = [:]
    private var changes: [String: Change] = [:]
    private var closeWatch: [String: Timer] = [:]
    private var lastWallpaper: [String: Seen] = [:]
    /// Photos put back on screen that still need a lasting entry in "Your Photos", and failed tries per picture.
    private var restored = Set<String>()
    private var keepTries: [String: Int] = [:]
    private let maxKeepTries = 3
    /// Pictures that were still on their way when the user left a Space, and until when they may show up elsewhere.
    private var leftBehind: [String: (pictures: Set<String>, until: Date)] = [:]
    private let misplacedTime: TimeInterval = 1.5
    /// macOS handles requests that follow each other closely in any order, so each picture gets time to be entered
    /// in "Your Photos" before the next one is set.
    private let stepDelay: TimeInterval = 0.3
    private let stepTimeout: TimeInterval = 1.5
    /// After the helper has run, a picture the user chose at the same moment may still be replaced.
    private let keepGrace: TimeInterval = 0.5
    /// Processed files kept on disk because "Your Photos" offers them.
    private let maxListedFiles = 50
    private var lastNote: [String: String] = [:]
    /// Processed file that was on screen although it had been deleted; it is set again once rendered.
    private var missing: [String: String] = [:]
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
    /// Records kept for processed files that were deleted.
    private let keptRecords = 200
    /// A wallpaper picked in System Settings must stay this long before it is replaced, so that clicking
    /// through several pictures is not interrupted.
    private let settleDelay: TimeInterval = 0.7
    /// macOS reports a new wallpaper with a delay; after this long a change counts as not accepted.
    private let changeTimeout: TimeInterval = 4
    private let changeAttempts = 3
    private let closeWatchInterval: TimeInterval = 0.004
    private let closeWatchDuration: TimeInterval = 1.5

    /// A wallpaper this app has set on a display, followed until macOS reports it.
    private struct Change {
        let target: String         // path of the picture that was set
        let previous: String       // wallpaper signature it replaced
        let space: String?
        var at: Date               // when the latest picture on the way was set
        let attempt: Int
        /// The target was already on screen and only its placement or colour changes.
        var optionsOnly = false
        /// Pictures set on the way to `target` to remove their entries from "Your Photos".
        var passing = Set<String>()
        /// Tells this change from later ones to the same picture.
        let id = UUID()
        /// The user chose another picture before the target was set.
        var abandoned = false
        /// After that, a picture set on the way has still replaced the choice.
        var displaced = false
        var arrived = false
        /// The helper is setting the target once more (see PhotoList).
        var keeping = false
        /// A picture the user chose just before the change and that the change then replaced.
        var overtaken: WorkspaceState?
    }

    /// The wallpaper last seen on a display and how it came about.
    private struct Seen {
        enum Reason { case appeared, picked, adjusted }   // Space shown, another picture, same picture with other options
        let space: String?
        let state: WorkspaceState
        let reason: Reason
        let changed: Date
    }

    init(settings: Settings, registry: Registry, renders: RenderQueue, hashes: ContentHashes,
         keepListed: @escaping PhotoList.Keeper = PhotoList.keep) {
        self.hashes = hashes
        self.keepListed = keepListed
        self.settings = settings
        self.registry = registry
        self.renders = renders
        batch = Batch(registry: registry, hashes: hashes, renders: renders, settings: settings)
        batch.mayUseList = { settings.photosAccess == .allowed }
    }

    func start() {
        let ws = NSWorkspace.shared.notificationCenter
        observers.append(ws.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.leaveSpace()
            self.requestEvaluate(force: true, reason: "space changed")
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
        let recovered = registry.recover(from: AppPaths.generated)
        if !recovered.isEmpty { Log.info("rebuilt \(recovered.count) record(s) from the source stored with the processed files") }
        registry.namesWithoutDigest.forEach(rememberContent)
        logDesktops()
        requestEvaluate(force: true, reason: "launch")
        prerender(reason: "launch")
    }

    /// Called by the menu after any setting changes.
    func settingsChanged(_ what: String) {
        Log.info("setting changed: \(what)")
        lastSignature.removeAll()
        changes = changes.filter { $0.value.arrived || Date().timeIntervalSince($0.value.at) < changeTimeout }   // try failed ones again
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
        guard !paused else { return }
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
              var state = WorkspaceState.read(screen) else { return }
        if lastGeometry[geo.uuid] != geo {
            lastGeometry[geo.uuid] = geo
            Log.info("[\(geo.name)] \(geo.summary)")
        }
        let spaceID = spaces?[geo.uuid]?.current
        if let last = lastWallpaper[geo.uuid], last.space == spaceID {
            if last.state.signature != state.signature {
                putBackIfMisplaced(state, before: last.state, geo: geo, spaceID: spaceID)
                let reason: Seen.Reason = last.state.url.path == state.url.path ? .adjusted : .picked
                lastWallpaper[geo.uuid] = Seen(space: spaceID, state: state, reason: reason, changed: Date())
            }
        } else {
            lastWallpaper[geo.uuid] = Seen(space: spaceID, state: state, reason: .appeared, changed: .distantPast)   // act at once
        }
        guard let current = follow(state, geo: geo, spaceID: spaceID) else { return }
        let onScreen = state, isOnScreen = current == state   // false for a choice that this app's change has replaced
        state = current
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

        // What is on screen is decided by content; reading a new picture takes a moment, then this runs again.
        let found = hashes.lookup(state.url)
        if found == .unknown { readPicture(state.url, geo); return }
        let processed = processedName(state.url, found)

        let intent: Intent
        var optionsDiffer = false
        if let name = processed {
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
            } else if !isOnScreen || lastWallpaper[geo.uuid]?.reason == .picked {
                // Picked from the list: use it as it is, whatever placement System Settings had selected.
                intent = record.intent
                optionsDiffer = true
            } else {
                // The user picked another placement or fill colour for this Space in System Settings.
                intent = Intent(original: record.intent.original, placement: storeSaysTile ? .tile : state.placement,
                                fill: state.fill ?? record.intent.fill)
                if intent == record.intent, let sid = storeID {
                    record.appliedStoreID = sid
                    registry[name] = record
                }
                Log.info("[\(geo.name)] System Settings changed: \(record.intent.placement.rawValue) -> \(intent.placement.rawValue), fill \(intent.fill)")
            }
        } else {
            guard Originals.isUsable(state.url) else { note(geo, "skip: not a usable picture: \(state.url.path)"); return }
            guard Originals.frameCount(state.url) == 1 else {
                note(geo, "skip: multi-image (dynamic) picture not supported yet: \(state.url.lastPathComponent)")
                return
            }
            intent = Intent(original: state.url.path, placement: storeSaysTile ? .tile : state.placement, fill: state.fill ?? .black)
        }

        let wait = settleDelay - Date().timeIntervalSince(lastWallpaper[geo.uuid]?.changed ?? .distantPast)
        if !active || !settings.manages(geo) {
            guard processed != nil || !isOnScreen else {
                if restored.contains(state.url.path) { keepOnScreen(state, screen: screen, geo: geo, spaceID: spaceID) }
                return
            }
            if wait > 0 { evaluateAgain(after: wait); return }
            restore(intent, chosen: state, replacing: onScreen, screen: screen, geo: geo, spaceID: spaceID)
            return
        }
        let original = URL(fileURLWithPath: intent.original)
        let originalDigest: String
        switch hashes.lookup(original) {
        case .known(let digest): originalDigest = digest
        case .unknown: readPicture(original, geo); return
        case .unreadable:
            // Without the photo, a processed file can still be used as long as no setting has changed.
            guard let digest = processed.flatMap({ registry[$0]?.originalDigest }) else {
                note(geo, "skip: original no longer exists: \(intent.original)")
                return
            }
            originalDigest = digest
        }
        let job = RenderJob.make(intent, originalDigest: originalDigest, geo, settings)
        let file = AppPaths.generated.appendingPathComponent(job.fileName)
        let isShown = isOnScreen && state.url.path == file.standardizedFileURL.path
        if FileManager.default.fileExists(atPath: file.path) {
            if isShown && !optionsDiffer && missing[geo.uuid] != job.fileName {   // already up to date
                if registry[job.fileName]?.kept != true { keepOnScreen(state, screen: screen, geo: geo, spaceID: spaceID) }
                return
            }
            if wait > 0 { evaluateAgain(after: wait); return }
            missing[geo.uuid] = nil
            apply(file, intent: intent, originalDigest: originalDigest, chosen: state, replacing: onScreen,
                  optionsOnly: isShown && optionsDiffer, screen: screen, geo: geo, spaceID: spaceID)
        } else {
            guard FileManager.default.isReadableFile(atPath: intent.original) else {
                note(geo, "skip: original no longer exists: \(intent.original)")
                return
            }
            if isShown { missing[geo.uuid] = job.fileName }
            renders.submit(job, priority: .visible) { [weak self] result in
                if case .success = result { self?.requestEvaluate(force: true, reason: "render finished") }
            }
        }
    }

    // MARK: - Recognising pictures

    private func readPicture(_ url: URL, _ geo: ScreenGeometry) {
        lastSignature[geo.uuid] = nil
        hashes.compute([url]) { [weak self] in self?.requestEvaluate(force: true, reason: "picture read") }
    }

    /// Name of the processed file a wallpaper is or is a copy of; nil for the user's own pictures. The content
    /// decides. The mark covers copies saved again by other programs, the location covers files that are gone.
    private func processedName(_ url: URL, _ content: ContentHashes.Lookup) -> String? {
        if case .known(let digest) = content, let name = registry.name(forDigest: digest) { return name }
        return ProcessedMark.name(in: url) ?? (AppPaths.isGenerated(url) ? url.lastPathComponent : nil)
    }

    /// Records the content hash of a processed file.
    private func rememberContent(_ name: String) {
        let file = AppPaths.generated.appendingPathComponent(name)
        guard hashes.lookup(file) != .unreadable else { return }
        hashes.compute([file]) { [weak self] in
            guard let self, case .known(let digest) = self.hashes.lookup(file) else { return }
            self.registry.update(name) { $0.digest = digest }
        }
    }

    // MARK: - Following changes

    /// Follows this app's last change on a display. Returns the wallpaper to act on, or nil while macOS still
    /// reports the one that was replaced.
    private func follow(_ state: WorkspaceState, geo: ScreenGeometry, spaceID: String?) -> WorkspaceState? {
        guard var change = changes[geo.uuid] else { return state }
        guard change.space == spaceID else { changes[geo.uuid] = nil; return state }
        if hasArrived(state, change) {
            if !change.arrived {
                change.arrived = true
                changes[geo.uuid] = change
                if let lost = change.overtaken { Log.info("[\(geo.name)] going back to the picture chosen meanwhile: \(lost.url.lastPathComponent)") }
            }
            return change.overtaken ?? state
        }
        if change.abandoned, let lost = change.overtaken {
            if change.passing.contains(state.url.path), change.displaced || Date().timeIntervalSince(change.at) < stepTimeout {
                changes[geo.uuid]?.displaced = true
                return lost   // a picture on the way to the abandoned target has replaced the choice
            }
            if change.displaced || Date().timeIntervalSince(change.at) >= stepTimeout {   // chosen after that
                changes[geo.uuid] = nil
                return state
            }
        }
        if change.arrived && !change.keeping {   // changed again after ours: the user's choice
            changes[geo.uuid] = nil
            return state
        }
        if !isStillArriving(state, change, geo) {
            // Chosen before our change arrived. If ours still shows up later, it has replaced this choice.
            change.overtaken = state
            changes[geo.uuid] = change
            evaluateAgain(after: 0.1)
            return state
        }
        if Date().timeIntervalSince(change.at) < changeTimeout {
            evaluateAgain(after: 0.1)
            return nil
        }
        guard change.attempt < changeAttempts else {
            note(geo, "macOS did not take \(URL(fileURLWithPath: change.target).lastPathComponent) after \(change.attempt) attempts")
            return nil
        }
        return state
    }

    private func hasArrived(_ state: WorkspaceState, _ change: Change) -> Bool {
        state.url.path == change.target && (change.arrived || !change.optionsOnly || state.signature != change.previous)
    }

    /// Whether macOS still reports a picture from before the change arrived.
    private func isStillArriving(_ state: WorkspaceState, _ change: Change, _ geo: ScreenGeometry) -> Bool {
        !change.arrived && (state.signature == change.previous || change.passing.contains(state.url.path) || isLeftBehind(state, geo))
    }

    /// A picture that belongs to the Space the user has just left.
    private func isLeftBehind(_ state: WorkspaceState, _ geo: ScreenGeometry) -> Bool {
        guard let left = leftBehind[geo.uuid] else { return false }
        return Date() < left.until && left.pictures.contains(state.url.path)
    }

    /// Records a change made by this app. Trying the same change again counts the attempts.
    private func began(_ steps: [Step], replacing state: WorkspaceState, optionsOnly: Bool = false, geo: ScreenGeometry, spaceID: String?) -> UUID {
        let paths = steps.map { $0.url.standardizedFileURL.path }, path = paths.last!
        let last = changes[geo.uuid].flatMap { !$0.arrived && $0.target == path && ($0.previous == state.signature || $0.passing.contains(state.url.path)) ? $0 : nil }
        let change = Change(target: path, previous: state.signature, space: spaceID, at: Date(), attempt: (last?.attempt ?? 0) + 1,
                            optionsOnly: optionsOnly, passing: Set(paths.dropLast()))
        changes[geo.uuid] = change
        keepTries[path] = nil
        return change.id
    }

    /// Reads the wallpaper every few milliseconds while a change is on its way. A picture the user chose at the
    /// same moment is visible only briefly before it is replaced. One read takes about 0.2 ms.
    private func watchClosely(_ screen: NSScreen, _ geo: ScreenGeometry) {
        closeWatch[geo.uuid]?.invalidate()
        let end = Date().addingTimeInterval(closeWatchDuration)
        closeWatch[geo.uuid] = Timer.scheduledTimer(withTimeInterval: closeWatchInterval, repeats: true) { [weak self] timer in
            guard let self, var change = self.changes[geo.uuid], !change.arrived || change.keeping, Date() < end,
                  let state = WorkspaceState.read(screen) else { timer.invalidate(); return }
            if self.hasArrived(state, change) {
                guard !change.arrived else { return }
                timer.invalidate()
                self.requestEvaluate(force: true, reason: "change arrived")
            } else if !self.isStillArriving(state, change, geo), state != change.overtaken, self.stillOnSpace(change.space, geo) {
                change.overtaken = state
                self.changes[geo.uuid] = change
                self.requestEvaluate(force: true, reason: "changed meanwhile")
            }
        }
    }

    // MARK: - "Your Photos"

    /// Gives the picture on screen a lasting entry in "Your Photos".
    private func keepOnScreen(_ state: WorkspaceState, screen: NSScreen, geo: ScreenGeometry, spaceID: String?) {
        let path = state.url.path
        guard changes[geo.uuid]?.keeping != true, keepTries[path, default: 0] < maxKeepTries else { return }
        keepTries[path, default: 0] += 1
        var change = changes[geo.uuid] ?? Change(target: path, previous: state.signature, space: spaceID, at: Date(), attempt: 1)
        guard change.target == path else { return }
        change.arrived = true
        change.keeping = true
        changes[geo.uuid] = change
        watchClosely(screen, geo)
        keepListed(geo.displayID, state.url, spaceID) { [weak self] ok in
            guard let self else { return }
            if ok {
                self.restored.remove(path)
                self.registry.update(state.url.lastPathComponent) { $0.kept = true }
            } else if self.keepTries[path, default: 0] >= self.maxKeepTries {
                Log.error("[\(geo.name)] cannot keep \(state.url.lastPathComponent) in Your Photos")
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + self.keepGrace) {
                if self.changes[geo.uuid]?.target == path { self.changes[geo.uuid]?.keeping = false }
                self.requestEvaluate(force: true, reason: "kept in the list")
            }
        }
    }

    // MARK: - Setting the wallpaper

    private typealias Step = (url: URL, options: [NSWorkspace.DesktopImageOptionKey: Any])

    /// Sets pictures one after another. All but the last only move their entries in "Your Photos" to this app's
    /// name, so that the next one removes them. Stops as soon as the user chooses something else.
    private func take(_ steps: [Step], change id: UUID, screen: NSScreen, geo: ScreenGeometry, completion: @escaping () -> Void) {
        guard let step = steps.first, let change = changes[geo.uuid], change.id == id, change.overtaken == nil,
              stillOnSpace(change.space, geo) else {
            if changes[geo.uuid]?.id == id { changes[geo.uuid]?.abandoned = true }
            requestEvaluate(force: true, reason: "change abandoned")
            return
        }
        do {
            try NSWorkspace.shared.setDesktopImageURL(step.url, for: screen, options: step.options)
        } catch {
            Log.error("[\(geo.name)] cannot set wallpaper \(step.url.lastPathComponent): \(error)")
            if steps.count == 1 { changes[geo.uuid] = nil; return }
        }
        changes[geo.uuid]?.at = Date()
        watchClosely(screen, geo)
        guard steps.count > 1 else {
            evaluateAgain(after: 0.1)
            completion()
            return
        }
        registry.update(step.url.lastPathComponent) { $0.kept = nil }
        next(after: step, since: Date(), Array(steps.dropFirst()), change: id, screen: screen, geo: geo, completion: completion)
    }

    private func next(after step: Step, since start: Date, _ rest: [Step], change id: UUID, screen: NSScreen, geo: ScreenGeometry, completion: @escaping () -> Void) {
        let shown = WorkspaceState.read(screen)?.url.path == step.url.standardizedFileURL.path
        let waited = Date().timeIntervalSince(start)
        if waited >= stepTimeout || (shown && waited >= stepDelay) || changes[geo.uuid]?.id != id || changes[geo.uuid]?.overtaken != nil {
            take(rest, change: id, screen: screen, geo: geo, completion: completion)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (shown ? stepDelay - waited : 0.02)) { [weak self] in
            self?.next(after: step, since: start, rest, change: id, screen: screen, geo: geo, completion: completion)
        }
    }

    /// Sets a processed file. `chosen` is the picture it stands for: a photo, or a processed file made with other
    /// settings. Its entry in "Your Photos" and the photo's own one give way to the new file.
    private func apply(_ file: URL, intent: Intent, originalDigest: String, chosen: WorkspaceState, replacing state: WorkspaceState,
                       optionsOnly: Bool, screen: NSScreen, geo: ScreenGeometry, spaceID: String?) {
        guard stillOnSpace(spaceID, geo) else { return }
        let applied = Applied.forIntent(intent), name = file.lastPathComponent
        var steps: [Step] = []
        if chosen.url.path != file.standardizedFileURL.path { steps.append((chosen.url, chosen.options)) }
        if !registry.isReplaced(originalDigest: originalDigest), chosen.url.path != URL(fileURLWithPath: intent.original).standardizedFileURL.path {
            steps.append((URL(fileURLWithPath: intent.original), applied.workspaceOptions))
        }
        steps = steps.filter { FileManager.default.fileExists(atPath: $0.url.path) } + [(file, applied.workspaceOptions)]
        let id = began(steps, replacing: state, optionsOnly: optionsOnly, geo: geo, spaceID: spaceID)
        take(steps, change: id, screen: screen, geo: geo) { [weak self] in
            guard let self else { return }
            self.registry[name] = Registry.Record(intent: intent, applied: applied, appliedStoreID: nil, used: Date(),
                                                  digest: self.registry[name]?.digest, originalDigest: originalDigest, replaced: true)
            self.rememberContent(name)
            self.lastNote[geo.uuid] = nil
            Log.info("[\(geo.name)] Space \(spaceID ?? "?"): \(URL(fileURLWithPath: intent.original).lastPathComponent) -> \(name) [\(intent.placement.rawValue), fill \(intent.fill)]")
        }
    }

    private func restore(_ intent: Intent, chosen: WorkspaceState, replacing state: WorkspaceState, screen: NSScreen, geo: ScreenGeometry, spaceID: String?) {
        guard stillOnSpace(spaceID, geo) else { return }
        let url = URL(fileURLWithPath: intent.original)
        guard FileManager.default.fileExists(atPath: url.path) else {
            note(geo, "cannot restore, original missing: \(url.path)")
            return
        }
        var steps: [Step] = [(url, Applied.forIntent(intent).workspaceOptions)]
        if chosen.url.path != url.standardizedFileURL.path, FileManager.default.fileExists(atPath: chosen.url.path) {
            steps.insert((chosen.url, chosen.options), at: 0)
        }
        let id = began(steps, replacing: state, geo: geo, spaceID: spaceID)
        take(steps, change: id, screen: screen, geo: geo) { [weak self] in
            self?.restored.insert(url.standardizedFileURL.path)
            self?.registry.originalIsListed(intent.original)
            Log.info("[\(geo.name)] Space \(spaceID ?? "?"): restored original \(url.lastPathComponent)")
        }
    }

    private func evaluateAgain(after delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.requestEvaluate(force: true, reason: "follow-up")
        }
    }

    /// Changes belong to the Space they were made on. One that is still on its way when the user switches may end up
    /// on the new Space, so what that Space shows now is remembered for a moment.
    private func leaveSpace() {
        let spaces = SpaceTracker.shared.snapshot()
        for screen in NSScreen.screens {
            guard let geo = Screens.geometry(for: screen, settings: settings), let change = changes[geo.uuid],
                  !change.arrived || change.keeping, let state = WorkspaceState.read(screen) else { continue }
            leftBehind[geo.uuid] = (change.passing.union([change.target]), Date().addingTimeInterval(misplacedTime))
            lastWallpaper[geo.uuid] = Seen(space: spaces?[geo.uuid]?.current, state: state, reason: .appeared, changed: .distantPast)
            for delay in [0.3, 0.8, misplacedTime - 0.1] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.requestEvaluate(force: true, reason: "after leaving a Space") }
            }
        }
        changes.removeAll()
        keepTries.removeAll()
    }

    private func putBackIfMisplaced(_ state: WorkspaceState, before: WorkspaceState, geo: ScreenGeometry, spaceID: String?) {
        // A change of this Space that is still on its way replaces the picture anyway.
        guard isLeftBehind(state, geo), !isLeftBehind(before, geo), changes[geo.uuid]?.arrived != false else { return }
        leftBehind[geo.uuid] = nil
        Log.info("[\(geo.name)] a change for another Space arrived here; putting back \(before.url.lastPathComponent)")
        changes[geo.uuid] = Change(target: state.url.path, previous: before.signature, space: spaceID, at: Date(), attempt: 1, arrived: true, overtaken: before)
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

    // MARK: - What the desktops show

    /// Writes every desktop's picture and what NotchFit knows about it to the log, so that a problem can be traced
    /// from the log alone.
    func logDesktops() {
        guard let spaces = SpaceTracker.shared.snapshot() else { Log.info("desktops: the Space list is unavailable"); return }
        let store = WallpaperStore.load()
        for screen in NSScreen.screens {
            guard let geo = Screens.geometry(for: screen, settings: settings), let ds = spaces[geo.uuid] else { continue }
            Log.info("[\(geo.name)] \(ds.all.count) desktop(s); NotchFit \(settings.manages(geo) ? "manages" : "does not manage") this screen")
            for (i, space) in ds.all.enumerated() {
                let mark = space == ds.current ? "*" : " "
                guard let c = store?.choice(space: space, display: geo.uuid) else { Log.info("  \(mark)desktop \(i + 1): unknown"); continue }
                guard c.isPlainImage, let url = c.url else { Log.info("  \(mark)desktop \(i + 1): \(c.isShuffle ? "rotating set" : c.provider)"); continue }
                Log.info("  \(mark)desktop \(i + 1): \(describePicture(url))")
            }
        }
    }

    private func describePicture(_ url: URL) -> String {
        let exists = FileManager.default.fileExists(atPath: url.path), name = url.lastPathComponent
        let key = AppPaths.isGenerated(url) ? name : (exists ? ProcessedMark.name(in: url) : nil)
        guard let key else { return "photo \(url.path)" + (exists ? "" : " (file missing)") }
        guard let r = registry[key] else { return "processed \(name)\(exists ? "" : " (file missing)"), photo unknown" }
        let photo = FileManager.default.fileExists(atPath: r.intent.original)
        return "processed \(name)\(exists ? "" : " (file missing)") from \(r.intent.original)\(photo ? "" : " (photo missing)") [\(r.intent.placement.rawValue)]"
    }

    // MARK: - Quitting

    /// Desktops on connected screens that show a processed picture whose photo NotchFit can put back.
    func desktopsLeftToRestore() -> Int {
        guard let spaces = SpaceTracker.shared.snapshot(), let store = WallpaperStore.load() else { return 0 }
        var n = 0
        for screen in NSScreen.screens {
            guard let geo = Screens.geometry(for: screen, settings: settings), let ds = spaces[geo.uuid] else { continue }
            for space in ds.all {
                if space == ds.current { if let u = NSWorkspace.shared.desktopImageURL(for: screen), canRestore(u) { n += 1 } }
                else if let c = store.choice(space: space, display: geo.uuid), c.isPlainImage, let u = c.url, canRestore(u) { n += 1 }
            }
        }
        return n
    }

    private func canRestore(_ url: URL) -> Bool {
        guard AppPaths.isGenerated(url), let r = registry[url.lastPathComponent] else { return false }
        return FileManager.default.fileExists(atPath: r.intent.original)
    }

    /// "Quit NotchFit": puts the photo back on every desktop, as each is shown, then calls `onRestored`.
    func beginQuit() {
        guard !quitting else { return }
        quitting = true
        Log.info("quit chosen in the menu: putting the photos back; \(desktopsLeftToRestore()) desktop(s) to do")
        lastSignature.removeAll()
        requestEvaluate(force: true, reason: "quit")
        quitTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.checkRestored() }
    }

    func cancelQuit() {
        guard quitting else { return }
        quitting = false
        quitTimer?.invalidate()
        quitTimer = nil
        settingsChanged("quit cancelled")
    }

    private func checkRestored() {
        guard quitting, !paused else { return }
        let busy = changes.values.contains { !$0.arrived || $0.keeping }
        let keeping = restored.contains { keepTries[$0, default: 0] < maxKeepTries }
        guard !busy, !keeping, desktopsLeftToRestore() == 0 else { return }
        quitTimer?.invalidate()
        quitTimer = nil
        Log.info("every desktop shows its photo again")
        onRestored?()
    }

    // MARK: - Batches

    /// Stops NotchFit from setting wallpapers until `release` or the end of the next batch.
    func hold() { paused = true }

    func release() {
        paused = false
        lastWallpaper.removeAll()
        lastSignature.removeAll()
        restored.removeAll()
        keepTries.removeAll()
        changes.removeAll()
    }

    /// Converts all desktops and "Your Photos" at once. Afterwards this controller goes on with single changes.
    func runBatch(_ direction: Batch.Direction, stayPaused: Bool = false, completion: @escaping (Result<Batch.Report, Error>) -> Void) {
        paused = true
        changes.removeAll()
        closeWatch.values.forEach { $0.invalidate() }
        closeWatch.removeAll()
        batch.run(direction) { [weak self] result in
            guard let self else { return }
            if !stayPaused {
                self.release()
                self.requestEvaluate(force: true, reason: "batch finished")
                self.prerender(reason: "batch finished")
            }
            completion(result)
        }
    }

    // MARK: - Pre-rendering

    /// Renders the processed file for every Space (not only the visible one) in the background, so that
    /// switching to a Space only needs the set call. Uses the wallpaper store; does nothing if it is unreadable.
    func prerender(reason: String) {
        guard active, !paused, let spaces = SpaceTracker.shared.snapshot(), let store = WallpaperStore.load() else { return }
        var queued = 0
        var expected = Set<String>(), unread = Set<URL>()
        for screen in NSScreen.screens {
            guard let geo = Screens.geometry(for: screen, settings: settings),
                  settings.manages(geo), let ds = spaces[geo.uuid] else { continue }
            for space in ds.all {
                guard let c = store.choice(space: space, display: geo.uuid), c.isPlainImage, let url = c.url else { continue }
                let found = hashes.lookup(url)
                if found == .unknown { unread.insert(url); continue }
                let intent: Intent
                if let name = processedName(url, found) {
                    guard let record = registry[name] else { continue }
                    intent = record.intent
                } else {
                    guard let p = Placement.fromStoreID(c.placementID), Originals.isUsable(url), Originals.frameCount(url) == 1 else { continue }
                    intent = Intent(original: url.path, placement: p, fill: c.fill ?? .black)
                }
                let original = URL(fileURLWithPath: intent.original)
                switch hashes.lookup(original) {
                case .unknown: unread.insert(original)
                case .unreadable: continue
                case .known(let digest):
                    let job = RenderJob.make(intent, originalDigest: digest, geo, settings)
                    expected.insert(job.fileName)
                    guard !FileManager.default.fileExists(atPath: AppPaths.generated.appendingPathComponent(job.fileName).path) else { continue }
                    renders.submit(job, priority: .background) { _ in }
                    queued += 1
                }
            }
        }
        // Decide what to keep on disk only once every picture has been read.
        if !unread.isEmpty { hashes.compute(Array(unread)) { [weak self] in self?.prerender(reason: reason) }; return }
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
        guard active, !paused, let store = WallpaperStore.load() else { return }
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
        keep.formUnion(registry.keptNames(limit: maxListedFiles))
        let result = Cleanup.removeUnused(in: AppPaths.generated, keeping: keep, grace: cleanupGrace)
        let dropped = registry.prune(existingIn: AppPaths.generated, keeping: keep, limit: keptRecords)
        if !result.removed.isEmpty || dropped > 0 {
            let mb = String(format: "%.1f", Double(result.bytes) / 1_048_576)
            Log.info("cleanup: removed \(result.removed.count) unused processed file(s) (\(mb) MB), \(dropped) old record(s); kept \(keep.count)")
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
