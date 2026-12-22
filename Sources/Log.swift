import Foundation
import os

/// Small logger: unified logging plus a plain text file (~/Library/Logs/NotchFit.log) that is easy to read.
enum Log {
    private static let logger = Logger(subsystem: "io.github.hawkiyc.NotchFit", category: "app")
    private static let queue = DispatchQueue(label: "notchfit.log")
    private static let maxBytes: UInt64 = 2 << 20
    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()

    static func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
        write("INFO", message)
    }

    static func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
        write("ERROR", message)
    }

    /// For `--batch`: lines go to standard output instead of the file.
    static var toStandardOutput = false

    private static func write(_ level: String, _ message: String) {
        let line = "\(stamp.string(from: Date())) [\(level)] \(message)\n"
        if toStandardOutput { queue.async { print(line, terminator: "") }; return }
        queue.async {
            let url = AppPaths.logFile
            let fm = FileManager.default
            // Keep one previous file when the log grows past the limit.
            if let size = (try? fm.attributesOfItem(atPath: url.path))?[.size] as? UInt64, size > maxBytes {
                let old = url.appendingPathExtension("old")
                try? fm.removeItem(at: old)
                try? fm.moveItem(at: url, to: old)
            }
            if !fm.fileExists(atPath: url.path) { fm.createFile(atPath: url.path, contents: nil) }
            guard let h = try? FileHandle(forWritingTo: url) else { return }
            defer { try? h.close() }
            _ = try? h.seekToEnd()
            try? h.write(contentsOf: Data(line.utf8))
        }
    }
}
