import Foundation

/// Removes processed wallpapers that nothing uses any more. Every option change produces new files (names
/// are hashes of the render settings), so without this the Generated folder only ever grows.
enum Cleanup {
    /// Processed files are named <32 hex digits>.<heic|jpg>; nothing else in the folder is ever removed.
    private static let namePattern = try! NSRegularExpression(pattern: "^[0-9a-f]{32}\\.(heic|jpg)$")

    static func isProcessedFileName(_ name: String) -> Bool {
        namePattern.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) != nil
    }

    /// Deletes processed files in `folder` that are not in `keep` and were not modified within `grace`
    /// seconds (a file rendered moments ago may be about to be set). Returns the names removed and bytes freed.
    static func removeUnused(in folder: URL, keeping keep: Set<String>, grace: TimeInterval) -> (removed: [String], bytes: Int64) {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey]
        guard let items = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys) else { return ([], 0) }
        let cutoff = Date().addingTimeInterval(-grace)
        var removed: [String] = []
        var bytes: Int64 = 0
        for url in items {
            let name = url.lastPathComponent
            guard isProcessedFileName(name), !keep.contains(name),
                  let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true,
                  let modified = values.contentModificationDate, modified < cutoff else { continue }
            do {
                try fm.removeItem(at: url)
                removed.append(name)
                bytes += Int64(values.fileSize ?? 0)
            } catch {
                Log.error("cleanup: cannot remove \(name): \(error)")
            }
        }
        return (removed, bytes)
    }
}
