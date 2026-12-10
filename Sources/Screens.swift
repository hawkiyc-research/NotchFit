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
    let menuBarHeightPt: CGFloat
    let barHeightPx: Int
}

enum Screens {
    static func displayID(_ screen: NSScreen) -> CGDirectDisplayID? {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    static func uuid(_ id: CGDirectDisplayID) -> String? {
        guard let u = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, u) as String
    }

    /// Height (points) of each on-screen menu bar window, keyed by display. The window server owns one
    /// "Menubar" window per display that shows a menu bar; its height is exactly the menu bar height,
    /// which on notched displays is taller than the notch safe area. Listing windows is not free, so callers
    /// cache the result and refresh it only when displays change.
    static func menuBarHeights() -> [CGDirectDisplayID: CGFloat] {
        let level = Int(CGWindowLevelForKey(.mainMenuWindow))
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return [:] }
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetActiveDisplayList(16, &ids, &count)
        var out: [CGDirectDisplayID: CGFloat] = [:]
        for w in list {
            guard (w[kCGWindowLayer as String] as? Int) == level,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = b["X"], let y = b["Y"], let h = b["Height"], h > 0 else { continue }
            // Window bounds and display bounds share the global top-left coordinate space.
            for id in ids.prefix(Int(count)) {
                let db = CGDisplayBounds(id)
                if abs(y - db.minY) < 1, x >= db.minX - 1, x < db.maxX { out[id] = max(out[id] ?? 0, h) }
            }
        }
        return out
    }

    static func geometry(for screen: NSScreen, menuBars: [CGDirectDisplayID: CGFloat], settings: Settings) -> ScreenGeometry? {
        guard let id = displayID(screen), let uuid = uuid(id) else { return nil }
        let scale = screen.backingScaleFactor
        let f = screen.frame
        var menuPt = menuBars[id] ?? 0
        if menuPt <= 0 {
            // Menu bar hidden (auto-hide) or not listed: fall back to the visible-frame inset, the last
            // measured value, the notch height, then the classic menu bar height.
            let inset = f.maxY - screen.visibleFrame.maxY
            if inset > 0 { menuPt = inset }
            else if let cached = settings.cachedMenuBarHeight(uuid) { menuPt = CGFloat(cached) }
            else if screen.safeAreaInsets.top > 0 { menuPt = screen.safeAreaInsets.top }
            else { menuPt = 24 }
        } else {
            settings.cacheMenuBarHeight(uuid, Double(menuPt))
        }
        let pw = Int((f.width * scale).rounded()), ph = Int((f.height * scale).rounded())
        let bar = max(0, min(ph / 3, Int((menuPt * scale).rounded()) + settings.barHeightAdjustPx))
        return ScreenGeometry(displayID: id, uuid: uuid, name: screen.localizedName, isBuiltIn: CGDisplayIsBuiltin(id) != 0,
                              scale: scale, pixelWidth: pw, pixelHeight: ph, menuBarHeightPt: menuPt, barHeightPx: bar)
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
