// Draws the iPhone app icon from the brand's Flag F mark (an SVG of whole cells, assets/brand/mark.svg):
// the 1024 point icon in its three appearances, the mark's cells kept on whole pixels.
// Run from the repository's root: swift ios/icon.swift [mark.svg]
import AppKit

let src = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "assets/brand/mark.svg"
guard let svg = try? String(contentsOfFile: src, encoding: .utf8) else { fatalError("cannot read \(src)") }
let re = try! NSRegularExpression(pattern: #"<rect x="(\d+)" y="(\d+)" width="(\d+)" height="(\d+)""#)
let rects = re.matches(in: svg, range: NSRange(svg.startIndex..., in: svg)).map { m in (1...4).map { Int(svg[Range(m.range(at: $0), in: svg)!])! } }
let unit = 30 // the mark's cell in its SVG
let cols = rects.map { ($0[0] + $0[2]) / unit }.max()!, rows = rects.map { ($0[1] + $0[3]) / unit }.max()!
let side = 1024, cell = 36
let ox = (side - cols * cell) / 2, oy = (side - rows * cell) / 2

func icon(_ name: String, plate: CGColor?, ink: CGColor) {
    // The plain icon is opaque with no alpha channel at all, as App Store Connect requires.
    let info = plate == nil ? CGImageAlphaInfo.premultipliedLast.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
    let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)!
    if let plate { ctx.setFillColor(plate); ctx.fill(CGRect(x: 0, y: 0, width: side, height: side)) }
    ctx.setFillColor(ink)
    for r in rects {
        let x = ox + r[0] / unit * cell, y = oy + r[1] / unit * cell
        ctx.fill(CGRect(x: x, y: side - y - r[3] / unit * cell, width: r[2] / unit * cell, height: r[3] / unit * cell))
    }
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "ios/App/Assets.xcassets/AppIcon.appiconset/\(name).png"))
}

func rgb(_ v: Int) -> CGColor { CGColor(srgbRed: CGFloat(v >> 16 & 0xff) / 255, green: CGFloat(v >> 8 & 0xff) / 255, blue: CGFloat(v & 0xff) / 255, alpha: 1) }
// The Mac's icon: the light mark on the dark plate (kit/theme.blood's fg on body).
icon("icon", plate: rgb(0x191919), ink: rgb(0xededed))
// Dark: the mark alone, iOS lays its own dark ground under it.
icon("icon-dark", plate: nil, ink: rgb(0xededed))
// Tinted: a grey mark iOS tints.
icon("icon-tinted", plate: nil, ink: rgb(0xffffff))
print("icon: \(cols) by \(rows) cells of \(cell) px")
