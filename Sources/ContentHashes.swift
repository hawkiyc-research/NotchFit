import CryptoKit
import Foundation

/// SHA-256 of picture files. Pictures are recognised by content, wherever they lie and whatever they are called:
/// macOS copies wallpapers into its own folders under other names, and people move and rename their photos.
/// A result stays valid until the file's size or modification date changes.
/// Main-thread only; hashing runs on a bounded queue and completions are delivered on the main thread.
final class ContentHashes {
    enum Lookup: Equatable { case known(String), unreadable, unknown }

    private struct Stamp: Equatable { let size: Int64, modified: Date }
    private var cache: [String: (stamp: Stamp, digest: String?)] = [:]
    private var waiting: [String: [() -> Void]] = [:]
    private let maxEntries = 1000
    private let queue = OperationQueue()

    init(workers: Int) {
        queue.maxConcurrentOperationCount = max(1, workers)
        queue.qualityOfService = .userInitiated
        queue.name = "notchfit.hash"
    }

    func lookup(_ url: URL) -> Lookup {
        guard let stamp = Self.stamp(url) else { return .unreadable }
        guard let entry = cache[url.path], entry.stamp == stamp else { return .unknown }
        return entry.digest.map { .known($0) } ?? .unreadable
    }

    /// Hashes the files and calls `completion` once all of them can be looked up.
    func compute(_ urls: [URL], completion: @escaping () -> Void) {
        var left = 0
        let done = { left -= 1; if left == 0 { completion() } }
        for url in Set(urls) where lookup(url) == .unknown {
            left += 1
            if waiting[url.path] != nil { waiting[url.path]?.append(done); continue }   // already being read
            waiting[url.path] = [done]
            queue.addOperation {
                let stamp = Self.stamp(url), digest = try? Self.sha256(url)
                DispatchQueue.main.async {
                    if self.cache.count >= self.maxEntries { self.cache.removeAll() }
                    if let stamp { self.cache[url.path] = (stamp, digest) }
                    self.waiting.removeValue(forKey: url.path)?.forEach { $0() }
                }
            }
        }
        if left == 0 { DispatchQueue.main.async(execute: completion) }
    }

    /// Reads in blocks, so a large photo never has to fit in memory. Safe to call from any thread.
    static func sha256(_ url: URL) throws -> String {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var hash = SHA256()
        while try autoreleasepool(invoking: {
            guard let block = try file.read(upToCount: 4 << 20), !block.isEmpty else { return false }
            hash.update(data: block)
            return true
        }) {}
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func stamp(_ url: URL) -> Stamp? {
        guard let a = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = a[.size] as? NSNumber, let modified = a[.modificationDate] as? Date else { return nil }
        return Stamp(size: size.int64Value, modified: modified)
    }
}
