import AppKit

/// How the wallpaper picture is laid out, mirroring the choices in System Settings > Wallpaper.
enum Placement: String, Codable, CaseIterable {
    case fill      // "Fill Screen": cover the area, crop the overflow
    case fit       // "Fit to Screen": whole picture visible, gaps painted with the fill colour
    case stretch   // "Stretch to Fill Screen": distort to the area
    case center    // "Center": picture at 1 image pixel = 1 screen pixel, centred
    case tile      // "Tile": picture at 1:1, repeated

    /// Placement implied by the public NSWorkspace options (cannot express Tile).
    static func fromWorkspace(scaling: Int?, clip: Bool?) -> Placement {
        guard let raw = scaling, raw >= 0, let s = NSImageScaling(rawValue: UInt(raw)) else { return .fill }
        switch s {
        case .scaleAxesIndependently: return .stretch
        case .scaleNone: return .center
        case .scaleProportionallyDown: return .fit
        case .scaleProportionallyUpOrDown: return clip == true ? .fill : .fit
        @unknown default: return .fill
        }
    }

    /// Placement implied by the identifier the wallpaper store records ("SizeToFit", "Crop", "Centered", ...).
    static func fromStoreID(_ id: String?) -> Placement? {
        guard let s = id?.lowercased() else { return nil }
        if s.contains("tile") { return .tile }
        if s.contains("stretch") { return .stretch }
        if s.contains("center") || s.contains("centre") { return .center }
        if s.contains("fit") { return .fit }
        if s.contains("crop") || s.contains("fill") { return .fill }
        return nil
    }

    /// The closest placement the public API can set (Tile has no API equivalent).
    var settable: Placement { self == .tile ? .center : self }
}

/// An sRGB-independent colour value as stored by System Settings (generic/calibrated RGB), rounded so
/// values read from different sources compare equal.
struct RGBA: Codable, Hashable, CustomStringConvertible {
    var r: Double, g: Double, b: Double, a: Double

    static let black = RGBA(r: 0, g: 0, b: 0, a: 1)

    init(r: Double, g: Double, b: Double, a: Double) {
        func q(_ v: Double) -> Double { (min(max(v, 0), 1) * 10_000).rounded() / 10_000 }
        self.r = q(r); self.g = q(g); self.b = q(b); self.a = q(a)
    }

    /// Converts any NSColor to calibrated RGB; the wallpaper fill colour is always opaque.
    init?(_ color: NSColor?) {
        guard let c = color?.usingColorSpace(.genericRGB) else { return nil }
        self.init(r: Double(c.redComponent), g: Double(c.greenComponent), b: Double(c.blueComponent), a: 1)
    }

    var nsColor: NSColor { NSColor(calibratedRed: r, green: g, blue: b, alpha: a) }
    var cgColor: CGColor { nsColor.cgColor }
    var description: String { String(format: "rgb(%.4f,%.4f,%.4f)", r, g, b) }
}

/// What the user asked for on one Space: which original picture, laid out how, with which fill colour.
struct Intent: Codable, Equatable {
    var original: String
    var placement: Placement
    var fill: RGBA
}

/// The options this app handed to the system when it set a processed wallpaper; used to tell
/// "the user changed something in System Settings" apart from "nothing changed since we set it".
struct Applied: Codable, Equatable {
    var placement: Placement   // always a settable placement
    var fill: RGBA

    var workspaceOptions: [NSWorkspace.DesktopImageOptionKey: Any] {
        var o: [NSWorkspace.DesktopImageOptionKey: Any] = [.fillColor: fill.nsColor]
        switch placement {
        case .fill:
            o[.imageScaling] = NSNumber(value: NSImageScaling.scaleProportionallyUpOrDown.rawValue)
            o[.allowClipping] = NSNumber(value: true)
        case .fit:
            o[.imageScaling] = NSNumber(value: NSImageScaling.scaleProportionallyUpOrDown.rawValue)
            o[.allowClipping] = NSNumber(value: false)
        case .stretch:
            o[.imageScaling] = NSNumber(value: NSImageScaling.scaleAxesIndependently.rawValue)
            o[.allowClipping] = NSNumber(value: true)
        case .center, .tile:
            o[.imageScaling] = NSNumber(value: NSImageScaling.scaleNone.rawValue)
            o[.allowClipping] = NSNumber(value: false)
        }
        return o
    }

    static func forIntent(_ i: Intent) -> Applied { Applied(placement: i.placement.settable, fill: i.fill) }
}

enum BarColorMode: String {
    case black
    case followFill
}

/// Which displays NotchFit manages. A camera cutout only exists on the built-in display, so that is the default.
enum DisplayScope: String {
    case builtInOnly
    case all
}

enum AppPaths {
    static let support: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("NotchFit", isDirectory: true)
    }()
    static let generated = support.appendingPathComponent("Generated", isDirectory: true)
    static let registry = support.appendingPathComponent("registry.json")
    static let logFile: URL = {
        let base = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Logs/NotchFit.log")
    }()

    static func ensure() {
        try? FileManager.default.createDirectory(at: generated, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: logFile.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    static func isGenerated(_ url: URL) -> Bool {
        url.standardizedFileURL.path.hasPrefix(generated.standardizedFileURL.path + "/")
    }
}
