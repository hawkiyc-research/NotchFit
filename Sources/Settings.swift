import Foundation

/// User preferences backed by UserDefaults (domain "io.github.hawkiyc.NotchFit").
/// One shared instance: preferences are process-wide and UserDefaults is already thread-safe.
final class Settings {
    static let shared = Settings()

    private enum K {
        static let enabled = "enabled"
        static let fitBelowMenuBar = "fitBelowMenuBar"
        static let barColorMode = "barColorMode"
        static let roundCorners = "roundCorners"
        static let cornerRadius = "cornerRadius"
        static let displayScope = "displayScope"
        static let barHeightAdjust = "barHeightAdjust"
        static let reservedCores = "reservedCores"
        static let pollInterval = "pollInterval"
        static let menuBarHeights = "menuBarHeights"
    }

    private let d = UserDefaults.standard
    /// Bumped on every user-visible change so evaluations can tell settings apart.
    private(set) var revision = 0

    private init() {
        d.register(defaults: [
            K.enabled: true,
            K.fitBelowMenuBar: true,
            K.barColorMode: BarColorMode.black.rawValue,
            K.roundCorners: false,
            K.cornerRadius: 10.0,       // points
            K.displayScope: DisplayScope.builtInOnly.rawValue,
            K.barHeightAdjust: 0,       // pixels, for fine tuning the bar edge
            K.reservedCores: 6,         // cores left free for the user when rendering in parallel
            K.pollInterval: 2.0,        // seconds, fallback check for wallpaper changes
        ])
    }

    private func bump() { revision += 1 }

    var enabled: Bool {
        get { d.bool(forKey: K.enabled) }
        set { d.set(newValue, forKey: K.enabled); bump() }
    }

    /// On: lay the picture out in the area below the menu bar. Off: lay it out on the whole screen and paint
    /// the bar over it (TopNotch behaviour).
    var fitBelowMenuBar: Bool {
        get { d.bool(forKey: K.fitBelowMenuBar) }
        set { d.set(newValue, forKey: K.fitBelowMenuBar); bump() }
    }

    var barColorMode: BarColorMode {
        get { BarColorMode(rawValue: d.string(forKey: K.barColorMode) ?? "") ?? .black }
        set { d.set(newValue.rawValue, forKey: K.barColorMode); bump() }
    }

    var roundCorners: Bool {
        get { d.bool(forKey: K.roundCorners) }
        set { d.set(newValue, forKey: K.roundCorners); bump() }
    }

    var cornerRadiusPt: Double { max(0, d.double(forKey: K.cornerRadius)) }

    var displayScope: DisplayScope {
        get { DisplayScope(rawValue: d.string(forKey: K.displayScope) ?? "") ?? .builtInOnly }
        set { d.set(newValue.rawValue, forKey: K.displayScope); bump() }
    }

    /// Whether NotchFit manages this display under the current scope.
    func manages(_ geo: ScreenGeometry) -> Bool {
        displayScope == .all || geo.isBuiltIn
    }

    var barHeightAdjustPx: Int { d.integer(forKey: K.barHeightAdjust) }

    /// NOTCHFIT_RESERVED_CORES overrides the stored value.
    var reservedCores: Int {
        if let s = ProcessInfo.processInfo.environment["NOTCHFIT_RESERVED_CORES"], let v = Int(s) { return max(0, v) }
        return max(0, d.integer(forKey: K.reservedCores))
    }

    var pollInterval: TimeInterval { max(0.5, d.double(forKey: K.pollInterval)) }

    /// Last menu bar height (points) seen per display UUID, used while the menu bar is hidden.
    func cachedMenuBarHeight(_ display: String) -> Double? {
        (d.dictionary(forKey: K.menuBarHeights) as? [String: Double])?[display]
    }

    func cacheMenuBarHeight(_ display: String, _ value: Double) {
        var all = (d.dictionary(forKey: K.menuBarHeights) as? [String: Double]) ?? [:]
        guard all[display] != value else { return }
        all[display] = value
        d.set(all, forKey: K.menuBarHeights)
    }
}
