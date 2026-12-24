import SwiftUI
import FinalKit

// Final's drawing primitives (pixel.blood over lib/dither.blood), ported once: one grid of
// whole-point cells, notched corners, dithered fades, shadows, fields and gauges, and marks drawn
// from small bitmaps. Every surface takes the style from these, never from a hand-drawn rect.

/// One cell of the grid: 1pt (three device pixels on an iPhone). Decorative fields use 2pt.
let CELL: CGFloat = 1
let FIELD: CGFloat = 2
let SHADOW_H: CGFloat = 6

/// Ordered dithering on a 4 by 4 Bayer tile: 17 levels.
enum Dither {
    static let bayer = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

    static func steps(_ level: Double) -> Int {
        guard level > 0 else { return 0 }
        return level >= 1 ? 16 : Int(level * 16 + 0.5)
    }

    static func on(_ level: Double, _ x: Int, _ y: Int) -> Bool { bayer[(y & 3) * 4 + (x & 3)] < steps(level) }

    /// The cells on in `rect` (a grid of `cell` points from the canvas's origin), each row at the
    /// level `level(row, col)` gives it: one path to fill.
    static func path(_ rect: CGRect, cell: CGFloat, level: (Int, Int) -> Double) -> Path {
        var p = Path()
        let x0 = Int((rect.minX / cell).rounded()), y0 = Int((rect.minY / cell).rounded())
        let cols = Int((rect.width / cell).rounded()), rows = Int((rect.height / cell).rounded())
        guard cols > 0, rows > 0 else { return p }
        for r in 0..<rows {
            var start = -1
            for c in 0...cols {
                let lit = c < cols && on(level(r, c), x0 + c, y0 + r)
                if lit && start < 0 { start = c }
                if !lit && start >= 0 {
                    p.addRect(CGRect(x: CGFloat(x0 + start) * cell, y: CGFloat(y0 + r) * cell, width: CGFloat(c - start) * cell, height: cell))
                    start = -1
                }
            }
        }
        return p
    }
}

/// A box filled with the pattern at `level` in `ink`.
struct DitherBox: View {
    var level: Double
    var ink: Color
    var cell: CGFloat = CELL
    var body: some View {
        Canvas { ctx, size in ctx.fill(Dither.path(CGRect(origin: .zero, size: size), cell: cell) { _, _ in level }, with: .color(ink)) }
            .accessibilityHidden(true)
    }
}

/// A box whose level runs from `top` at its first row to `bottom` at its last: a scroll edge's
/// fade, a shadow's falloff.
struct DitherRamp: View {
    var top: Double
    var bottom: Double
    var ink: Color
    var cell: CGFloat = FIELD
    var body: some View {
        Canvas { ctx, size in
            let rows = max(1, Int((size.height / cell).rounded()))
            ctx.fill(Dither.path(CGRect(origin: .zero, size: size), cell: cell) { r, _ in rows <= 1 ? top : top + (bottom - top) * (Double(r) + 0.5) / Double(rows) }, with: .color(ink))
        }
        .accessibilityHidden(true)
    }
}

/// The hard pixel shadow under what floats: three rows of field cells from a checkerboard to a
/// sparse dot, inset a notch at each end.
struct DitherShadow: View {
    var body: some View {
        DitherRamp(top: 0.5, bottom: 0.125, ink: Ink.shadow)
            .padding(.horizontal, 2)
            .frame(height: SHADOW_H)
    }
}

/// A dithered rule thinning out to its end, in four steps: a section label's.
struct DitherRule: View {
    var body: some View {
        Canvas { ctx, size in
            let cols = Int(size.width / FIELD)
            ctx.fill(Dither.path(CGRect(x: 0, y: 0, width: size.width, height: FIELD), cell: FIELD) { _, c in 0.5 - 0.5 * Double(c * 4 / max(cols, 1)) / 4 }, with: .color(Ink.grain))
        }
        .frame(height: FIELD)
        .accessibilityHidden(true)
    }
}

/// Chrome's corners: two cells and one knocked out of each, so the box steps in. Insettable, so
/// a one-cell border sits inside it.
struct Notched: InsettableShape {
    var inset: CGFloat = 0
    var step: CGFloat = CELL

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        let s = step
        let (x0, y0, x1, y1) = (r.minX, r.minY, r.maxX, r.maxY)
        var p = Path()
        p.addLines([
            CGPoint(x: x0 + 2 * s, y: y0), CGPoint(x: x1 - 2 * s, y: y0), CGPoint(x: x1 - 2 * s, y: y0 + s), CGPoint(x: x1 - s, y: y0 + s),
            CGPoint(x: x1 - s, y: y0 + 2 * s), CGPoint(x: x1, y: y0 + 2 * s), CGPoint(x: x1, y: y1 - 2 * s), CGPoint(x: x1 - s, y: y1 - 2 * s),
            CGPoint(x: x1 - s, y: y1 - s), CGPoint(x: x1 - 2 * s, y: y1 - s), CGPoint(x: x1 - 2 * s, y: y1), CGPoint(x: x0 + 2 * s, y: y1),
            CGPoint(x: x0 + 2 * s, y: y1 - s), CGPoint(x: x0 + s, y: y1 - s), CGPoint(x: x0 + s, y: y1 - 2 * s), CGPoint(x: x0, y: y1 - 2 * s),
            CGPoint(x: x0, y: y0 + 2 * s), CGPoint(x: x0 + s, y: y0 + 2 * s), CGPoint(x: x0 + s, y: y0 + s), CGPoint(x: x0 + 2 * s, y: y0 + s),
        ])
        p.closeSubpath()
        return p
    }

    func inset(by amount: CGFloat) -> Notched { Notched(inset: inset + amount, step: step) }
}

/// The picked row's fill: the `grain` checkerboard, notched.
struct Picked: View {
    var body: some View { DitherBox(level: 0.5, ink: Ink.grain).clipShape(Notched()) }
}

/// Final's own marks (pixel.blood), 1 cell = 1 point at scale 1.
enum Glyph {

    /// The bitmap for an SF Symbol's name the app draws itself, or nil where the symbol stays.
    static func of(_ symbol: String) -> String? {
        switch symbol {
        case "chevron.right": right
        case "chevron.left": left
        case "chevron.down": open
        case "chevron.up": close
        case "chevron.up.chevron.down": updown
        case "checkmark": check
        case "xmark": x
        case "arrow.up": up
        case "arrow.down": down
        case "stop.fill": stop
        case "plus": plus
        case "mic": mic
        case "asterisk": claude
        case "curlybraces": codex
        case "atom": antigravity
        case "bolt": grok
        default: nil
        }
    }

    static func size(_ bits: String) -> (Int, Int) {
        let rows = bits.split(separator: "|")
        return (rows.map(\.count).max() ?? 0, rows.count)
    }

    static func lit(_ bits: String, _ x: Int, _ y: Int) -> Bool {
        let rows = bits.split(separator: "|")
        guard y >= 0, y < rows.count else { return false }
        let row = Array(rows[y])
        return x >= 0 && x < row.count && row[x] == "#"
    }
}

/// A mark by its SF Symbol's name: Final's bitmap of it where it has one, else the symbol. At
/// `level` under 1 its cells are dithered (a disabled mark). `scale` points a cell.
struct Mark: View {
    var symbol: String
    var ink: Color = Ink.muted
    var scale: CGFloat = 1
    var level: Double = 1
    var side: CGFloat? = nil

    var body: some View {
        if let bits = Glyph.of(symbol) {
            let (c, r) = Glyph.size(bits)
            Canvas { ctx, size in
                let ox = ((size.width - CGFloat(c) * scale) / 2).rounded(.down), oy = ((size.height - CGFloat(r) * scale) / 2).rounded(.down)
                var p = Path()
                for y in 0..<r { for x in 0..<c where Glyph.lit(bits, x, y) && Dither.on(level, x, y) { p.addRect(CGRect(x: ox + CGFloat(x) * scale, y: oy + CGFloat(y) * scale, width: scale, height: scale)) } }
                ctx.fill(p, with: .color(ink))
            }
            .frame(width: side ?? CGFloat(c) * scale, height: side ?? CGFloat(r) * scale)
            .accessibilityHidden(true)
        } else {
            Image(systemName: symbol).font(.system(size: 13 * scale, weight: .medium)).foregroundStyle(ink)
                .frame(width: side, height: side)
                .accessibilityHidden(true)
        }
    }
}

/// One mark becoming another the pixel way: at `p` each cell shows `to`'s where the dither at
/// `p` is on and `from`'s where it is off, both centered in a box `side` cells square.
struct Morph: View {
    var from: String
    var to: String
    var p: Double
    var ink: Color
    var scale: CGFloat = 2
    var side: Int = 8

    var body: some View {
        Canvas { ctx, _ in
            let (fc, fr) = Glyph.size(from), (tc, tr) = Glyph.size(to)
            let fx = (side - fc) / 2, fy = (side - fr) / 2, tx = (side - tc) / 2, ty = (side - tr) / 2
            var path = Path()
            for y in 0..<side {
                for x in 0..<side {
                    let lit = Dither.on(p, x, y) ? Glyph.lit(to, x - tx, y - ty) : Glyph.lit(from, x - fx, y - fy)
                    if lit { path.addRect(CGRect(x: CGFloat(x) * scale, y: CGFloat(y) * scale, width: scale, height: scale)) }
                }
            }
            ctx.fill(path, with: .color(ink))
        }
        .frame(width: CGFloat(side) * scale, height: CGFloat(side) * scale)
        .accessibilityHidden(true)
    }
}

/// The working mark: a ring of eight dots, its head stepping one dot every 100 ms with a dithered
/// tail; with Reduce Motion the ring stands at half.
struct Spinner: View {
    var dot: CGFloat = 3
    var ink: Color = Ink.working
    @Environment(\.accessibilityReduceMotion) private var still

    private static let xs = [0, 1, 2, 2, 2, 1, 0, 0], ys = [0, 0, 0, 1, 2, 2, 2, 1]

    var body: some View {
        let side = dot * 3 + CELL * 2
        TimelineView(.periodic(from: .now, by: 0.1)) { t in
            let head = still ? 0 : Int(t.date.timeIntervalSinceReferenceDate * 10) % 8
            Canvas { ctx, _ in
                for k in 0..<8 {
                    let behind = (head + 8 - k) % 8
                    let level = still ? 0.5 : behind < 4 ? 1 - Double(behind) * 0.25 : 0
                    guard level > 0 else { continue }
                    let r = CGRect(x: CGFloat(Self.xs[k]) * (dot + CELL), y: CGFloat(Self.ys[k]) * (dot + CELL), width: dot, height: dot)
                    ctx.fill(Dither.path(r, cell: CELL) { _, _ in level }, with: .color(ink))
                }
            }
        }
        .frame(width: side, height: side)
        .accessibilityLabel("Working")
    }
}

/// The working band: a ramp from `faint` to nothing marching a field cell every 100 ms.
struct WorkingBand: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { t in
            let step = still ? 0 : Int(t.date.timeIntervalSinceReferenceDate * 10)
            Canvas { ctx, size in
                ctx.fill(Dither.path(CGRect(origin: .zero, size: size), cell: FIELD) { _, k in 1 - Double((k + 12 * 64 - step % (12 * 64)) % 12) / 12 }, with: .color(Ink.faint))
            }
        }
        .frame(height: FIELD * 2)
        .accessibilityHidden(true)
    }
}

/// A gauge whose density is its reading: solid over `share`, a quarter over the rest.
struct Gauge: View {
    var share: Double
    var ink: Color = Ink.muted
    var width: CGFloat? = 40
    var height: CGFloat = 8

    var body: some View {
        Canvas { ctx, size in
            let cols = Int(size.width / FIELD)
            let on = share > 0 ? min(cols, max(1, Int(share * Double(cols) + 0.5))) : 0
            let split = CGFloat(on) * FIELD
            ctx.fill(Path(CGRect(x: 0, y: 0, width: split, height: size.height)), with: .color(ink))
            ctx.fill(Dither.path(CGRect(x: split, y: 0, width: size.width - split, height: size.height), cell: FIELD) { _, _ in 0.25 }, with: .color(ink))
        }
        .frame(width: width, height: height)
        .frame(maxWidth: width == nil ? .infinity : nil)
        .accessibilityHidden(true)
    }
}

/// The empty chat's picture: a sun half risen over its horizon, the horizon's lines thinning
/// toward the viewer; `rise` under 1 is the sun still coming up.
struct Sunrise: View {
    var rise: Double = 1
    var body: some View {
        Canvas { ctx, size in
            let cell = FIELD
            let w = size.width, h = size.height
            let horizon = (h * 0.62 / cell).rounded(.down) * cell
            let radius = (horizon * 0.95 / cell).rounded(.down) * cell
            let mid = (w / 2 / cell).rounded(.down) * cell
            let under = ((1 - min(1, max(0, rise))) * radius / cell).rounded(.down) * cell
            var p = Path()
            let rows = Int(horizon / cell)
            for r in 0..<rows {
                let y = CGFloat(r) * cell
                let dy = horizon + under - (y + cell / 2)
                guard dy < radius else { continue }
                let half = ((radius * radius - dy * dy).squareRoot() / cell + 0.5).rounded(.down) * cell
                let level = 0.2 + 0.8 * Double(y / horizon)
                p.addPath(Dither.path(CGRect(x: mid - half, y: y, width: half * 2, height: cell), cell: cell) { _, _ in level })
            }
            var y = horizon, gap = cell, level = 1.0, k = 0
            while y + cell <= h && k < 6 {
                p.addPath(Dither.path(CGRect(x: 0, y: y, width: w, height: cell), cell: cell) { _, _ in level })
                y += cell + gap
                gap += cell
                level *= 0.6
                k += 1
            }
            ctx.fill(p, with: .color(Ink.faint))
        }
        .accessibilityHidden(true)
    }
}

/// A cover in `ink` whose lower edge has come down to `front` (0..1): solid under it, dithered
/// away over a band above it. The first launch prints the screen top to bottom through it.
struct Curtain: View {
    var front: Double
    var ink: Color
    var body: some View {
        Canvas { ctx, size in
            let band: CGFloat = 48
            let edge = (CGFloat(front) * (size.height + band) / FIELD).rounded(.down) * FIELD
            let top = edge - band
            guard top < size.height else { return }
            let solid = max(0, edge)
            if solid < size.height { ctx.fill(Path(CGRect(x: 0, y: solid, width: size.width, height: size.height - solid)), with: .color(ink)) }
            let rows = Int(band / FIELD)
            ctx.fill(Dither.path(CGRect(x: 0, y: top, width: size.width, height: band), cell: FIELD) { r, _ in (Double(r) + 0.5) / Double(rows) }, with: .color(ink))
            if edge < size.height { ctx.fill(Dither.path(CGRect(x: 0, y: edge, width: size.width, height: FIELD), cell: FIELD) { _, _ in 0.5 }, with: .color(Ink.faint)) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A bot's avatar: its seed's sprite (FinalKit's `sprite`, the Mac's lib/sprite), a cell `side / 8`
/// points, in its hue, its shade cells that hue dithered half on.
struct Avatar: View {
    var seed: UInt64
    var side: CGFloat = 32
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let s = sprite(seed, hues: avatarHues)
        let v = (scheme == .dark ? huesDark : huesLight)[Int(s.hue % avatarHues)]
        let ink = Color(red: Double(v >> 16 & 0xff) / 255, green: Double(v >> 8 & 0xff) / 255, blue: Double(v & 0xff) / 255)
        Canvas { ctx, _ in
            let cell = (side / CGFloat(spriteSide)).rounded(.down)
            for y in 0..<spriteSide {
                for x in 0..<spriteSide where s.at(x, y) != 0 {
                    let r = CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell, height: cell)
                    ctx.fill(Dither.path(r, cell: CELL) { _, _ in s.at(x, y) == 2 ? 0.5 : 1 }, with: .color(ink))
                }
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}
