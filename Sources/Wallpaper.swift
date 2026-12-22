import AppKit
import ImageIO

/// The wallpaper of a screen's current Space as reported by the public NSWorkspace API.
struct WorkspaceState: Equatable {
    let url: URL
    let scaling: Int?
    let clip: Bool?
    let fill: RGBA?

    var placement: Placement { Placement.fromWorkspace(scaling: scaling, clip: clip) }

    static func read(_ screen: NSScreen) -> WorkspaceState? {
        guard let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return nil }
        let o = NSWorkspace.shared.desktopImageOptions(for: screen) ?? [:]
        return WorkspaceState(url: url.standardizedFileURL,
                              scaling: (o[.imageScaling] as? NSNumber)?.intValue,
                              clip: (o[.allowClipping] as? NSNumber)?.boolValue,
                              fill: RGBA(o[.fillColor] as? NSColor))
    }

    /// The same options for setting the picture again.
    var options: [NSWorkspace.DesktopImageOptionKey: Any] {
        var o: [NSWorkspace.DesktopImageOptionKey: Any] = [:]
        if let scaling { o[.imageScaling] = NSNumber(value: scaling) }
        if let clip { o[.allowClipping] = NSNumber(value: clip) }
        if let fill { o[.fillColor] = fill.nsColor }
        return o
    }

    var signature: String { "\(url.path)|\(scaling.map(String.init) ?? "-")|\(clip.map { $0 ? "1" : "0" } ?? "-")|\(fill?.description ?? "-")" }
}

/// One wallpaper choice recorded in the system wallpaper store.
struct StoredChoice {
    static let imageProvider = "com.apple.wallpaper.choice.image"

    let provider: String
    let url: URL?
    let placementID: String?
    let fill: RGBA?
    let isShuffle: Bool

    var isPlainImage: Bool { provider == Self.imageProvider && !isShuffle }
}

/// Read-only view of ~/Library/Application Support/com.apple.wallpaper/Store/Index.plist.
/// The format is not documented, so every lookup is optional and callers fall back to NSWorkspace.
struct WallpaperStore {
    static let directory: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/com.apple.wallpaper/Store", isDirectory: true)
    static let indexURL = directory.appendingPathComponent("Index.plist")

    private let root: [String: Any]

    static func load() -> WallpaperStore? {
        guard let data = try? Data(contentsOf: indexURL),
              let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        return WallpaperStore(root: root)
    }

    /// Most specific entry for a Space on a display: Space+display, Space default, display, then global.
    func choice(space: String, display: String) -> StoredChoice? {
        if let sp = (root["Spaces"] as? [String: Any])?[space] as? [String: Any] {
            if let d = (sp["Displays"] as? [String: Any])?[display] as? [String: Any], let c = Self.decode(d) { return c }
            if let d = sp["Default"] as? [String: Any], let c = Self.decode(d) { return c }
        }
        if let d = (root["Displays"] as? [String: Any])?[display] as? [String: Any], let c = Self.decode(d) { return c }
        if let d = root["AllSpacesAndDisplays"] as? [String: Any] { return Self.decode(d) }
        return nil
    }

    /// Names of NotchFit's processed files referenced anywhere in the store: every Space, every display and
    /// leftover entries alike. Nested property lists stored as Data are searched too.
    func referencedGeneratedFiles() -> Set<String> {
        let prefix = AppPaths.generated.standardizedFileURL.path + "/"
        var names = Set<String>()
        func visit(_ value: Any) {
            switch value {
            case let dict as [String: Any]:
                dict.values.forEach(visit)
            case let array as [Any]:
                array.forEach(visit)
            case let string as String:
                // Stored as file:// URL strings (percent-encoded) or, possibly, plain paths.
                let path = URL(string: string).flatMap { $0.isFileURL ? $0.standardizedFileURL.path : nil } ?? string
                if path.hasPrefix(prefix) { names.insert(URL(fileURLWithPath: path).lastPathComponent) }
            case let data as Data:
                if let inner = try? PropertyListSerialization.propertyList(from: data, format: nil) { visit(inner) }
            default:
                break
            }
        }
        visit(root)
        return names
    }

    private static func decode(_ entry: [String: Any]) -> StoredChoice? { StoredChoice(entry: entry) }
}

extension StoredChoice {
    private static func plist(_ v: Any?) -> [String: Any]? {
        guard let data = v as? Data else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }

    init?(entry: [String: Any]) {
        guard let desk = entry["Desktop"] as? [String: Any],
              let content = desk["Content"] as? [String: Any],
              let first = (content["Choices"] as? [[String: Any]])?.first,
              let provider = first["Provider"] as? String else { return nil }
        var url: URL?
        if let cfg = Self.plist(first["Configuration"]),
           let rel = (cfg["url"] as? [String: Any])?["relative"] as? String {
            url = URL(string: rel)?.standardizedFileURL
        }
        let values = Self.plist(content["EncodedOptionValues"])?["values"] as? [String: Any]
        let placementID = (((values?["placement"] as? [String: Any])?["picker"] as? [String: Any])?["_0"] as? [String: Any])?["id"] as? String
        var fill: RGBA?
        if let comps = ((((values?["color"] as? [String: Any])?["color"] as? [String: Any])?["_0"] as? [String: Any])?["color"] as? [String: Any])?["components"] as? [Double],
           comps.count >= 3 {
            fill = RGBA(r: comps[0], g: comps[1], b: comps[2], a: 1)
        }
        let shuffle = content["Shuffle"]
        let isShuffle = !(shuffle == nil || (shuffle as? String) == "$null")
        self.init(provider: provider, url: url, placementID: placementID, fill: fill, isShuffle: isShuffle)
    }
}

enum Originals {
    /// A picture this app can process: a readable single-frame image file that is not one of ours and not a
    /// system placeholder. Multi-frame (dynamic) HEIC files are handled separately.
    static func isUsable(_ url: URL) -> Bool {
        let path = url.path
        guard url.isFileURL, !AppPaths.isGenerated(url), !path.hasPrefix("/System/"),
              FileManager.default.isReadableFile(atPath: path),
              let src = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return false }
        return CGImageSourceGetCount(src) >= 1
    }

    static func frameCount(_ url: URL) -> Int {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return 0 }
        return CGImageSourceGetCount(src)
    }
}
