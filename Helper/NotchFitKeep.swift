import AppKit

/// Sets a wallpaper as a plain program, so that macOS keeps its entry in "Your Photos": macOS deletes an app's
/// older entries but not those of a program that is not an app. See Sources/PhotoList.swift.
///   NotchFitKeep <display ID> <picture> [space=<Space UUID>]
///       sets the picture already on screen once more, with its current options
/// With a Space, nothing is set unless that Space is the one shown on the display.
/// Exit codes: 0 done, 1 macOS refused, 2 wrong arguments, 3 another picture or Space is on screen (nothing is
/// changed), 4 the Space changed while the picture was being set (it may have gone to the new Space).
var arguments = CommandLine.arguments
var space: String?
if let last = arguments.last, last.hasPrefix("space=") { space = String(last.dropFirst(6)); arguments.removeLast() }
guard arguments.count == 3, let display = CGDirectDisplayID(arguments[1]),
      let screen = NSScreen.screens.first(where: { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) == display })
else { exit(2) }

/// The Space shown on the display, read with the same private SkyLight call the app uses. Nil if it cannot be read.
func currentSpace() -> String? {
    typealias ConnFn = @convention(c) () -> Int32
    typealias CopyFn = @convention(c) (Int32) -> Unmanaged<CFArray>?
    guard let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
          let c = dlsym(h, "SLSMainConnectionID") ?? dlsym(h, "CGSMainConnectionID"),
          let s = dlsym(h, "SLSCopyManagedDisplaySpaces") ?? dlsym(h, "CGSCopyManagedDisplaySpaces"),
          let list = unsafeBitCast(s, to: CopyFn.self)(unsafeBitCast(c, to: ConnFn.self)())?.takeRetainedValue() as? [[String: Any]]
    else { return nil }
    func uuid(_ id: CGDirectDisplayID) -> String? {
        CGDisplayCreateUUIDFromDisplayID(id).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String }
    }
    let mine = uuid(display)
    for d in list {
        var key = d["Display Identifier"] as? String ?? ""
        if key == "Main" { key = uuid(CGMainDisplayID()) ?? key }
        if key == mine { return (d["Current Space"] as? [String: Any])?["uuid"] as? String }
    }
    return nil
}
/// Whether the Space given by the app is still shown. True when there is none or it cannot be read.
func onSpace() -> Bool {
    guard let space, let now = currentSpace() else { return true }
    return now == space
}

let workspace = NSWorkspace.shared
let picture = URL(fileURLWithPath: arguments[2])
let options = workspace.desktopImageOptions(for: screen) ?? [:]
// The user may have picked another picture meanwhile.
guard let current = workspace.desktopImageURL(for: screen),
      current.standardizedFileURL.path == picture.standardizedFileURL.path else { exit(3) }
// Checked last: the user may have switched to another Space meanwhile.
guard onSpace() else { exit(3) }
do { try workspace.setDesktopImageURL(picture, for: screen, options: options) } catch { exit(1) }
exit(onSpace() ? 0 : 4)
