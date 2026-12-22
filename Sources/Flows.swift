import AppKit

/// Runs the batches (see Batch) at the right moments, with the dialogs that go with them: at launch and when settings
/// change, everything is converted; when NotchFit is turned off or quits, everything goes back to the user's photos.
/// Main-thread only.
final class Flows {
    /// Bumped when an update has something new to repair in what earlier versions left behind.
    static let repairVersion = 2

    private let controller: Controller
    private let settings: Settings
    /// Whether an earlier version of NotchFit ran on this Mac.
    private let usedBefore: Bool
    /// Set before NotchFit quits by itself, to tell that apart from being asked to quit by another program.
    private(set) var quittingByItself = false
    private var working = false
    /// What to do once the batch under way is finished; only the latest request counts.
    private var next: (() -> Void)?
    private var settingsWork: DispatchWorkItem?

    init(controller: Controller, settings: Settings, usedBefore: Bool) {
        self.controller = controller
        self.settings = settings
        self.usedBefore = usedBefore
        controller.onRestored = { [weak self] in self?.quit(reason: "every desktop shows its photo again") }
    }

    var menuActions: MenuActions {
        MenuActions(status: { [weak self] in self?.status ?? .normal },
                    quit: { [weak self] in self?.chooseQuit() },
                    quitNow: { [weak self] in self?.quit(reason: "Quit Now chosen") },
                    cancelQuit: { [weak self] in self?.cancelQuit() },
                    repair: { [weak self] in self?.repair() })
    }

    private var status: MenuActions.Status {
        if controller.quitting { return .quitting(left: controller.desktopsLeftToRestore()) }
        return working ? .working : .normal
    }

    // MARK: - Launch and settings

    /// Converts all desktops and "Your Photos". The first time, it explains why NotchFit needs the folder and asks.
    func launch() {
        guard settings.enabled else { return }
        // Also asks again when macOS no longer accepts a permission given earlier.
        let first = FolderAccess.folderExists
            && (settings.photosAccess == .notAsked || (settings.photosAccess == .allowed && !FolderAccess.works()))
        if first {
            controller.hold()   // nothing changes behind the dialogs
            askForAccess()
        }
        convert(reason: "launch", tell: first && settings.photosAccess == .allowed)
    }

    func settingsChanged(_ what: String) {
        settingsWork?.cancel()
        Log.info("setting changed: \(what)")
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.settings.enabled { self.convert(reason: what, tell: false) } else { self.putBack(reason: what) { _ in } }
        }
        settingsWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)   // several clicks in a row are one change
    }

    private var needsRepair: Bool { usedBefore && settings.repaired < Self.repairVersion }

    private func convert(reason: String, tell: Bool, findLost: Bool = false) {
        run { [weak self] in
            guard let self, self.settings.enabled else { self?.finished(); return }
            Log.info("converting desktops and photos (\(reason))")
            self.controller.runBatch(.processed(findLost: findLost || self.needsRepair)) { [weak self] result in
                guard let self else { return }
                if case .success(let r) = result, r.listError == nil { self.settings.repaired = Self.repairVersion }
                self.finished()
                if tell { self.tell(result) }
            }
        }
    }

    private func putBack(reason: String, stayPaused: Bool = false, completion: @escaping (Bool) -> Void) {
        run { [weak self] in
            guard let self else { return }
            Log.info("putting the photos back (\(reason))")
            self.controller.runBatch(.originals, stayPaused: stayPaused) { [weak self] result in
                self?.finished()
                if case .success = result { completion(true) } else { completion(false) }
            }
        }
    }

    private func run(_ work: @escaping () -> Void) {
        guard !working else { next = work; return }
        working = true
        work()
    }

    private func finished() {
        working = false
        guard let work = next else { return }
        next = nil
        run(work)
    }

    // MARK: - The folder

    private func askForAccess() {
        let answer = ask(localized("Allow NotchFit to manage “Your Photos”?"),
                         localized("NotchFit shows a processed version of each photo in System Settings > Wallpaper > Your Photos, and puts your own photos back when you turn it off or quit. For that it needs access to the one folder in which macOS keeps this list. It does not need access to your whole disk, and it never changes your photo files.\n\nIn the next window the folder is already selected: just click Allow."),
                         [localized("Continue"), localized("Later")])
        guard answer == 0 else { settings.photosAccess = .declined; Log.info("folder access: later"); return }
        settings.photosAccess = FolderAccess.ask() ? .allowed : .declined
        if settings.photosAccess == .declined {
            _ = ask(localized("NotchFit has no access to “Your Photos”"),
                    localized("NotchFit still handles all desktops, but the list in System Settings keeps your original photos. To allow it later, choose Repair “Your Photos” in the NotchFit menu."),
                    [localized("OK")])
        }
    }

    /// "Repair “Your Photos”…": looks for everything that is missing or left over and converts it.
    private func repair() {
        if settings.photosAccess != .allowed || !FolderAccess.works() {
            askForAccess()
            guard settings.photosAccess == .allowed else { return }
        }
        convert(reason: "repair", tell: true, findLost: true)
    }

    // MARK: - Quitting

    private func chooseQuit() {
        settingsWork?.cancel()
        putBack(reason: "quit chosen in the menu", stayPaused: true) { [weak self] ok in
            guard let self else { return }
            if ok { self.quit(reason: "your photos are back"); return }
            // The wallpaper files could not be changed: go desktop by desktop, as macOS lets apps do.
            self.controller.release()
            let answer = self.ask(localized("Put the original photos back?"),
                                  localized("NotchFit could not change all desktops at once. It can put the photo back on each desktop when you switch to it, and quits by itself when all are done."),
                                  [localized("Put Back and Quit"), localized("Quit Now"), localized("Cancel")])
            switch answer {
            case 0: self.controller.beginQuit()
            case 1: self.quit(reason: "Quit Now chosen before putting photos back")
            default: self.controller.settingsChanged("quit cancelled")
            }
        }
    }

    private func cancelQuit() {
        Log.info("quit cancelled; \(controller.desktopsLeftToRestore()) desktop(s) still show their processed picture")
        controller.cancelQuit()
    }

    /// Another program, such as an installer, asked NotchFit to quit: the photos go back first.
    func putBackBeforeQuitting(_ done: @escaping () -> Void) {
        settingsWork?.cancel()
        putBack(reason: "another program asked NotchFit to quit", stayPaused: true) { _ in done() }
    }

    func quit(reason: String) {
        let left = controller.desktopsLeftToRestore()
        Log.info("quitting: \(reason)" + (left > 0 ? "; \(left) desktop(s) keep their processed picture" : ""))
        quittingByItself = true
        NSApp.terminate(nil)
    }

    // MARK: - Dialogs

    private func tell(_ result: Result<Batch.Report, Error>) {
        let log = localized("Details are in ~/Library/Logs/NotchFit.log.")
        switch result {
        case .failure:
            _ = ask(localized("NotchFit could not convert everything at once"),
                    localized("Your previous wallpaper settings are back. NotchFit now handles each desktop when you switch to it.") + "\n\n" + log, [localized("OK")])
        case .success(let r):
            var lines: [String] = []
            if r.listError != nil { lines.append(localized("NotchFit could not read the list, so it handled only the desktops.")) }
            if !r.changed { lines.append(localized("Everything was already in order.")) }
            if r.desktops > 0 { lines.append(localized("Desktops changed: %d", r.desktops)) }
            if r.replaced > 0 { lines.append(localized("Photos replaced by their processed version: %d", r.replaced)) }
            if r.added > 0 { lines.append(localized("Missing photos added back: %d", r.added)) }
            if r.removed > 0 { lines.append(localized("Duplicate or broken entries removed: %d", r.removed)) }
            if !r.photosGone.isEmpty { lines.append(localized("Left as they are, because the photo file was moved or deleted: %@", r.photosGone.joined(separator: ", "))) }
            _ = ask(localized("NotchFit is ready"), lines.joined(separator: "\n") + "\n\n" + localized("Your photo files were not changed.") + " " + log, [localized("OK")])
        }
    }

    /// Shows a dialog and returns the index of the button chosen.
    private func ask(_ title: String, _ text: String, _ buttons: [String]) -> Int {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        buttons.forEach { alert.addButton(withTitle: $0) }
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
    }
}
