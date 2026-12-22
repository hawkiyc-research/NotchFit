import AppKit

/// Keeps processed pictures in "Your Photos" (System Settings > Wallpaper).
///
/// macOS adds every wallpaper set by an app to that list, under the app's name, with these rules (macOS 27.3):
/// setting a picture again replaces its entry; an app keeps only its latest entry, older ones are deleted; entries
/// from System Settings, or from a program that is not an app, stay.
/// So NotchFit removes an entry by setting its picture again and then setting another one, and keeps an entry by
/// letting the helper, a plain program, set the picture on screen once more.
enum PhotoList {
    /// Runs the helper for the picture at `url`, only while `space` is shown; reports on the main thread whether
    /// the entry was kept.
    typealias Keeper = (_ display: CGDirectDisplayID, _ url: URL, _ space: String?, _ completion: @escaping (Bool) -> Void) -> Void

    private static let timeout: TimeInterval = 5

    static func keep(_ display: CGDirectDisplayID, _ url: URL, _ space: String?, _ completion: @escaping (Bool) -> Void) {
        run([String(display), url.path], space, completion)
    }

    private static func run(_ arguments: [String], _ space: String?, _ completion: @escaping (Bool) -> Void) {
        let helper = Process()
        helper.executableURL = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/NotchFitKeep")
        helper.arguments = arguments + (space.map { ["space=" + $0] } ?? [])
        helper.standardOutput = FileHandle.nullDevice
        helper.standardError = FileHandle.nullDevice
        helper.terminationHandler = { p in
            let ok = p.terminationReason == .exit && p.terminationStatus == 0
            if p.terminationReason == .exit && p.terminationStatus == 4 {
                Log.error("the Space changed while the helper set \(URL(fileURLWithPath: arguments[1]).lastPathComponent); it may be on another Space")
            }
            DispatchQueue.main.async { completion(ok) }
        }
        do { try helper.run() } catch {
            Log.error("cannot run the photo list helper: \(error)")
            DispatchQueue.main.async { completion(false) }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { if helper.isRunning { helper.terminate() } }
    }
}
