import SwiftUI
import FinalKit

/// A reply's Markdown: inline **strong**, ~~struck~~, `code` on a pill and links; headings, task
/// lists, lists and quotes keeping their indents and bars, code blocks with their language and a
/// copy button, and tables that scroll sideways when they do not fit. Reading stays clean paper:
/// no dither here.
struct MarkdownView: View {
    var text: String
    var muted = false

    var body: some View {
        let blocks = parseMarkdown(text)
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, b in BlockView(block: b, muted: muted) }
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
                VStack(alignment: .leading, spacing: 10) { ForEach(Array(blocks.enumerated()), id: \.offset) { BlockView(block: $1, muted: true) } }
            }
            .fixedSize(horizontal: false, vertical: true)
        case let .list(ordered, start, items):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Group {
                            if let done = item.task { Image(systemName: done ? "checkmark.square.fill" : "square").font(.system(size: 14)).foregroundStyle(Ink.muted) }
                            else { Text(ordered ? "\(start + i)." : "•").font(Face.reply.monospacedDigit()).foregroundStyle(Ink.muted) }
                        }
                        .frame(minWidth: 18, alignment: .trailing)
                        VStack(alignment: .leading, spacing: 6) { ForEach(Array(item.blocks.enumerated()), id: \.offset) { BlockView(block: $1, muted: muted) } }
                    }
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
                    Text(lang == "diff" || lang == "patch" ? CodeBlock.tinted(text) : AttributedString(text)).font(Face.code).foregroundStyle(Ink.fg).textSelection(.enabled).fixedSize()
                        .padding(.horizontal, 12).padding(.bottom, 12)
                }
            }
        }
    }
}

extension CodeBlock {
    /// A diff fence's lines as the Changes view tints them: what it adds in the done green, what
    /// it removes in red, its hunk heads quiet.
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
