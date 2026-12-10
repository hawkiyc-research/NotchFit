// scanline: print colour runs along one row and one column of a screenshot.
// usage: scanline <image> <row y> <column x>
// Colours are classified coarsely so calibration borders (red/green/blue/magenta), grid lines
// (white/yellow), the grey test fill and black background show up as runs with pixel extents.
import AppKit
import ImageIO

func classify(_ r: Int, _ g: Int, _ b: Int) -> String {
    if r < 25 && g < 25 && b < 40 { return "black" }
    if r > 200 && g < 80 && b < 80 { return "RED" }
    if g > 200 && r < 120 && b < 120 { return "GREEN" }
    if b > 200 && r < 80 && g < 80 { return "BLUE" }
    if r > 200 && b > 200 && g < 80 { return "MAGENTA" }
    if r > 200 && g > 200 && b < 100 { return "yellow" }
    if r > 220 && g > 220 && b > 220 { return "white" }
    if abs(r - g) < 15 && abs(g - b) < 15 && r > 60 && r < 140 { return "grey" }
    return "other"
}

let a = CommandLine.arguments
guard a.count == 4, let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil),
      let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { print("usage: scanline <img> <y> <x>"); exit(1) }
let w = img.width, h = img.height
let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
let p = ctx.data!.bindMemory(to: UInt8.self, capacity: w * h * 4)
// Bitmap rows are stored top-down in memory for this context.
func px(_ x: Int, _ y: Int) -> String {
    let i = (y * w + x) * 4
    return classify(Int(p[i]), Int(p[i + 1]), Int(p[i + 2]))
}
func runs(_ n: Int, _ f: (Int) -> String) -> String {
    var out: [String] = []; var start = 0; var cur = f(0)
    for i in 1...n {
        let c = i < n ? f(i) : "END"
        if c != cur { out.append("\(cur)[\(start)-\(i - 1)]"); start = i; cur = c }
    }
    return out.joined(separator: " ")
}
let y = Int(a[2])!, x = Int(a[3])!
print("size \(w)x\(h)")
print("row y=\(y): " + runs(w) { px($0, y) })
print("col x=\(x): " + runs(h) { px(x, $0) })
