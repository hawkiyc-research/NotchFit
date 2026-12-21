import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: Controller?
    private var menu: StatusMenu?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Only one instance may manage wallpapers.
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
            Log.info("another NotchFit is running; exiting")
            NSApp.terminate(nil)
            return
        }
        AppPaths.ensure()
        let settings = Settings.shared
        let workers = RenderQueue.workerCount(reservedCores: settings.reservedCores)
        Log.info("NotchFit started (\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")); render workers=\(workers.count) [\(workers.reason)]")
        Log.info("Mac model \(Self.macModel), macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        let controller = Controller(settings: settings, registry: Registry(), renders: RenderQueue(workers: workers.count))
        self.controller = controller
        menu = StatusMenu(settings: settings) { [weak controller] what in controller?.settingsChanged(what) }
        controller.start()
    }

    /// Model identifier such as "Mac17,8"; only written to the log.
    private static var macModel: String {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 0 else { return "unknown" }
        var buffer = [CChar](repeating: 0, count: size)
        return sysctlbyname("hw.model", &buffer, &size, nil, 0) == 0 ? String(cString: buffer) : "unknown"
    }

    /// Opening NotchFit again while it runs does nothing; everything lives in the menu bar icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        false
    }
}

/// Offline render for testing the layout without touching any wallpaper:
///   NotchFit --render <picture> <fill|fit|stretch|center|tile> <outdir> [--size WxH] [--bar PX] [--over]
///            [--round PX] [--fill r,g,b] [--barfill]
func offlineRender(_ args: [String]) -> Int32 {
    guard args.count >= 5, let placement = Placement(rawValue: args[3]) else {
        print("usage: NotchFit --render <picture> <placement> <outdir> [--size WxH] [--bar PX] [--over] [--round PX] [--fill r,g,b] [--barfill]")
        return 2
    }
    func value(_ flag: String) -> String? { args.firstIndex(of: flag).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }
    let size = (value("--size") ?? "4112x2658").split(separator: "x").compactMap { Int($0) }
    let fillParts = (value("--fill") ?? "0,0,0").split(separator: ",").compactMap { Double($0) }
    let fill = RGBA(r: fillParts[0], g: fillParts[1], b: fillParts[2], a: 1)
    let original = URL(fileURLWithPath: args[2]).standardizedFileURL.path
    let attrs = (try? FileManager.default.attributesOfItem(atPath: original)) ?? [:]
    let job = RenderJob(original: original,
                        originalSize: (attrs[.size] as? NSNumber)?.int64Value ?? 0,
                        originalModified: (attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0,
                        placement: placement, fill: fill, barColor: args.contains("--barfill") ? fill : .black,
                        fitBelowBar: !args.contains("--over"), cornerRadiusPx: Int(value("--round") ?? "0") ?? 0,
                        width: size[0], height: size[1], barHeightPx: Int(value("--bar") ?? "78") ?? 78, scale: 2)
    let dir = URL(fileURLWithPath: args[4], isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let start = Date()
    do {
        let out = try Renderer.render(job, into: dir)
        print("\(out.path) \(Int(Date().timeIntervalSince(start) * 1000)) ms")
        return 0
    } catch {
        print("failed: \(error)")
        return 1
    }
}

if CommandLine.arguments.count > 1 && CommandLine.arguments[1] == "--render" {
    exit(offlineRender(CommandLine.arguments))
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // menu bar only, no Dock icon
app.run()
