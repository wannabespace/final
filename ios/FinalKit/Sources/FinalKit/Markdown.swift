import Foundation

/// A reply's Markdown as blocks; inline text stays Markdown for the view to style.
public indirect enum Block: Equatable, Sendable {
    case heading(Int, String)
    case paragraph(String)
    case code(lang: String, text: String)
    case quote([Block])
    case list(ordered: Bool, start: Int, items: [ListItem])
    case table(header: [String], align: [Align], rows: [[String]])
    case rule
    /// A paragraph of nothing but pictures (`Block.Image`).
    case image([Pic])
}

public struct ListItem: Equatable, Sendable {
    /// nil for a plain item, else whether its task box is checked.
    public var task: Bool?
    public var blocks: [Block]
}

public enum Align: Sendable, Equatable { case leading, center, trailing }

/// The blocks of `text`: headings, paragraphs, fenced code, quotes, lists (task lists too),
/// tables and rules. A fence still open (a reply on the way) holds what came so far.
public func parseMarkdown(_ text: String) -> [Block] {
    parseBlocks(text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n"))
}

/// A long reply cut at blank lines outside its code fences into parts of at most `most`
/// paragraphs, so a transcript lays each out on its own; one part when it is short. Joined with a
/// blank line they are the reply again.
public func replyParts(_ text: String, most: Int = 12) -> [String] {
    var parts: [String] = [], cur: [String] = []
    var fenced = false, blocks = 0, blank = false
    for line in text.components(separatedBy: "\n") {
        let t = line.trimmingCharacters(in: .whitespaces)
        let fence = t.hasPrefix("```") || t.hasPrefix("~~~")
        if !fenced && t.isEmpty { blank = true; cur.append(line); continue }
        if blank && !fenced {
            blocks += 1
            if blocks >= most {
                while let l = cur.last, l.trimmingCharacters(in: .whitespaces).isEmpty { cur.removeLast() }
                parts.append(cur.joined(separator: "\n")); cur = []; blocks = 0
            }
        }
        blank = false
        if fence { fenced.toggle() }
        cur.append(line)
    }
    while let l = cur.last, l.trimmingCharacters(in: .whitespaces).isEmpty { cur.removeLast() }
    if !cur.isEmpty || parts.isEmpty { parts.append(cur.joined(separator: "\n")) }
    return parts
}

private func indentOf(_ l: String) -> Int {
    var n = 0
    for c in l { if c == " " { n += 1 } else if c == "\t" { n += 4 } else { break } }
    return n
}

private func dropIndent(_ l: String, _ n: Int) -> String {
    var k = 0
    var i = l.startIndex
    while i < l.endIndex, k < n, l[i] == " " || l[i] == "\t" { k += l[i] == "\t" ? 4 : 1; i = l.index(after: i) }
    return String(l[i...])
}

/// A list item's marker: whether ordered, its number, and how far its text starts.
private func marker(_ l: String) -> (ordered: Bool, n: Int, width: Int, text: String)? {
    let ind = indentOf(l)
    let t = dropIndent(l, ind)
    if let c = t.first, "-*+".contains(c), t.dropFirst().first == " " { return (false, 0, ind + 2, String(t.dropFirst(2))) }
    let num = t.prefix { $0.isASCII && $0.isNumber }
    if !num.isEmpty, num.count <= 9 {
        let after = t.dropFirst(num.count)
        if let d = after.first, d == "." || d == ")", after.dropFirst().first == " " { return (true, Int(num) ?? 1, ind + num.count + 2, String(after.dropFirst(2))) }
    }
    return nil
}

private func isRule(_ l: String) -> Bool {
    let t = l.replacingOccurrences(of: " ", with: "")
    return t.count >= 3 && (Set(t) == ["-"] || Set(t) == ["*"] || Set(t) == ["_"])
}

private func cells(_ l: String) -> [String] {
    var t = l.trimmingCharacters(in: .whitespaces)
    if t.hasPrefix("|") { t.removeFirst() }
    if t.hasSuffix("|") && !t.hasSuffix("\\|") { t.removeLast() }
    var out: [String] = []
    var cur = ""
    var code = false
    var esc = false
    for c in t {
        if esc { cur.append(c); esc = false; continue }
        if c == "\\" { esc = true; cur.append(c); continue }
        if c == "\u{60}" { code.toggle() }
        if c == "|" && !code { out.append(cur.trimmingCharacters(in: .whitespaces)); cur = ""; continue }
        cur.append(c)
    }
    out.append(cur.trimmingCharacters(in: .whitespaces))
    return out.map { $0.replacingOccurrences(of: "\\|", with: "|") }
}

private func alignRow(_ l: String) -> [Align]? {
    guard l.contains("-"), l.contains("|") || l.trimmingCharacters(in: .whitespaces).hasPrefix(":") || l.trimmingCharacters(in: .whitespaces).hasPrefix("-") else { return nil }
    var out: [Align] = []
    for c in cells(l) {
        let s = c.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty, s.allSatisfy({ $0 == "-" || $0 == ":" }), s.contains("-") else { return nil }
        out.append(s.hasPrefix(":") && s.hasSuffix(":") ? .center : s.hasSuffix(":") ? .trailing : .leading)
    }
    return out
}

private func parseBlocks(_ lines: [String]) -> [Block] {
    var out: [Block] = []
    var para: [String] = []
    func flush() {
        if !para.isEmpty { let t = para.joined(separator: "\n"); out.append(picturesOnly(t).map { .image($0) } ?? .paragraph(t)); para = [] }
    }
    var i = 0
    while i < lines.count {
        let l = lines[i]
        let t = l.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { flush(); i += 1; continue }
        // A fence: three backticks or tildes, its language after them.
        if indentOf(l) < 4, t.hasPrefix("\u{60}\u{60}\u{60}") || t.hasPrefix("~~~") {
            flush()
            let fence = String(t.prefix { $0 == t.first })
            let lang = t.dropFirst(fence.count).trimmingCharacters(in: .whitespaces)
            let ind = indentOf(l)
            var body: [String] = []
            i += 1
            while i < lines.count {
                let s = lines[i].trimmingCharacters(in: .whitespaces)
                if s.hasPrefix(fence), s.allSatisfy({ $0 == fence.first }) { i += 1; break }
                body.append(dropIndent(lines[i], ind))
                i += 1
            }
            out.append(.code(lang: lang, text: body.joined(separator: "\n")))
            continue
        }
        if t.hasPrefix("#") {
            let hashes = t.prefix { $0 == "#" }.count
            if hashes <= 6, t.count == hashes || t.dropFirst(hashes).first == " " {
                flush()
                var h = t.dropFirst(hashes).trimmingCharacters(in: .whitespaces)
                while h.hasSuffix("#") { h.removeLast() }
                out.append(.heading(hashes, h.trimmingCharacters(in: .whitespaces)))
                i += 1
                continue
            }
        }
        if isRule(t), para.isEmpty || !t.allSatisfy({ $0 == "-" }) {
            flush(); out.append(.rule); i += 1; continue
        }
        if t.hasPrefix(">") {
            flush()
            var body: [String] = []
            while i < lines.count {
                let s = lines[i].trimmingCharacters(in: .whitespaces)
                guard s.hasPrefix(">") else { break }
                var rest = s.dropFirst()
                if rest.first == " " { rest = rest.dropFirst() }
                body.append(String(rest))
                i += 1
            }
            out.append(.quote(parseBlocks(body)))
            continue
        }
        if i + 1 < lines.count, t.contains("|"), let align = alignRow(lines[i + 1]) {
            flush()
            let header = cells(l)
            var rows: [[String]] = []
            i += 2
            while i < lines.count, lines[i].contains("|"), !lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                rows.append(cells(lines[i]))
                i += 1
            }
            out.append(.table(header: header, align: align + Array(repeating: .leading, count: max(0, header.count - align.count)), rows: rows))
            continue
        }
        if let m = marker(l), para.isEmpty || !m.ordered || m.n == 1 {
            flush()
            let base = indentOf(l)
            var items: [ListItem] = []
            while i < lines.count, let mk = marker(lines[i]), indentOf(lines[i]) == base, mk.ordered == m.ordered {
                var body = [mk.text]
                i += 1
                var blank = false
                while i < lines.count {
                    let s = lines[i]
                    if s.trimmingCharacters(in: .whitespaces).isEmpty { blank = true; body.append(""); i += 1; continue }
                    if indentOf(s) >= mk.width || (!blank && marker(s) == nil && indentOf(s) > base) { body.append(dropIndent(s, mk.width)); blank = false; i += 1; continue }
                    if !blank, marker(s) == nil, !s.trimmingCharacters(in: .whitespaces).hasPrefix("#"), !s.trimmingCharacters(in: .whitespaces).hasPrefix(">") { body.append(s.trimmingCharacters(in: .whitespaces)); i += 1; continue }
                    break
                }
                while body.last == "" { body.removeLast() }
                var task: Bool?
                if let first = body.first {
                    for (box, on) in [("[ ] ", false), ("[x] ", true), ("[X] ", true)] where first.hasPrefix(box) {
                        task = on
                        body[0] = String(first.dropFirst(4))
                    }
                }
                items.append(ListItem(task: task, blocks: parseBlocks(body)))
                if blank, i < lines.count, marker(lines[i]) == nil { break }
            }
            out.append(.list(ordered: m.ordered, start: m.n, items: items))
            continue
        }
        para.append(t)
        i += 1
    }
    flush()
    return out
}
