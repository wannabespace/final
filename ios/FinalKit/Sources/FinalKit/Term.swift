// A command's output as a terminal would leave it: the twin of lib/term.blood.

/// A terminal's text drawn in one way other than the plain one (lib/term.blood's `Tint`):
/// scalars `from` to `to` of the text, a colour 0 for the terminal's own, 1 to 256 for the
/// 256-colour palette's (its index and one: 1 to 16 the sixteen named ones), or `trueColor` with
/// the colour; its marks (`Tint.bold` …); `href` the link OSC 8 made of it.
public struct Tint: Equatable, Sendable {
    public var from: Int
    public var to: Int
    public var fg: UInt32 = 0
    public var bg: UInt32 = 0
    public var marks: UInt8 = 0
    public var href = ""
    public static let bold: UInt8 = 1, dim: UInt8 = 2, italic: UInt8 = 4, underline: UInt8 = 8, inverse: UInt8 = 16, struck: UInt8 = 32
    public static let trueColor: UInt32 = 0x1000000
}

/// `raw` as a terminal would leave it, as plain text: the twin of `term_text` without its tints.
public func termText(_ raw: String) -> String { termTinted(raw).0 }

/// `raw` as a terminal would leave it, as plain text and the runs of it drawn otherwise
/// (lib/term.blood's `term_text`): SGR's colours and marks kept as `Tint`s, a carriage return, a
/// backspace, the cursor moving up, down or along a row and a row or what follows erased applied
/// (so a progress bar ends as its last state), OSC 8 links kept, and every other control
/// sequence dropped. A text without an escape, a carriage return or a backspace is as it is.
public func termTinted(_ raw: String) -> (String, [Tint]) {
    let s = Array(raw.unicodeScalars)
    guard s.contains(where: { $0 == "\u{1B}" || $0 == "\r" || $0 == "\u{8}" || ($0.value >= 0x80 && $0.value <= 0x9F) }) else { return (raw, []) }
    struct Pen: Equatable { var fg: UInt32 = 0, bg: UInt32 = 0, marks: UInt8 = 0, href = "" }
    struct Cell { var c: Unicode.Scalar?; var pen = 0 }
    var rows: [[Cell]] = [[]]
    var pens = [Pen()]
    var pen = 0, row = 0, col = 0
    func room() { while rows.count <= row { rows.append([]) } }
    func take(_ p: Pen) {
        if let k = pens.firstIndex(of: p) { pen = k; return }
        if pens.count >= 256 { pen = 0; return }
        pens.append(p); pen = pens.count - 1
    }
    func sgr(_ groups: [[Int]]) {
        var p = pens[pen]
        if groups.count == 1 && groups[0].isEmpty { p = Pen(href: p.href) }
        var g = 0
        while g < groups.count {
            let ps = groups[g]
            g += 1
            guard let code = ps.first else { continue }
            if code == 38 || code == 48 || code == 58 {
                // A colour: in its own group's numbers (38:5:n, 38:2::r:g:b) or the groups after (38;5;n).
                var args: [Int] = []
                if ps.count > 1 {
                    args = Array(ps.dropFirst())
                    if args.count >= 5 && args[0] == 2 { args = [2, args[2], args[3], args[4]] }
                } else {
                    while g < groups.count, !groups[g].isEmpty, args.isEmpty || args.count < (args[0] == 2 ? 4 : 2) { args.append(groups[g][0]); g += 1 }
                }
                var color: UInt32 = 0
                if args.count >= 2 && args[0] == 5 && args[1] < 256 { color = UInt32(args[1] + 1) }
                else if args.count >= 4 && args[0] == 2 { color = Tint.trueColor | UInt32(min(args[1], 255) << 16 | min(args[2], 255) << 8 | min(args[3], 255)) }
                if code == 38 { p.fg = color } else if code == 48 { p.bg = color }
                continue
            }
            switch code {
            case 0: p = Pen(href: p.href)
            case 1: p.marks |= Tint.bold
            case 2: p.marks |= Tint.dim
            case 3: p.marks |= Tint.italic
            case 4: p.marks = ps.count > 1 && ps[1] == 0 ? p.marks & ~Tint.underline : p.marks | Tint.underline
            case 7: p.marks |= Tint.inverse
            case 9: p.marks |= Tint.struck
            case 21: p.marks |= Tint.underline
            case 22: p.marks &= ~(Tint.bold | Tint.dim)
            case 23: p.marks &= ~Tint.italic
            case 24: p.marks &= ~Tint.underline
            case 27: p.marks &= ~Tint.inverse
            case 29: p.marks &= ~Tint.struck
            case 39: p.fg = 0
            case 49: p.bg = 0
            case 30...37: p.fg = UInt32(code - 30 + 1)
            case 40...47: p.bg = UInt32(code - 40 + 1)
            case 90...97: p.fg = UInt32(code - 90 + 9)
            case 100...107: p.bg = UInt32(code - 100 + 9)
            default: break
            }
        }
        take(p)
    }
    var i = 0
    while i < s.count {
        let c = s[i]
        let csi = c == "\u{9B}" || (c == "\u{1B}" && i + 1 < s.count && s[i + 1] == "[")
        let osc = c == "\u{9D}" || (c == "\u{1B}" && i + 1 < s.count && s[i + 1] == "]")
        if csi {
            var j = i + (c == "\u{9B}" ? 1 : 2)
            let from = j
            while j < s.count, !(0x40...0x7E).contains(s[j].value) { j += 1 }
            guard j < s.count else { break }
            let params = String(String.UnicodeScalarView(s[from..<j]))
            let fin = s[j]
            i = j + 1
            // A private mode (?25l) or an intermediate byte: nothing a transcript shows.
            if params.contains(where: { !"0123456789;:".contains($0) }) { continue }
            let groups: [[Int]] = params.isEmpty ? [[]] : params.split(separator: ";", omittingEmptySubsequences: false).map { $0.split(separator: ":", omittingEmptySubsequences: false).map { min(Int($0) ?? 0, 0xFFFFFF) } }
            let first = groups.first?.first ?? 0
            let n = max(first, 1)
            room()
            switch fin {
            case "m": sgr(groups)
            case "A": row = max(row - n, 0)
            case "B": row += n; room()
            case "C": col += n
            case "D": col = max(col - n, 0)
            case "E": row += n; col = 0; room()
            case "F": row = max(row - n, 0); col = 0
            case "G": col = n - 1
            case "K":
                if first == 0 { if col < rows[row].count { rows[row].removeSubrange(col...) } }
                else if first == 1 { for k in 0..<min(col + 1, rows[row].count) { rows[row][k] = Cell() } }
                else if first == 2 { rows[row] = [] }
            case "J":
                if first == 0 {
                    if col < rows[row].count { rows[row].removeSubrange(col...) }
                    rows.removeSubrange((row + 1)...)
                }
            default: break
            }
            continue
        }
        if osc {
            var j = i + (c == "\u{9D}" ? 1 : 2)
            let from = j
            while j < s.count, s[j] != "\u{7}", s[j] != "\u{9C}", !(s[j] == "\u{1B}" && j + 1 < s.count && s[j + 1] == "\\") { j += 1 }
            // OSC 8 starts or ends a link; the rest (a title, a folder, a notification) is dropped.
            let body = String(String.UnicodeScalarView(s[from..<min(j, s.count)]))
            if body.hasPrefix("8;"), let semi = body.dropFirst(2).firstIndex(of: ";") {
                var p = pens[pen]
                p.href = String(body[body.index(after: semi)...])
                take(p)
            }
            i = j < s.count && s[j] == "\u{1B}" ? j + 2 : j + 1
            continue
        }
        if c == "\u{1B}" {
            // An escape with intermediate bytes, then its final one.
            var j = i + 1
            while j < s.count, (0x20...0x2F).contains(s[j].value) { j += 1 }
            i = j + 1
            continue
        }
        switch c {
        case "\n": row += 1; col = 0; room()
        case "\r": col = 0
        case "\u{8}": col = max(col - 1, 0)
        default:
            if c.value >= 0x20 && c.value != 0x7F && !(0x80...0x9F).contains(c.value) || c == "\t" {
                room()
                while rows[row].count < col { rows[row].append(Cell()) }
                if col < rows[row].count { rows[row][col] = Cell(c: c, pen: pen) } else { rows[row].append(Cell(c: c, pen: pen)) }
                col += 1
            }
        }
        i += 1
    }
    var out = String.UnicodeScalarView()
    var tints: [Tint] = []
    var n = 0, last = 0
    for (k, r) in rows.enumerated() {
        if k > 0 { out.append("\n"); n += 1 }
        var end = r.count
        while end > 0, r[end - 1].pen == 0, r[end - 1].c == nil || r[end - 1].c == " " { end -= 1 }
        for cell in r[..<end] {
            out.append(cell.c ?? " ")
            n += 1
            guard cell.pen != 0 else { continue }
            if let t = tints.last, last == cell.pen, t.to == n - 1 { tints[tints.count - 1].to = n; continue }
            let p = pens[cell.pen]
            tints.append(Tint(from: n - 1, to: n, fg: p.fg, bg: p.bg, marks: p.marks, href: p.href))
            last = cell.pen
        }
    }
    return (String(out), tints)
}
