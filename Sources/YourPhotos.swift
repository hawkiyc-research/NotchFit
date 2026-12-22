import Foundation

/// "Your Photos" in System Settings > Wallpaper.
///
/// The list belongs to the system's wallpaper extension and is stored in its container, at the same place on every
/// Mac since macOS 26. NotchFit needs the user's permission for that one folder (see FolderAccess); without it
/// `read()` fails and NotchFit works from its own records only.
enum YourPhotos {
    static let containerURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Containers/com.apple.wallpaper.extension.image", isDirectory: true)
    /// The part of the container that holds the list and the copies, and the folder the user has to allow: macOS
    /// protects this one, and permission for the container around it does not count.
    static let dataURL = containerURL.appendingPathComponent("Data", isDirectory: true)
    static let listURL = dataURL.appendingPathComponent("Library/Preferences/com.apple.wallpaper.extension.image.plist")
    static let key = "ChoiceRequests.ImageFiles"

    struct Entry {
        /// The file that was chosen.
        let source: URL
        /// The system's own copy of it (same bytes), kept while the entry exists.
        let copy: URL?
        /// Bundle identifier of the app that added it; nil for System Settings' own entries.
        let owner: String?
        let added: Date?
        /// The entry exactly as macOS stored it; written back unchanged for entries NotchFit leaves alone.
        var raw: Any = Data()

        /// A readable file with the entry's content: the chosen file, otherwise the system's copy.
        var content: URL? {
            if FileManager.default.isReadableFile(atPath: source.path) { return source }
            if let copy, FileManager.default.isReadableFile(atPath: copy.path) { return copy }
            return nil
        }
    }

    enum ReadError: Error, CustomStringConvertible {
        case notAllowed(String), unknownFormat
        var description: String {
            switch self {
            case .notAllowed(let s): return "not allowed to read the list: \(s)"
            case .unknownFormat: return "the list has an unknown format"
            }
        }
    }

    static func read(from url: URL = listURL) -> Result<[Entry], ReadError> {
        let data: Data
        do { data = try Data(contentsOf: url) } catch { return .failure(.notAllowed(error.localizedDescription)) }
        return parse(data)
    }

    static func parse(_ data: Data) -> Result<[Entry], ReadError> {
        guard let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return .failure(.unknownFormat)
        }
        guard let rows = root[key] as? [Any] else { return .success([]) }   // nothing added yet
        var entries: [Entry] = []
        for row in rows {
            let dict: [String: Any]?
            if let d = row as? Data { dict = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Any] }
            else { dict = row as? [String: Any] }
            guard let e = dict, let source = fileURL(e["originalURL"]) else { return .failure(.unknownFormat) }
            entries.append(Entry(source: source, copy: fileURL(e["copyURL"]),
                                 owner: e["originatingBundleIdentifier"] as? String, added: e["dateAdded"] as? Date, raw: row))
        }
        return .success(entries)
    }

    /// The list file with other entries; everything else in it stays. Nil if the file has an unknown form.
    static func replacing(_ data: Data, with rows: [Any]) -> Data? {
        guard var root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        root[key] = rows
        return try? PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0)
    }

    /// A new entry in the form macOS writes. It names no app as its owner: macOS removes an app's older entries
    /// whenever that app sets a picture, and leaves entries without an owner alone.
    static func row(source: URL, copy: URL, added: Date) -> Data? {
        guard let bookmark = try? source.bookmarkData(options: [.minimalBookmark], includingResourceValuesForKeys: nil, relativeTo: nil) else { return nil }
        let entry: [String: Any] = ["dateAdded": added, "originalURL": ["relative": source.absoluteString],
                                    "originalURLBookmarkData": bookmark, "copyURL": ["relative": copy.absoluteString]]
        return try? PropertyListSerialization.data(fromPropertyList: entry, format: .binary, options: 0)
    }

    /// URLs are stored as {"relative": "file://..."}, possibly with a base.
    private static func fileURL(_ value: Any?) -> URL? {
        guard let d = value as? [String: Any], let rel = d["relative"] as? String else { return nil }
        let base = fileURL(d["base"])
        guard let u = URL(string: rel, relativeTo: base), u.isFileURL else { return nil }
        return u.standardizedFileURL
    }
}
