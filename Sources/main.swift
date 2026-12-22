import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: Controller?
    private var menu: StatusMenu?
    private var flows: Flows?
    private var answering = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Only one instance may manage wallpapers.
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
            Log.info("another NotchFit is running; exiting")
            NSApp.terminate(nil)
            return
        }
        let fm = FileManager.default
        let usedBefore = fm.fileExists(atPath: AppPaths.registry.path)
            || !((try? fm.contentsOfDirectory(atPath: AppPaths.generated.path)) ?? []).isEmpty
            || UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?.isEmpty == false
        AppPaths.ensure()
        let settings = Settings.shared
        let workers = RenderQueue.workerCount(reservedCores: settings.reservedCores)
        Log.info("NotchFit started (\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")); render workers=\(workers.count) [\(workers.reason)]")
        Log.info("Mac model \(Self.macModel), macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        let controller = Controller(settings: settings, registry: Registry(), renders: RenderQueue(workers: workers.count),
                                    hashes: ContentHashes(workers: workers.count))
        self.controller = controller
        let flows = Flows(controller: controller, settings: settings, usedBefore: usedBefore)
        self.flows = flows
        menu = StatusMenu(settings: settings, actions: flows.menuActions) { [weak flows] what in flows?.settingsChanged(what) }
        controller.start()
        flows.launch()
    }

    /// The photos go back before NotchFit quits, whether the user chose that in the menu (see Flows) or another
    /// program such as an installer asks for it. Only when logging out or shutting down NotchFit quits at once: that
    /// must not be held up, and the desktops look the same after the next login.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if flows?.quittingByItself != true {
            let event = NSAppleEventManager.shared().currentAppleEvent
            let d = event?.attributeDescriptor(forKeyword: AEKeyword(0x7768793F))   // 'why?'
            let reason = d.map { $0.enumCodeValue != 0 ? $0.enumCodeValue : $0.typeCodeValue }
            let why: String
            var sessionEnds = true
            switch reason {
            case 0x6C6F676F, 0x726C676F: why = "logging out"          // 'logo', 'rlgo'
            case 0x72727374, 0x72657374: why = "restarting"           // 'rrst', 'rest'
            case 0x7273646E, 0x73687574: why = "shutting down"        // 'rsdn', 'shut'
            default: why = event == nil ? "unknown" : "another program"; sessionEnds = false
            }
            Log.info("asked to quit (\(why)); \(controller?.desktopsLeftToRestore() ?? 0) desktop(s) show a processed picture")
            if !sessionEnds, let flows {
                guard !answering else { return .terminateLater }
                answering = true
                flows.putBackBeforeQuitting { sender.reply(toApplicationShouldTerminate: true) }
                return .terminateLater
            }
        }
        return .terminateNow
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

/// `NotchFit --batch <processed|repair|originals> [folder]`: runs one batch from the command line and prints the log.
/// With a folder, it works on the copies Index.plist and YourPhotos.plist in it, and macOS's own files stay untouched.
func batchOnly(_ args: [String]) -> Int32 {
    let directions: [String: Batch.Direction] = ["processed": .processed(findLost: false), "repair": .processed(findLost: true), "originals": .originals]
    guard args.count > 2, let direction = directions[args[2]] else { print("usage: NotchFit --batch <processed|repair|originals> [folder]"); return 2 }
    Log.toStandardOutput = true
    let registry = Registry()
    var files = SystemFiles()
    if args.count > 3 {
        let folder = URL(fileURLWithPath: args[3], isDirectory: true)
        files = SystemFiles(store: folder.appendingPathComponent("Index.plist"), list: folder.appendingPathComponent("YourPhotos.plist"),
                            copies: folder.appendingPathComponent("Copies", isDirectory: true),
                            backups: folder.appendingPathComponent("Backups", isDirectory: true), reload: { _ in print("(reload)") })
        try? FileManager.default.createDirectory(at: files.copies, withIntermediateDirectories: true)
        registry.readOnly = true
    }
    _ = NSApplication.shared
    _ = registry.recover(from: AppPaths.generated)
    let workers = RenderQueue.workerCount(reservedCores: Settings.shared.reservedCores).count
    let batch = Batch(registry: registry, hashes: ContentHashes(workers: workers), renders: RenderQueue(workers: workers), settings: .shared, files: files)
    let others = NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier == "io.github.hawkiyc.NotchFit" && $0.processIdentifier != getpid() }
    guard args.count > 3 || others.isEmpty else { print("NotchFit is running; quit it first"); return 1 }
    var code: Int32?
    batch.run(direction) { if case .success = $0 { code = 0 } else { code = 1 } }
    while code == nil { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    return code!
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
    let job = RenderJob(original: original,
                        originalDigest: (try? ContentHashes.sha256(URL(fileURLWithPath: original))) ?? "",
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
if CommandLine.arguments.count > 1 && CommandLine.arguments[1] == "--batch" {
    exit(batchOnly(CommandLine.arguments))
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // menu bar only, no Dock icon
app.run()
