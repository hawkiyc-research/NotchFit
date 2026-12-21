import AppKit

/// Sets the wallpaper that is already on screen once more, so that macOS keeps it in "Your Photos".
/// macOS deletes an app's older entries but not those of a plain program, which is why this is a separate
/// executable. See Sources/PhotoList.swift.
///   NotchFitKeep <display ID> <picture>
/// Exit codes: 0 done, 1 macOS refused, 2 wrong arguments, 3 another picture is on screen (nothing is changed).
let arguments = CommandLine.arguments
guard arguments.count == 3, let display = CGDirectDisplayID(arguments[1]),
      let screen = NSScreen.screens.first(where: { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) == display })
else { exit(2) }

let workspace = NSWorkspace.shared
let options = workspace.desktopImageOptions(for: screen) ?? [:]
// Checked last: the user may have switched to another Space or picked another picture meanwhile.
guard let current = workspace.desktopImageURL(for: screen),
      current.standardizedFileURL.path == URL(fileURLWithPath: arguments[2]).standardizedFileURL.path else { exit(3) }
do { try workspace.setDesktopImageURL(current, for: screen, options: options) } catch { exit(1) }
