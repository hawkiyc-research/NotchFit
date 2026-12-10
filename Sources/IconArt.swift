import AppKit

/// The NotchFit glyph: a screen whose top strip is a solid bar, with the picture sitting below it.
/// Drawn in code (not an SF Symbol) so the same artwork can serve as both the menu bar icon and the app icon.
enum IconArt {
    /// Design grid: the glyph is laid out on an 18 x 18 square, y pointing up.
    private static let grid: CGFloat = 18

    /// Draws the glyph filling the square `rect` in a single colour.
    static func drawGlyph(in rect: CGRect, color: NSColor) {
        let k = rect.width / grid
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * k, y: rect.minY + y * k) }
        func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: rect.minX + x * k, y: rect.minY + y * k, width: w * k, height: h * k)
        }

        let stroke: CGFloat = 1.5
        let screen = r(1, 3.25, 16, 11.5)
        let radius = 2.6 * k
        color.setFill()
        color.setStroke()

        NSGraphicsContext.saveGraphicsState()
        let outer = NSBezierPath(roundedRect: screen, xRadius: radius, yRadius: radius)
        outer.addClip()

        // Top bar: the solid strip that hides the notch.
        NSBezierPath(rect: r(1, 11.0, 16, 3.75)).fill()

        // The picture: two peaks resting on the bottom edge, kept clear of the bar.
        let peaks = NSBezierPath()
        peaks.move(to: p(1, 3.25))
        peaks.line(to: p(1, 4.6))
        peaks.line(to: p(6.4, 9.4))
        peaks.line(to: p(9.4, 6.5))
        peaks.line(to: p(11.7, 8.4))
        peaks.line(to: p(17, 4.2))
        peaks.line(to: p(17, 3.25))
        peaks.close()
        peaks.fill()
        NSGraphicsContext.restoreGraphicsState()

        // Screen outline, stroked inside the rounded rectangle.
        let inset = stroke * k / 2
        let border = NSBezierPath(roundedRect: screen.insetBy(dx: inset, dy: inset),
                                  xRadius: radius - inset, yRadius: radius - inset)
        border.lineWidth = stroke * k
        border.stroke()
    }

    /// Template image for the menu bar; macOS tints it for light, dark and highlighted states.
    static func menuBarImage() -> NSImage {
        let image = NSImage(size: NSSize(width: grid, height: grid), flipped: false) { bounds in
            drawGlyph(in: bounds, color: .black)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "NotchFit"
        return image
    }

    /// App icon artwork on a 1024 x 1024 canvas, following the macOS icon grid (824 pt body, 100 pt margin).
    static func drawAppIcon(in canvas: CGRect) {
        let s = canvas.width / 1024
        let body = CGRect(x: canvas.minX + 100 * s, y: canvas.minY + 100 * s, width: 824 * s, height: 824 * s)
        let shape = NSBezierPath(roundedRect: body, xRadius: 185.4 * s, yRadius: 185.4 * s)

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
        shadow.shadowBlurRadius = 20 * s
        shadow.shadowOffset = NSSize(width: 0, height: -10 * s)
        shadow.set()
        NSColor(srgbRed: 0.09, green: 0.12, blue: 0.19, alpha: 1).setFill()
        shape.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        let gradient = NSGradient(starting: NSColor(srgbRed: 0.20, green: 0.27, blue: 0.40, alpha: 1),
                                  ending: NSColor(srgbRed: 0.05, green: 0.07, blue: 0.13, alpha: 1))
        gradient?.draw(in: body, angle: -90)
        let side = 640 * s
        drawGlyph(in: CGRect(x: canvas.midX - side / 2, y: canvas.midY - side / 2, width: side, height: side),
                  color: .white)
        NSGraphicsContext.restoreGraphicsState()
    }
}
