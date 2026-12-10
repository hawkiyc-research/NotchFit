import AppKit

/// App icon artwork, drawn in code so the build needs no image files: the icon itself is the screen, with a
/// black menu bar across the top and a sunset-coloured picture below it.
enum IconArt {
    /// Draws the icon on a square canvas, following the macOS icon grid (824 pt body, 100 pt margin at 1024).
    static func drawAppIcon(in canvas: CGRect) {
        let s = canvas.width / 1024
        let body = CGRect(x: canvas.minX + 100 * s, y: canvas.minY + 100 * s, width: 824 * s, height: 824 * s)
        let shape = NSBezierPath(roundedRect: body, xRadius: 185.4 * s, yRadius: 185.4 * s)

        // Drop shadow under the body, as on other macOS app icons.
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
        shadow.shadowBlurRadius = 20 * s
        shadow.shadowOffset = NSSize(width: 0, height: -10 * s)
        shadow.set()
        NSColor.black.setFill()
        shape.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        let picture = NSGradient(colors: [
            NSColor(srgbRed: 0.98, green: 0.72, blue: 0.45, alpha: 1),
            NSColor(srgbRed: 0.85, green: 0.42, blue: 0.52, alpha: 1),
            NSColor(srgbRed: 0.24, green: 0.30, blue: 0.62, alpha: 1),
        ])
        picture?.draw(in: body, angle: -90)
        let barHeight = 170 * s
        NSColor.black.setFill()
        NSBezierPath(rect: CGRect(x: body.minX, y: body.maxY - barHeight, width: body.width, height: barHeight)).fill()
        NSGraphicsContext.restoreGraphicsState()
    }
}
