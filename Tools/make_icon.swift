import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Writes the app icon (.icns) from the artwork in Sources/IconArt.swift.
///   make_icon <AppIcon.icns> [--menubar <preview.png>] [--preview <icon.png>]
@main
struct MakeIcon {
    static func main() {
        let args = CommandLine.arguments
        guard args.count >= 2 else {
            print("usage: make_icon <AppIcon.icns> [--menubar <preview.png>] [--preview <icon.png>]")
            exit(2)
        }
        func value(_ flag: String) -> String? { args.firstIndex(of: flag).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }

        // icns slots holding PNG data (point size, scale): written directly because ImageIO's icns writer
        // drops some sizes and iconutil does not run in every build environment.
        let slots: [(type: String, px: Int)] = [
            ("icp4", 16), ("ic11", 32), ("icp5", 32), ("ic12", 64), ("ic07", 128), ("ic13", 256),
            ("ic08", 256), ("ic14", 512), ("ic09", 512), ("ic10", 1024),
        ]
        var body = Data()
        var cache: [Int: Data] = [:]
        for slot in slots {
            if cache[slot.px] == nil {
                guard let image = render(px: slot.px, draw: { IconArt.drawAppIcon(in: $0) }),
                      let png = pngData(image) else { print("render failed: \(slot.px)"); exit(1) }
                cache[slot.px] = png
            }
            let png = cache[slot.px]!
            body.append(Data(slot.type.utf8))
            body.append(bigEndian(UInt32(8 + png.count)))
            body.append(png)
        }
        var file = Data("icns".utf8)
        file.append(bigEndian(UInt32(8 + body.count)))
        file.append(body)
        let out = URL(fileURLWithPath: args[1])
        do { try file.write(to: out) } catch { print("cannot write \(out.path): \(error)"); exit(1) }

        // Optional previews for checking the artwork by eye.
        if let path = value("--preview"), let image = render(px: 512, draw: { IconArt.drawAppIcon(in: $0) }) {
            savePNG(image, to: URL(fileURLWithPath: path))
        }
        if let path = value("--menubar"), let image = render(px: 72, draw: { rect in
            NSColor.white.setFill()
            rect.fill()
            IconArt.drawGlyph(in: rect, color: .black)
        }) {
            savePNG(image, to: URL(fileURLWithPath: path))
        }
    }

    /// Renders `draw` into a square sRGB bitmap of `px` pixels.
    static func render(px: Int, draw: (CGRect) -> Void) -> CGImage? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        ctx.imageInterpolation = .high
        draw(CGRect(x: 0, y: 0, width: px, height: px))
        ctx.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        return rep.cgImage
    }

    static func pngData(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }

    static func savePNG(_ image: CGImage, to url: URL) {
        try? pngData(image)?.write(to: url)
    }

    static func bigEndian(_ v: UInt32) -> Data {
        withUnsafeBytes(of: v.bigEndian) { Data($0) }
    }
}
