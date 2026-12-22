import AppKit
import CryptoKit
import ImageIO
import UniformTypeIdentifiers

/// Everything that determines one processed wallpaper file. Equal jobs produce the same file name, so a
/// combination that was rendered before is reused instead of creating a new file (the system wallpaper
/// agent keeps a cache entry for every distinct file it has ever shown).
struct RenderJob: Hashable {
    let original: String
    let originalDigest: String   // SHA-256 of the original: a moved or renamed photo is still the same photo
    let placement: Placement
    let fill: RGBA
    let barColor: RGBA
    let fitBelowBar: Bool
    let cornerRadiusPx: Int
    let width: Int
    let height: Int
    let barHeightPx: Int
    let scale: CGFloat

    static func make(_ intent: Intent, originalDigest: String, _ geo: ScreenGeometry, _ settings: Settings) -> RenderJob {
        RenderJob(
            original: intent.original,
            originalDigest: originalDigest,
            placement: intent.placement,
            fill: intent.fill,
            barColor: settings.barColorMode == .black ? .black : intent.fill,
            fitBelowBar: settings.fitBelowMenuBar,
            cornerRadiusPx: settings.roundCorners ? Int((settings.cornerRadiusPt * Double(geo.scale)).rounded()) : 0,
            width: geo.pixelWidth,
            height: geo.pixelHeight,
            barHeightPx: geo.barHeightPx,
            scale: geo.scale)
    }

    /// The version changes whenever the content of processed files does; v2 added `ProcessedMark`.
    var key: String {
        let s = ["v2", originalDigest, placement.rawValue,
                 fill.description, barColor.description, fitBelowBar ? "below" : "over", "\(cornerRadiusPx)",
                 "\(width)x\(height)", "\(barHeightPx)"].joined(separator: "|")
        return SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    var fileName: String { String(key.prefix(32)) + "." + OutputFormat.current.fileExtension }
}

/// HEIC when the encoder works on this Mac (smaller files at the same quality), otherwise JPEG.
enum OutputFormat {
    case heic, jpeg

    static let current: OutputFormat = {
        let data = NSMutableData()
        guard let d = CGImageDestinationCreateWithData(data, UTType.heic.identifier as CFString, 1, nil),
              let ctx = CGContext(data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let img = ctx.makeImage() else { return .jpeg }
        CGImageDestinationAddImage(d, img, nil)
        return CGImageDestinationFinalize(d) ? .heic : .jpeg
    }()

    var fileExtension: String { self == .heic ? "heic" : "jpg" }
    var typeIdentifier: String { self == .heic ? UTType.heic.identifier : UTType.jpeg.identifier }
}

/// Names a processed file inside its own metadata, as a second way to recognise it besides its content hash
/// (which changes when another program saves the picture again). Holds only the file name (a hash), never where
/// the original is.
enum ProcessedMark {
    private static let prefix = "NotchFit "

    static func properties(for name: String) -> CFDictionary {
        [kCGImagePropertyTIFFSoftware: prefix + name] as CFDictionary
    }

    /// The processed file's name if the picture at `url` carries the mark.
    static func name(in url: URL) -> String? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any],
              let software = tiff[kCGImagePropertyTIFFSoftware] as? String, software.hasPrefix(prefix) else { return nil }
        let name = String(software.dropFirst(prefix.count))
        return Cleanup.isProcessedFileName(name) ? name : nil
    }
}

/// Where a processed file came from, kept with the file as an extended attribute, so that NotchFit can trace it back
/// to its photo even if registry.json is lost. It is file system metadata on this Mac, not part of the picture.
enum SourceTag {
    static let attribute = "io.github.hawkiyc.NotchFit.source"

    struct Info: Codable, Equatable {
        var intent: Intent
        var originalDigest: String
    }

    static func write(_ info: Info, to url: URL) {
        guard let data = try? JSONEncoder().encode(info) else { return }
        let result = data.withUnsafeBytes { setxattr(url.path, attribute, $0.baseAddress, data.count, 0, 0) }
        if result != 0 { Log.error("cannot record the source of \(url.lastPathComponent): errno \(errno)") }
    }

    static func read(_ url: URL) -> Info? {
        let size = getxattr(url.path, attribute, nil, 0, 0, 0)
        guard size > 0, size < 65_536 else { return nil }
        var data = Data(count: size)
        let read = data.withUnsafeMutableBytes { getxattr(url.path, attribute, $0.baseAddress, size, 0, 0) }
        guard read == size else { return nil }
        return try? JSONDecoder().decode(Info.self, from: data)
    }
}

enum RenderError: Error, CustomStringConvertible {
    case unreadable(String)
    case decodeFailed(String)
    case encodeFailed(String)

    var description: String {
        switch self {
        case .unreadable(let p): return "cannot read \(p)"
        case .decodeFailed(let p): return "cannot decode \(p)"
        case .encodeFailed(let p): return "cannot write \(p)"
        }
    }
}

enum Renderer {
    /// Renders the job into `dir` (atomically) and returns the file URL. Safe to call from any thread.
    static func render(_ job: RenderJob, into dir: URL) throws -> URL {
        let dest = dir.appendingPathComponent(job.fileName)
        if FileManager.default.fileExists(atPath: dest.path) { return dest }

        let srcURL = URL(fileURLWithPath: job.original)
        guard let src = CGImageSourceCreateWithURL(srcURL as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let pw = props[kCGImagePropertyPixelWidth] as? Int, let ph = props[kCGImagePropertyPixelHeight] as? Int
        else { throw RenderError.unreadable(job.original) }

        let orientation = (props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let (iw, ih) = orientation >= 5 ? (CGFloat(ph), CGFloat(pw)) : (CGFloat(pw), CGFloat(ph))
        let W = CGFloat(job.width), H = CGFloat(job.height), bar = CGFloat(job.barHeightPx)

        // Layout in top-left pixel coordinates. The content area is below the bar when fitting below the
        // menu bar, otherwise the whole screen (the bar is then painted over the picture).
        let area = job.fitBelowBar ? CGRect(x: 0, y: bar, width: W, height: H - bar) : CGRect(x: 0, y: 0, width: W, height: H)
        let drawSize: CGSize
        switch job.placement {
        case .fill:
            let s = max(area.width / iw, area.height / ih); drawSize = CGSize(width: iw * s, height: ih * s)
        case .fit:
            let s = min(area.width / iw, area.height / ih); drawSize = CGSize(width: iw * s, height: ih * s)
        case .stretch:
            drawSize = area.size
        case .center, .tile:
            // Measured on macOS 27: Center shows 1 image pixel per screen pixel, ignoring the file's DPI.
            drawSize = CGSize(width: iw, height: ih)
        }

        // Decode no larger than needed (never upscale while decoding; Core Graphics scales when drawing).
        let needScale = max(drawSize.width / iw, drawSize.height / ih)
        let maxPixel = max(1, Int((max(iw, ih) * min(needScale, 1)).rounded(.up)))
        let thumbOpts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(src, 0, thumbOpts as CFDictionary)
        else { throw RenderError.decodeFailed(job.original) }

        guard let space = CGColorSpace(name: CGColorSpace.displayP3),
              let ctx = CGContext(data: nil, width: job.width, height: job.height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw RenderError.encodeFailed("context") }
        ctx.interpolationQuality = .high
        // Convert a top-left rect to Core Graphics' bottom-left coordinates.
        func cg(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: H - r.maxY, width: r.width, height: r.height) }

        // 1. Background in the user's fill colour (visible around Fit / Center / Tile pictures).
        ctx.setFillColor(job.fill.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))

        // 2. The picture, clipped to the content area.
        ctx.saveGState()
        ctx.clip(to: cg(area))
        switch job.placement {
        case .tile:
            ctx.draw(image, in: cg(CGRect(x: area.minX, y: area.minY, width: iw, height: ih)), byTiling: true)
        case .center:
            // Whole-pixel origin keeps a 1:1 picture sharp.
            let r = CGRect(x: (area.midX - iw / 2).rounded(), y: (area.midY - ih / 2).rounded(), width: iw, height: ih)
            ctx.draw(image, in: cg(r))
        default:
            let r = CGRect(x: area.midX - drawSize.width / 2, y: area.midY - drawSize.height / 2,
                           width: drawSize.width, height: drawSize.height)
            ctx.draw(image, in: cg(r))
        }
        ctx.restoreGState()

        // 3. The bar behind the menu bar.
        if bar > 0 {
            ctx.setFillColor(job.barColor.cgColor)
            ctx.fill(cg(CGRect(x: 0, y: 0, width: W, height: bar)))
        }

        // 4. Rounded top corners of the desktop area just below the bar, filled with the bar colour.
        let r = CGFloat(job.cornerRadiusPx)
        if r > 0 {
            ctx.setFillColor(job.barColor.cgColor)
            for corner in [CGRect(x: 0, y: bar, width: r, height: r), CGRect(x: W - r, y: bar, width: r, height: r)] {
                let circle = CGRect(x: corner.minX == 0 ? 0 : W - 2 * r, y: bar, width: 2 * r, height: 2 * r)
                ctx.saveGState()
                ctx.clip(to: cg(corner))
                ctx.addRect(cg(corner))
                ctx.addEllipse(in: cg(circle))
                ctx.fillPath(using: .evenOdd)   // square minus the quarter circle
                ctx.restoreGState()
            }
        }

        guard let out = ctx.makeImage() else { throw RenderError.encodeFailed("image") }
        try write(out, to: dest, dpi: 72 * job.scale)
        SourceTag.write(SourceTag.Info(intent: Intent(original: job.original, placement: job.placement, fill: job.fill),
                                       originalDigest: job.originalDigest), to: dest)
        return dest
    }

    /// Writes to a hidden temporary file first, then moves it into place so the wallpaper agent never
    /// sees a half-written file.
    static func write(_ image: CGImage, to dest: URL, dpi: CGFloat) throws {
        let tmp = dest.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).tmp")
        guard let d = CGImageDestinationCreateWithURL(tmp as CFURL, OutputFormat.current.typeIdentifier as CFString, 1, nil)
        else { throw RenderError.encodeFailed(dest.path) }
        let props: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.95,
            kCGImagePropertyDPIWidth: dpi,
            kCGImagePropertyDPIHeight: dpi,
            kCGImagePropertyTIFFDictionary: ProcessedMark.properties(for: dest.lastPathComponent),
        ]
        CGImageDestinationAddImage(d, image, props as CFDictionary)
        guard CGImageDestinationFinalize(d) else {
            try? FileManager.default.removeItem(at: tmp)
            throw RenderError.encodeFailed(dest.path)
        }
        do {
            try FileManager.default.moveItem(at: tmp, to: dest)
        } catch {
            // Another worker produced the same file first; keep theirs.
            try? FileManager.default.removeItem(at: tmp)
            if !FileManager.default.fileExists(atPath: dest.path) { throw error }
        }
    }
}
