import Foundation

// A CSV or TSV file's head as a table and a text file's first lines (lib/table.blood and
// lib/text_head.blood), for a reply to show them as the Mac does.

/// The rows and columns a reply shows of a table, the most the full screen holds, and the most
/// columns either keeps (SHOW_TABLE_ROWS, SHOW_TABLE_COLS, TABLE_ROWS_MOST, TABLE_COLS_MOST).
public let showTableRows = 12
public let showTableCols = 8
public let tableRowsMost = 5000
public let tableColsMost = 64

/// A table as read (Sheet): its header, its rows (each as many cells as the widest row held), how
/// many rows came after those held, whether that count is the file's (false for a head), and
/// whether the reading stopped at a record it could not read.
public struct Sheet: Equatable, Sendable {
    public var head: [String] = []
    public var rows: [[String]] = []
    public var cols = 0
    public var more = 0
    public var whole = true
    public var broken = false
    public init() {}
}

/// Whether `data`, a file's start, reads as text: some of it, and no zero byte but UTF-16's.
public func isText(_ data: Data) -> Bool { !data.isEmpty && !plainText(data).contains(0) }

/// `data` as UTF-8: UTF-16 with its byte order mark read, anything else as it is.
func plainText(_ data: Data) -> Data {
    guard data.starts(with: [0xff, 0xfe]) || data.starts(with: [0xfe, 0xff]) else { return data }
    return String(data: data.prefix(data.count & ~1), encoding: .utf16).map { Data($0.utf8) } ?? data
}

/// Whether file `name` is read with tabs: a .tsv, or one whose first line has tabs and no comma
/// (tab_separated).
public func tabSeparated(_ name: String, _ data: Data) -> Bool {
    if name.hasSuffix(".tsv") || name.hasSuffix(".TSV") { return true }
    if name.hasSuffix(".csv") || name.hasSuffix(".CSV") { return false }
    var tabs = 0, commas = 0
    for c in data {
        if c == 10 { break }
        if c == 9 { tabs += 1 }
        if c == 44 { commas += 1 }
    }
    return tabs > 0 && commas == 0
}

/// Reads `data` (`tab`: TSV, else CSV, quoted fields as RFC 4180 has them) into a sheet of its
/// header and at most `most` rows; a `head` is the start of a longer file, what follows its last
/// line break left out and the rows past those held not counted (read_sheet).
public func readSheet(_ data: Data, tab: Bool, most: Int, head: Bool) -> Sheet {
    var bytes = [UInt8](plainText(data))
    if head { bytes = Array(bytes[..<((bytes.lastIndex(of: 10)).map { $0 + 1 } ?? 0)]) }
    if bytes.starts(with: [0xef, 0xbb, 0xbf]) { bytes.removeFirst(3) }
    var s = Sheet()
    s.whole = !head
    let sep: UInt8 = tab ? 9 : 44
    var first = true
    var record: [String] = []
    var field: [UInt8] = []
    var i = 0
    func take(_ r: [String]) {
        // A blank line is no row.
        if r.isEmpty || (r.count == 1 && r[0].isEmpty) { return }
        if !first && s.rows.count >= most { s.more += 1; return }
        let cells = r.prefix(tableColsMost).map(cellText)
        s.cols = max(s.cols, cells.count)
        if first { s.head = Array(cells); first = false } else { s.rows.append(Array(cells)) }
    }
    func endField() { record.append(String(decoding: field, as: UTF8.self)); field = [] }
    reading: while i < bytes.count {
        let c = bytes[i]
        if c == 34 && field.isEmpty {
            // A quoted field: to its closing quote, a doubled quote one quote.
            i += 1
            var closed = false
            while i < bytes.count {
                if bytes[i] == 34 {
                    if i + 1 < bytes.count && bytes[i + 1] == 34 { field.append(34); i += 2; continue }
                    closed = true; i += 1; break
                }
                field.append(bytes[i]); i += 1
            }
            if !closed { s.broken = true; break reading }
            if i < bytes.count && bytes[i] != sep && bytes[i] != 10 && bytes[i] != 13 { s.broken = true; break reading }
            continue
        }
        if c == sep { endField(); i += 1; continue }
        if c == 13 || c == 10 {
            endField(); take(record); record = []
            i += (c == 13 && i + 1 < bytes.count && bytes[i + 1] == 10) ? 2 : 1
            continue
        }
        field.append(c); i += 1
    }
    if !s.broken && (!field.isEmpty || !record.isEmpty) { endField(); take(record) }
    // Every row as wide as the widest, the header too.
    while s.head.count < s.cols { s.head.append("") }
    for r in s.rows.indices { while s.rows[r].count < s.cols { s.rows[r].append("") } }
    return s
}

/// A cell's text as one line.
private func cellText(_ t: String) -> String {
    t.replacingOccurrences(of: "\r\n", with: " ").replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ").trimmingCharacters(in: .whitespaces)
}

/// A cell's number: digits with a sign, a point, thousands' commas, a leading currency sign or a
/// trailing percent; nil for anything else (number_of).
public func numberOf(_ cell: String) -> Double? {
    var t = cell.trimmingCharacters(in: .whitespaces)
    if t.hasPrefix("$") { t.removeFirst() }
    if t.hasSuffix("%") { t.removeLast() }
    t = t.replacingOccurrences(of: ",", with: "")
    if t.isEmpty || !t.allSatisfy({ "0123456789.-+eE".contains($0) }) { return nil }
    return Double(t)
}

/// Whether column `col` holds numbers, every cell but the empty, so it is set to the right
/// (numeric_col).
public func numericCol(_ rows: [[String]], _ col: Int) -> Bool {
    var any = false
    for r in rows {
        let c = col < r.count ? r[col].trimmingCharacters(in: .whitespaces) : ""
        if c.isEmpty { continue }
        if numberOf(c) == nil { return false }
        any = true
    }
    return any
}

/// The order of `rows` sorted by column `col` (`down`: largest first): numbers by value and
/// before words, words without regard to case, empty cells last either way, ties in their order
/// (sorted_rows).
public func sortedRows(_ rows: [[String]], _ col: Int, down: Bool) -> [Int] {
    func cell(_ i: Int) -> String { col < rows[i].count ? rows[i][col].trimmingCharacters(in: .whitespaces) : "" }
    func order(_ a: String, _ b: String) -> Int {
        switch (numberOf(a), numberOf(b)) {
        case let (p?, q?): return p < q ? -1 : p > q ? 1 : 0
        case (.some, nil): return -1
        case (nil, .some): return 1
        default:
            let (x, y) = (Array(a.utf8).map(lower), Array(b.utf8).map(lower))
            for (c, d) in zip(x, y) where c != d { return c < d ? -1 : 1 }
            return x.count < y.count ? -1 : x.count > y.count ? 1 : 0
        }
    }
    return rows.indices.sorted { i, j in
        let (a, b) = (cell(i), cell(j))
        let k = a.isEmpty && b.isEmpty ? 0 : a.isEmpty ? 1 : b.isEmpty ? -1 : down ? -order(a, b) : order(a, b)
        return k != 0 ? k < 0 : i < j
    }
}

private func lower(_ c: UInt8) -> UInt8 { c >= 65 && c <= 90 ? c + 32 : c }

/// The line under a table: how many more rows and columns there are than it shows, "" when it
/// shows them all (table_more).
public func tableMore(_ s: Sheet, rows: Int, cols: Int) -> String {
    var parts: [String] = []
    let n = max(0, s.rows.count - rows) + s.more
    if n > 0 || !s.whole { parts.append(s.whole ? "\(n) more \(n == 1 ? "row" : "rows")" : "More rows") }
    if s.cols > cols { parts.append("\(s.cols - cols) more \(s.cols - cols == 1 ? "column" : "columns")") }
    return parts.joined(separator: " · ")
}

/// A column's width from its cells: its characters at about the body's average advance, between
/// the narrowest and the widest (CELL_CHAR_W, COL_LEAST, COL_MOST).
public let cellCharW = 8.2
public let colLeast = 44.0
public let colMost = 240.0

/// The widths of the first `cols` columns of `head` and `rows`, by their longest cell (the
/// header's counted a little wider), `most` the widest one is set (sheet_widths).
public func sheetWidths(_ head: [String], _ rows: [[String]], cols: Int, most: Double = colMost) -> [Double] {
    (0..<min(cols, head.count)).map { k in
        var longest = Double(head[k].count) * 1.08
        for r in rows where k < r.count { longest = max(longest, Double(r[k].count)) }
        return (min(most, max(colLeast, longest * cellCharW + 2))).rounded(.up)
    }
}

/// The lines a reply shows of a text file (SHOW_TEXT_LINES).
public let showTextLines = 16

/// A text's first lines (tabs as four spaces) and how many follow, or, for a head, only that
/// more may (TextHead).
public struct TextHead: Equatable, Sendable {
    public var lines: [String] = []
    public var more = 0
    public var whole = true
}

/// `data`'s first `most` lines; a `head` is the start of a longer file, its cut last line left
/// out (text_head).
public func textHead(_ data: Data, most: Int, head: Bool) -> TextHead {
    var all = String(decoding: plainText(data), as: UTF8.self).components(separatedBy: "\n")
    // A last line with no break after it is cut where the head ends, unless the file ends there.
    if head && all.count > 1 { all.removeLast() }
    if !head, let last = all.last, last.isEmpty { all.removeLast() }
    var out = TextHead()
    out.whole = !head
    for l in all {
        if out.lines.count >= most { out.more += 1; continue }
        let line = l.hasSuffix("\r") ? String(l.dropLast()) : l
        out.lines.append(line.replacingOccurrences(of: "\t", with: "    "))
    }
    return out
}

/// The line under a text's first lines: how many more there are, "" when it shows them all
/// (text_more).
public func textMore(_ h: TextHead) -> String {
    if !h.whole { return "More lines" }
    return h.more == 0 ? "" : "\(h.more) more \(h.more == 1 ? "line" : "lines")"
}
