import SwiftUI
import FinalKit

/// A reply's Markdown: inline **strong**, ~~struck~~, `code` on a pill and links; headings, task
/// lists, lists and quotes keeping their indents and bars, code blocks with their language and a
/// copy button, and tables that scroll sideways when they do not fit. Reading stays clean paper:
/// no dither here.
struct MarkdownView: View {
    var text: String
    var muted = false
    /// The questions of this reply the person answered (`Chat.answered`): the list that offered
    /// each choice keeps its pick ticked, so scrolling back shows what was answered.
    var answered: [Answered] = []

    var body: some View {
        let blocks = parseMarkdown(text)
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, b in BlockView(block: b, muted: muted, answered: answered) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Inline Markdown as styled text in Final's faces.
func inline(_ md: String, size: CGFloat = 16, muted: Bool = false) -> AttributedString {
    var s = (try? AttributedString(markdown: md, options: .init(allowsExtendedAttributes: true, interpretedSyntax: .inlineOnlyPreservingWhitespace, failurePolicy: .returnPartiallyParsedIfPossible))) ?? AttributedString(md)
    s.font = Face.sans(size)
    s.foregroundColor = muted ? Ink.muted : Ink.fg
    for run in s.runs {
        guard let intent = run.inlinePresentationIntent else {
            if run.link != nil { s[run.range].underlineStyle = .single; s[run.range].underlineColor = UIColor(Ink.faint) }
            continue
        }
        if intent.contains(.code) {
            s[run.range].font = Face.mono(size - 2.5)
            s[run.range].backgroundColor = Ink.pill
        } else if intent.contains(.stronglyEmphasized) {
            s[run.range].font = Face.sans(size, .semibold)
        } else if intent.contains(.emphasized) {
            s[run.range].font = Face.sans(size, .medium)
        }
        if intent.contains(.strikethrough) { s[run.range].strikethroughStyle = .single }
        if run.link != nil { s[run.range].underlineStyle = .single }
    }
    return s
}

struct BlockView: View {
    var block: Block
    var muted = false
    var answered: [Answered] = []

    var body: some View {
        switch block {
        case let .heading(level, text):
            let size: CGFloat = level == 1 ? 22 : level == 2 ? 19 : level == 3 ? 17 : 16
            Text(inline(text, size: size, muted: level >= 6 || muted)).font(Face.sans(size, level == 4 ? .semibold : .medium))
                .accessibilityAddTraits(.isHeader)
                .padding(.top, level <= 2 ? 6 : 2)
        case let .paragraph(text):
            // Held, a reply offers Copy, Quote and Select Text… (a range to quote), so its words
            // are not selectable in place.
            Text(inline(text, muted: muted)).fixedSize(horizontal: false, vertical: true)
        case let .code(lang, text):
            CodeBlock(lang: lang, text: text)
        case let .image(pics):
            PictureBlock(pics: pics)
        case let .quote(blocks):
            HStack(alignment: .top, spacing: 12) {
                Rectangle().fill(Ink.hairlineHover).frame(width: 2)
                VStack(alignment: .leading, spacing: 10) { ForEach(Array(blocks.enumerated()), id: \.offset) { BlockView(block: $1, muted: true, answered: answered) } }
            }
            .fixedSize(horizontal: false, vertical: true)
        case let .list(ordered, start, items):
            // A question's choices the person answered: the pick's marker is a check (the Mac's
            // ticked choice), the others stay as they were.
            let picked = tick(items, answered)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Group {
                            if i == picked { Mark(symbol: "checkmark", ink: Ink.fg, scale: 2) }
                            else if let done = item.task { Image(systemName: done ? "checkmark.square.fill" : "square").font(.system(size: 14)).foregroundStyle(Ink.muted) }
                            else { Text(ordered ? "\(start + i)." : "•").font(Face.reply.monospacedDigit()).foregroundStyle(Ink.muted) }
                        }
                        .frame(minWidth: 18, alignment: .trailing)
                        VStack(alignment: .leading, spacing: 6) { ForEach(Array(item.blocks.enumerated()), id: \.offset) { BlockView(block: $1, muted: muted, answered: answered) } }
                    }
                    .accessibilityElement(children: i == picked ? .combine : .contain)
                    .accessibilityValue(i == picked ? "Your answer" : "")
                }
            }
        case let .table(header, align, rows):
            TableBlock(header: header, align: align, rows: rows)
        case .rule:
            Rectangle().fill(Ink.hairline).frame(height: CELL)
        }
    }
}

/// A code block: its lines and indents kept, scrolling sideways, the fence's language as a quiet
/// label and a copy button.
struct CodeBlock: View {
    var lang: String
    var text: String
    /// A command's output's runs in a terminal's colours and marks (`termTinted`).
    var tints: [Tint] = []
    @Environment(\.self) private var env
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(lang.isEmpty ? " " : lang).font(Face.micro).foregroundStyle(Ink.muted)
                    Spacer()
                    CopyButton(text: text, label: "Copy code")
                }
                .padding(.leading, 12).padding(.trailing, 4).frame(height: 30)
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(!tints.isEmpty ? CodeBlock.term(text, tints, env) : lang == "diff" || lang == "patch" ? CodeBlock.tinted(text) : AttributedString(text)).font(Face.code).foregroundStyle(Ink.fg).textSelection(.enabled).fixedSize()
                        .padding(.horizontal, 12).padding(.bottom, 12)
                }
            }
        }
    }
}

extension CodeBlock {
    /// A diff fence's lines tinted as the Mac's: what it adds in the done green, what it removes
    /// in red, its hunk heads quiet.
    static func tinted(_ text: String) -> AttributedString {
        var out = AttributedString()
        let lines = text.components(separatedBy: "\n")
        for (n, l) in lines.enumerated() {
            var a = AttributedString(l + (n < lines.count - 1 ? "\n" : ""))
            if l.hasPrefix("+") && !l.hasPrefix("+++") { a.foregroundColor = Ink.done }
            else if l.hasPrefix("-") && !l.hasPrefix("---") { a.foregroundColor = Ink.destructive }
            else if l.hasPrefix("@@") { a.foregroundColor = Ink.muted }
            out += a
        }
        return out
    }
}

extension CodeBlock {
    /// A command's output as a terminal shows it (view/term.blood's `term_runs`): the sixteen
    /// named colours are the theme's (`Ink.ansi`), the rest as given, moved toward the ink until
    /// they read on the card; bold is the full ink, since the mono face has no heavier weight;
    /// dim and italic read as the output's own ink; underlined text and an OSC 8 link are a
    /// link's run, struck-out text a struck one, and inverse swaps the ink and the card.
    static func term(_ text: String, _ tints: [Tint], _ env: EnvironmentValues) -> AttributedString {
        let s = Array(text.unicodeScalars)
        var out = AttributedString()
        var at = 0
        func piece(_ a: Int, _ b: Int) -> AttributedString { AttributedString(String(String.UnicodeScalarView(s[a..<b]))) }
        for t in tints {
            let a = max(t.from, at), b = min(t.to, s.count)
            guard b > a else { continue }
            if a > at { out += piece(at, a) }
            var run = piece(a, b)
            let ink = color(t.fg) ?? (t.marks & Tint.bold != 0 ? Ink.fg : nil)
            let paper = color(t.bg)
            let (fg, bg) = t.marks & Tint.inverse != 0 ? (paper ?? Ink.input, Optional(ink ?? Ink.fg)) : (ink, paper)
            if let fg { run.foregroundColor = readable(fg, on: bg ?? Ink.input, env) }
            if let bg { run.backgroundColor = bg }
            if !t.href.isEmpty || t.marks & Tint.underline != 0 { run.underlineStyle = .single }
            if !t.href.isEmpty, let u = URL(string: t.href) { run.link = u }
            if t.marks & Tint.struck != 0 { run.strikethroughStyle = .single }
            out += run
            at = b
        }
        if at < s.count { out += piece(at, s.count) }
        return out
    }

    /// A tint's colour on this theme, or none for the terminal's own (view/term.blood's `term_color`).
    static func color(_ c: UInt32) -> Color? {
        if c == 0 { return nil }
        func rgb(_ v: UInt32) -> Color { Color(red: Double(v >> 16 & 0xff) / 255, green: Double(v >> 8 & 0xff) / 255, blue: Double(v & 0xff) / 255) }
        if c & Tint.trueColor != 0 { return rgb(c & 0xFFFFFF) }
        let k = Int(c - 1)
        if k < 16 { return Ink.ansi[k] }
        if k >= 232 { let g = UInt32(8 + (k - 232) * 10); return rgb(g << 16 | g << 8 | g) }
        func cube(_ x: Int) -> UInt32 { x == 0 ? 0 : UInt32(55 + x * 40) }
        let n = k - 16
        return rgb(cube(n / 36) << 16 | cube(n / 6 % 6) << 8 | cube(n % 6))
    }

    /// `c`, moved toward the ink in quarter steps until it reads 4.5:1 on `paper`, or the ink.
    static func readable(_ c: Color, on paper: Color, _ env: EnvironmentValues) -> Color {
        func lum(_ x: Color) -> Float { let r = x.resolve(in: env); return 0.2126 * r.linearRed + 0.7152 * r.linearGreen + 0.0722 * r.linearBlue }
        func contrast(_ a: Float, _ b: Float) -> Float { (max(a, b) + 0.05) / (min(a, b) + 0.05) }
        let p = lum(paper)
        let ink = contrast(lum(Ink.fg), p) >= contrast(lum(Ink.input), p) ? Ink.fg : Ink.input
        for k in 0..<4 {
            let m = c.mix(with: ink, by: Double(k) * 0.25, in: .device)
            if contrast(lum(m), p) >= 4.5 { return m }
        }
        return ink
    }
}

/// A table sized to its content, each column's alignment kept, sideways when it does not fit.
struct TableBlock: View {
    var header: [String]
    var align: [Align]
    var rows: [[String]]
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow { ForEach(header.indices, id: \.self) { cell(header[$0], $0, head: true) } }
                Rectangle().fill(Ink.hairlineHover).frame(height: CELL).gridCellUnsizedAxes(.horizontal)
                ForEach(rows.indices, id: \.self) { r in
                    GridRow { ForEach(header.indices, id: \.self) { cell(r < rows.count && $0 < rows[r].count ? rows[r][$0] : "", $0, head: false) } }
                    if r < rows.count - 1 { Rectangle().fill(Ink.hairline).frame(height: CELL).gridCellUnsizedAxes(.horizontal) }
                }
            }
        }
    }

    private func cell(_ s: String, _ k: Int, head: Bool) -> some View {
        let a = k < align.count ? align[k] : .leading
        return Text(inline(s, size: 15)).font(Face.sans(15, head ? .medium : .regular))
            .multilineTextAlignment(a == .trailing ? .trailing : a == .center ? .center : .leading)
            .frame(maxWidth: 280, alignment: a == .trailing ? .trailing : a == .center ? .center : .leading)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .gridColumnAlignment(a == .trailing ? .trailing : a == .center ? .center : .leading)
    }
}
