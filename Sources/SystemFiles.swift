import Foundation

/// Edits the two files in which macOS records wallpapers: the desktop store (which picture each Space shows) and
/// the "Your Photos" list. Neither format is documented, so an edit only ever replaces picture entries it fully
/// understands, keeps everything else byte for byte, and gives up on anything unexpected.
/// Pure functions on data; `SystemFiles` does the reading and writing.
enum DesktopStoreEditor {
    /// Where an entry sits in the store, for example ["Spaces", id, "Displays", uuid].
    typealias Path = [String]

    struct Entry {
        let path: Path
        let choice: StoredChoice
    }

    static func root(_ data: Data) -> [String: Any]? {
        guard let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              root["Spaces"] is [String: Any] else { return nil }
        return root
    }

    /// Every entry that names a single picture file, including Spaces and displays that are not connected now.
    static func pictures(_ root: [String: Any]) -> [Entry] {
        var paths: [Path] = [["SystemDefault"], ["AllSpacesAndDisplays"]]
        paths += (root["Displays"] as? [String: Any] ?? [:]).keys.sorted().map { ["Displays", $0] }
        for (id, value) in (root["Spaces"] as? [String: Any] ?? [:]).sorted(by: { $0.key < $1.key }) {
            paths.append(["Spaces", id, "Default"])
            paths += ((value as? [String: Any])?["Displays"] as? [String: Any] ?? [:]).keys.sorted().map { ["Spaces", id, "Displays", $0] }
        }
        return paths.compactMap { path in
            guard let node = node(root, path), let choice = StoredChoice(entry: node), choice.isPlainImage, choice.url != nil else { return nil }
            return Entry(path: path, choice: choice)
        }
    }

    /// The entry that decides what a display shows on a Space.
    static func path(_ root: [String: Any], space: String, display: String) -> Path {
        let own: Path = ["Spaces", space, "Displays", display]
        return node(root, own) != nil ? own : ["Spaces", space, "Default"]
    }

    static func node(_ root: [String: Any], _ path: Path) -> [String: Any]? {
        var current: Any? = root
        for key in path { current = (current as? [String: Any])?[key] }
        return current as? [String: Any]
    }

    /// Points entries at other pictures. Placement, colour and the screen saver stay as they are.
    /// Nil if any of the entries does not have the expected form.
    static func replacing(_ root: [String: Any], _ pictures: [Path: URL], now: Date = Date()) -> [String: Any]? {
        var root = root
        for (path, url) in pictures {
            guard var entry = node(root, path), var desktop = entry["Desktop"] as? [String: Any],
                  var content = desktop["Content"] as? [String: Any], var choices = content["Choices"] as? [[String: Any]], choices.count == 1,
                  let blob = choices[0]["Configuration"] as? Data,
                  var config = try? PropertyListSerialization.propertyList(from: blob, format: nil) as? [String: Any],
                  config["url"] is [String: Any] else { return nil }
            config["url"] = ["relative": url.absoluteString]
            guard let newBlob = try? PropertyListSerialization.data(fromPropertyList: config, format: .binary, options: 0) else { return nil }
            choices[0]["Configuration"] = newBlob
            content["Choices"] = choices
            desktop["Content"] = content
            desktop["LastSet"] = now
            entry["Desktop"] = desktop
            root = setting(root, path[...], entry)
        }
        return root
    }

    private static func setting(_ dict: [String: Any], _ path: ArraySlice<String>, _ value: [String: Any]) -> [String: Any] {
        var dict = dict
        let key = path.first!
        dict[key] = path.count == 1 ? value : setting(dict[key] as? [String: Any] ?? [:], path.dropFirst(), value)
        return dict
    }

    static func data(_ root: [String: Any]) -> Data? {
        try? PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0)
    }
}

/// The system's files as NotchFit uses them. All paths can be replaced, so that tests run on copies.
struct SystemFiles {
    var store = WallpaperStore.indexURL
    var list = YourPhotos.listURL
    /// Where macOS keeps its copies of the pictures in the list.
    var copies = YourPhotos.containerURL.appendingPathComponent("Data/Library/Caches", isDirectory: true)
    var backups = AppPaths.support.appendingPathComponent("Backups", isDirectory: true)
    /// Makes macOS read the files again. Replaced in tests.
    var reload: (_ listChanged: Bool) -> Void = SystemFiles.restartWallpaperPrograms

    enum Failure: Error, CustomStringConvertible {
        case unknownFormat(String), changedMeanwhile, cannotWrite(String), notTaken(String)
        var description: String {
            switch self {
            case .unknownFormat(let f): return "\(f) has a form NotchFit does not know; nothing was changed"
            case .changedMeanwhile: return "the wallpaper settings changed meanwhile"
            case .cannotWrite(let s): return "cannot write: \(s)"
            case .notTaken(let s): return "macOS did not take the change: \(s)"
            }
        }
    }

    /// Copies both files aside before they are changed. The oldest backup is kept for good, because it shows the
    /// state before NotchFit's first change; besides it, the `keep` latest ones stay.
    func backUp(store storeData: Data, list listData: Data?, keep: Int = 10) throws {
        let fm = FileManager.default
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss-SSS"
        let folder = backups.appendingPathComponent(f.string(from: Date()), isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try storeData.write(to: folder.appendingPathComponent("Index.plist"))
        try listData?.write(to: folder.appendingPathComponent("YourPhotos.plist"))
        let all = ((try? fm.contentsOfDirectory(atPath: backups.path)) ?? []).filter { $0.count == 19 && $0.first?.isNumber == true }.sorted()
        for name in all.dropFirst().dropLast(keep) { try? fm.removeItem(at: backups.appendingPathComponent(name)) }
    }

    static func write(_ data: Data, to url: URL) throws {
        let mode = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.posixPermissions]
        do { try data.write(to: url, options: .atomic) } catch { throw Failure.cannotWrite("\(url.lastPathComponent): \(error.localizedDescription)") }
        if let mode { try? FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path) }
    }

    /// macOS reads both files only when its wallpaper programs start; launchd starts them again at once.
    /// The list goes through the preferences service, which has to forget its copy first.
    static func restartWallpaperPrograms(listChanged: Bool) {
        let names = listChanged ? ["cfprefsd", "WallpaperImageExtension", "WallpaperAgent"] : ["WallpaperAgent"]
        for name in names {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            p.arguments = ["-u", NSUserName(), name]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            do { try p.run(); p.waitUntilExit() } catch { Log.error("cannot restart \(name): \(error)") }
        }
        Log.info("restarted \(names.joined(separator: ", "))")
    }
}
