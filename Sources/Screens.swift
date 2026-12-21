import AppKit

/// Geometry of one display as needed for rendering a wallpaper for it.
struct ScreenGeometry: Equatable {
    let displayID: CGDirectDisplayID
    let uuid: String
    let name: String
    let isBuiltIn: Bool
    let scale: CGFloat
    let pixelWidth: Int
    let pixelHeight: Int
    /// False only for secondary displays while "Displays have separate Spaces" is off.
    let hasMenuBar: Bool
    let menuBarHeightPt: CGFloat
    /// Where the menu bar height came from, for the log.
    let menuBarSource: String
    /// Size of the camera cutout in points; zero when the screen has none (or the current resolution avoids it).
    let cutoutPt: CGSize
    let barHeightPx: Int

    /// One line for the log, so that a problem on another Mac model can be diagnosed from its log alone.
    var summary: String {
        func n(_ v: CGFloat) -> String { String(format: "%g", Double(v)) }
        return "\(isBuiltIn ? "built-in" : "external") \(n(CGFloat(pixelWidth) / scale))x\(n(CGFloat(pixelHeight) / scale))pt @\(n(scale))x "
            + "(\(pixelWidth)x\(pixelHeight)px), cutout \(cutoutPt == .zero ? "none" : "\(n(cutoutPt.width))x\(n(cutoutPt.height))pt"), "
            + (hasMenuBar ? "menu bar \(n(menuBarHeightPt))pt from \(menuBarSource), bar \(barHeightPx)px" : "no menu bar")
    }
}

enum Screens {
    static func displayID(_ screen: NSScreen) -> CGDirectDisplayID? {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    static func uuid(_ id: CGDirectDisplayID) -> String? {
        guard let u = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, u) as String
    }

    private typealias MenuBarHeightFn = @convention(c) (UInt32, UnsafeMutablePointer<UInt32>) -> Int32
    /// The window server's own record of a display's menu bar height (private SkyLight API, looked up at run time).
    private static let menuBarHeightFn: MenuBarHeightFn? = {
        guard let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let f = dlsym(h, "SLSGetDisplayMenubarHeight") else {
            Log.error("menu bar height query unavailable; measuring the menu bar window instead")
            return nil
        }
        return unsafeBitCast(f, to: MenuBarHeightFn.self)
    }()

    /// Menu bar height (points) of a display as recorded by the window server.
    private static func queriedMenuBarHeight(_ id: CGDirectDisplayID) -> CGFloat? {
        guard let fn = menuBarHeightFn else { return nil }
        var h: UInt32 = 0
        return fn(id, &h) == 0 && h > 0 ? CGFloat(h) : nil
    }

    /// Fallback: height of the window server's own "Menubar" window. The server keeps one per Space, including
    /// those not on screen. Windows of other apps can share the menu bar's level, so only windows owned by the
    /// window server that span the whole display count.
    private static func menuBarWindowHeight(_ id: CGDirectDisplayID) -> CGFloat? {
        let level = Int(CGWindowLevelForKey(.mainMenuWindow))
        guard let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else { return nil }
        let db = CGDisplayBounds(id)
        return list.compactMap { w -> CGFloat? in
            guard (w[kCGWindowLayer as String] as? Int) == level,
                  (w[kCGWindowOwnerName as String] as? String) == "Window Server",
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = b["X"], let width = b["Width"], let h = b["Height"], h > 0,
                  abs(x - db.minX) < 1, abs(width - db.width) < 1 else { return nil }
            return h
        }.max()
    }

    /// Size of the camera cutout (notch or camera hole) as reported by macOS, in points.
    private static func cutout(_ screen: NSScreen) -> CGSize {
        let top = screen.safeAreaInsets.top
        guard top > 0 else { return .zero }
        guard let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea else { return CGSize(width: 0, height: top) }
        return CGSize(width: max(0, r.minX - l.maxX), height: top)
    }

    /// Everything is read from the system on every call: the same cutout covers a different number of pixels at
    /// each resolution, so neither the Mac model nor an earlier measurement can stand in for the current value.
    static func geometry(for screen: NSScreen, settings: Settings) -> ScreenGeometry? {
        guard let id = displayID(screen), let uuid = uuid(id) else { return nil }
        let scale = screen.backingScaleFactor
        let f = screen.frame
        let pw = Int((f.width * scale).rounded()), ph = Int((f.height * scale).rounded())
        let cutout = cutout(screen)
        // With shared Spaces only the primary display (always first) has a menu bar. AppKit reports this setting
        // correctly only once NSApplication exists (measured on macOS 27.3: always false before that).
        let hasMenuBar = NSScreen.screensHaveSeparateSpaces || screen == NSScreen.screens.first

        var menuPt: CGFloat = 0
        var source = "none"
        if hasMenuBar {
            let inset = f.maxY - screen.visibleFrame.maxY
            if let h = queriedMenuBarHeight(id) { (menuPt, source) = (h, "system query") }
            else if let h = menuBarWindowHeight(id) { (menuPt, source) = (h, "menu bar window") }
            else if inset > 0 { (menuPt, source) = (inset, "visible area") }
            else { (menuPt, source) = (24, "default") }
            // The bar must always reach the bottom of the cutout, or the cutout would stick out below it.
            if menuPt < cutout.height { (menuPt, source) = (cutout.height, "camera cutout") }
        }
        let bar = hasMenuBar ? max(0, min(ph / 3, Int((menuPt * scale).rounded()) + settings.barHeightAdjustPx)) : 0
        return ScreenGeometry(displayID: id, uuid: uuid, name: screen.localizedName, isBuiltIn: CGDisplayIsBuiltin(id) != 0,
                              scale: scale, pixelWidth: pw, pixelHeight: ph, hasMenuBar: hasMenuBar,
                              menuBarHeightPt: menuPt, menuBarSource: source, cutoutPt: cutout, barHeightPx: bar)
    }
}

/// Live Space layout through the private SkyLight API. Looked up at run time so that a future macOS
/// without these symbols only loses the per-Space extras (Tile detection, pre-rendering), not the app.
final class SpaceTracker {
    static let shared = SpaceTracker()

    struct DisplaySpaces {
        let current: String
        let all: [String]
    }

    private typealias ConnFn = @convention(c) () -> Int32
    private typealias CopyFn = @convention(c) (Int32) -> Unmanaged<CFArray>?
    private let connection: Int32?
    private let copySpaces: CopyFn?

    private init() {
        guard let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let c = dlsym(h, "SLSMainConnectionID") ?? dlsym(h, "CGSMainConnectionID"),
              let s = dlsym(h, "SLSCopyManagedDisplaySpaces") ?? dlsym(h, "CGSCopyManagedDisplaySpaces") else {
            connection = nil; copySpaces = nil
            Log.error("SkyLight Space API unavailable; Tile detection and pre-rendering are disabled")
            return
        }
        connection = unsafeBitCast(c, to: ConnFn.self)()
        copySpaces = unsafeBitCast(s, to: CopyFn.self)
    }

    /// Display UUID -> current and all Space UUIDs. "Main" (shared Spaces) maps to the main display.
    func snapshot() -> [String: DisplaySpaces]? {
        guard let conn = connection, let fn = copySpaces,
              let arr = fn(conn)?.takeRetainedValue() as? [[String: Any]] else { return nil }
        var out: [String: DisplaySpaces] = [:]
        for d in arr {
            var key = d["Display Identifier"] as? String ?? ""
            if key == "Main", let u = Screens.uuid(CGMainDisplayID()) { key = u }
            let current = (d["Current Space"] as? [String: Any])?["uuid"] as? String ?? ""
            let all = (d["Spaces"] as? [[String: Any]] ?? []).compactMap { $0["uuid"] as? String }
            out[key] = DisplaySpaces(current: current, all: all)
        }
        return out
    }
}
