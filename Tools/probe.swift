// probe: measurement helper used while developing NotchFit.
// Subcommands:
//   info                         print screen geometry, menu bar heights and current wallpaper settings
//   calib <out.png> <w> <h> <dpi> write a calibration image (grid + border) with the given pixel size and DPI
//   set <file> <scaling> <clip> [r g b]
//                                set the wallpaper of the built-in screen (current Space only)
//                                scaling: 0=propDown 1=axesIndependently 2=none 3=propUpOrDown
import AppKit
import ImageIO
import UniformTypeIdentifiers

func builtInScreen() -> NSScreen? {
    NSScreen.screens.first { s in
        guard let id = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return false }
        return CGDisplayIsBuiltin(id) != 0
    } ?? NSScreen.main
}

func displayID(_ s: NSScreen) -> CGDirectDisplayID {
    s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! CGDirectDisplayID
}

func displayUUID(_ id: CGDirectDisplayID) -> String {
    guard let u = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return "?" }
    return CFUUIDCreateString(nil, u) as String
}

// Menu bar windows owned by the window server, one per display that shows a menu bar.
func menuBarWindows() -> [CGRect] {
    let level = Int(CGWindowLevelForKey(.mainMenuWindow))
    guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return [] }
    var out: [CGRect] = []
    for w in list {
        guard (w[kCGWindowLayer as String] as? Int) == level,
              let b = w[kCGWindowBounds as String] as? [String: CGFloat] else { continue }
        let owner = w[kCGWindowOwnerName as String] as? String ?? "?"
        let name = w[kCGWindowName as String] as? String ?? "-"
        let r = CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)
        print("  menubar-layer window: owner=\(owner) name=\(name) bounds=\(r)")
        out.append(r)
    }
    return out
}

func info() {
    print("menu bar layer windows:")
    _ = menuBarWindows()
    for s in NSScreen.screens {
        let id = displayID(s)
        let f = s.frame, v = s.visibleFrame
        print("screen: \(s.localizedName) builtin=\(CGDisplayIsBuiltin(id) != 0) uuid=\(displayUUID(id))")
        print("  frame(pt)=\(f) visible=\(v) scale=\(s.backingScaleFactor)")
        print("  frame.maxY-visible.maxY=\(f.maxY - v.maxY) safeTop=\(s.safeAreaInsets.top) statusBarThickness=\(NSStatusBar.system.thickness)")
        if let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea { print("  auxLeft=\(l) auxRight=\(r)") }
        if let cs = s.colorSpace { print("  colorSpace=\(cs.localizedName ?? "?")") }
        let url = NSWorkspace.shared.desktopImageURL(for: s)
        let o = NSWorkspace.shared.desktopImageOptions(for: s) ?? [:]
        print("  wallpaper=\(url?.path ?? "nil")")
        for (k, val) in o { print("  opt \(k.rawValue)=\(val)") }
    }
}

func calib(_ out: String, _ w: Int, _ h: Int, _ dpi: Double) {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // Mid-gray background, white grid every 100 px, yellow every 500 px.
    ctx.setFillColor(CGColor(gray: 0.35, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    for x in stride(from: 0, to: w, by: 100) {
        ctx.setFillColor(x % 500 == 0 ? CGColor(red: 1, green: 1, blue: 0, alpha: 1) : CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: x, y: 0, width: 2, height: h))
    }
    for y in stride(from: 0, to: h, by: 100) {
        // CG origin is bottom-left; measure grid from the top edge so rows line up with screen rows.
        let yy = h - y - 2
        ctx.setFillColor(y % 500 == 0 ? CGColor(red: 1, green: 1, blue: 0, alpha: 1) : CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: yy, width: w, height: 2))
    }
    // 6 px coloured border: red top, green bottom, blue left, magenta right.
    ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); ctx.fill(CGRect(x: 0, y: h - 6, width: w, height: 6))
    ctx.setFillColor(CGColor(red: 0, green: 1, blue: 0, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: 6))
    ctx.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 6, height: h))
    ctx.setFillColor(CGColor(red: 1, green: 0, blue: 1, alpha: 1)); ctx.fill(CGRect(x: w - 6, y: 0, width: 6, height: h))
    let img = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi] as CFDictionary)
    print(CGImageDestinationFinalize(dest) ? "wrote \(out) \(w)x\(h) @\(dpi)dpi" : "FAILED")
}

func set(_ file: String, _ scaling: Int, _ clip: Bool, _ rgb: [Double]?) {
    guard let s = builtInScreen() else { print("no screen"); return }
    var o: [NSWorkspace.DesktopImageOptionKey: Any] = [
        .imageScaling: NSNumber(value: scaling),
        .allowClipping: NSNumber(value: clip),
    ]
    // System Settings stores fill colours in the generic (calibrated) RGB space, so use the same one.
    if let c = rgb { o[.fillColor] = NSColor(calibratedRed: c[0], green: c[1], blue: c[2], alpha: 1) }
    do {
        try NSWorkspace.shared.setDesktopImageURL(URL(fileURLWithPath: file), for: s, options: o)
        print("set ok")
    } catch { print("set FAILED: \(error)") }
    // Read back immediately to confirm what the system recorded.
    print("readback url=\(NSWorkspace.shared.desktopImageURL(for: s)?.path ?? "nil")")
    for (k, v) in NSWorkspace.shared.desktopImageOptions(for: s) ?? [:] { print("readback opt \(k.rawValue)=\(v)") }
}

// Live Space layout from the (private) SkyLight API, looked up dynamically so a missing symbol is harmless.
func spaces() {
    guard let sl = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY) else { print("no SkyLight"); return }
    typealias ConnFn = @convention(c) () -> Int32
    typealias CopyFn = @convention(c) (Int32) -> Unmanaged<CFArray>?
    guard let c = dlsym(sl, "CGSMainConnectionID") ?? dlsym(sl, "SLSMainConnectionID"),
          let s = dlsym(sl, "CGSCopyManagedDisplaySpaces") ?? dlsym(sl, "SLSCopyManagedDisplaySpaces") else { print("symbols missing"); return }
    let conn = unsafeBitCast(c, to: ConnFn.self)()
    guard let arr = unsafeBitCast(s, to: CopyFn.self)(conn)?.takeRetainedValue() as? [[String: Any]] else { print("no data"); return }
    for d in arr {
        let cur = (d["Current Space"] as? [String: Any])?["uuid"] as? String ?? "?"
        print("display \(d["Display Identifier"] ?? "?") current=\(cur)")
        for sp in d["Spaces"] as? [[String: Any]] ?? [] {
            print("  space uuid=\(sp["uuid"] ?? "?") id=\(sp["ManagedSpaceID"] ?? "?") type=\(sp["type"] ?? "?")")
        }
    }
}

let a = CommandLine.arguments
switch a.count > 1 ? a[1] : "" {
case "info": info()
case "spaces": spaces()
case "windows" where a.count == 3:
    // List every window (on- or off-screen) owned by a process name, with layer and bounds.
    let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
    for w in list where (w[kCGWindowOwnerName as String] as? String) == a[2] {
        print("layer=\(w[kCGWindowLayer as String] ?? "?") onscreen=\(w[kCGWindowIsOnscreen as String] ?? "?") bounds=\(w[kCGWindowBounds as String] ?? "?")")
    }
case "calib" where a.count == 6: calib(a[2], Int(a[3])!, Int(a[4])!, Double(a[5])!)
case "set" where a.count >= 5:
    let rgb = a.count == 8 ? [Double(a[5])!, Double(a[6])!, Double(a[7])!] : nil
    set(a[2], Int(a[3])!, a[4] == "1", rgb)
default:
    print("usage: probe info | calib <out> <w> <h> <dpi> | set <file> <scaling> <clip 0|1> [r g b]")
}
