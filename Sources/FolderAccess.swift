import AppKit

/// Permission for the one folder in which macOS keeps "Your Photos". The user gives it by confirming that folder in
/// an open panel; NotchFit never asks for Full Disk Access. The choice in the panel is the only way: the folder belongs
/// to a part of macOS and not to an app, so macOS refuses without asking whether NotchFit may access it. The
/// permission stays when NotchFit is started again.
enum FolderAccess {
    static var folderExists: Bool { FileManager.default.fileExists(atPath: YourPhotos.dataURL.path) }

    /// Shows the panel with the folder already selected. Returns whether NotchFit can read and write there now.
    static func ask() -> Bool {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.directoryURL = YourPhotos.dataURL
        panel.message = localized("Click Allow to give NotchFit access to this folder. Do not choose another one.")
        panel.prompt = localized("Allow")
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { Log.info("folder access: cancelled"); return false }
        guard url.standardizedFileURL.resolvingSymlinksInPath().path == YourPhotos.dataURL.standardizedFileURL.resolvingSymlinksInPath().path else {
            Log.info("folder access: another folder was chosen: \(url.path)")
            return false
        }
        return works()
    }

    /// Reads the list and writes and removes an empty file next to macOS's copies of the pictures.
    static func works() -> Bool {
        let fm = FileManager.default
        let probe = SystemFiles().copies.appendingPathComponent(".notchfit-\(UUID().uuidString)")
        do {
            _ = try fm.contentsOfDirectory(atPath: YourPhotos.listURL.deletingLastPathComponent().path)
            if fm.fileExists(atPath: YourPhotos.listURL.path) { _ = try Data(contentsOf: YourPhotos.listURL) }
            try Data().write(to: probe)
            try fm.removeItem(at: probe)
            Log.info("folder access: works")
            return true
        } catch {
            Log.error("folder access: \(error.localizedDescription)")
            return false
        }
    }
}
