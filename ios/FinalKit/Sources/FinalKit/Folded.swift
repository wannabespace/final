import Foundation

// Finding words in a text: lib/folded.blood's twin. Case is ignored in every script, and the accents
// of letters, so "дев" finds "Дев" and "resume" finds "résumé", by the one rule the server, the
// Mac and its marks find by.

/// Each letter, then the accented ones read as it.
private let plainOf: [UInt32: UInt32] = {
    var out: [UInt32: UInt32] = [:]
    for g in ["aàáâãäåāăąǎạảấầẩẫậắằẳẵặ", "cçćĉċč", "dďđ", "eèéêëēĕėęěẹẻẽếềểễệ", "gĝğġģǧ", "hĥħ", "iìíîïĩīĭįıǐỉị", "jĵ", "kķ", "lĺļľŀł", "nñńņňŉ", "oòóôõöøōŏőơǒọỏốồổỗộớờởỡợ", "rŕŗř", "sśŝşšș", "tţťŧț", "uùúûüũūŭůűųưǔụủứừửữự", "wŵẁẃẅ", "yýÿŷỳỵỷỹ", "zźżž", "еѐё", "иѝ"] {
        let all = Array(g.unicodeScalars)
        for c in all.dropFirst() { out[c.value] = all[0].value }
    }
    return out
}()

/// A character as it is compared: small, less its accent.
func foldedScalar(_ c: Unicode.Scalar) -> UInt32 {
    let v = c.value
    if v < 0x80 { return v >= 0x41 && v <= 0x5a ? v + 32 : v }
    if v >= 0x410 && v < 0x450 { return v < 0x430 ? v + 32 : v }
    let small = c.properties.lowercaseMapping.unicodeScalars
    let f = small.count == 1 ? small.first!.value : v
    // The final sigma is a sigma, as in any fold.
    return f == 0x3c2 ? 0x3c3 : plainOf[f] ?? f
}

/// A mark that joins the letter before it: no letter of its own.
private func joins(_ c: Unicode.Scalar) -> Bool { c.value >= 0x300 && c.value < 0x370 }

/// What is searched for, folded once.
public struct Wanted: Sendable {
    let chars: [UInt32]

    public init(_ part: String) {
        chars = part.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.filter { !joins($0) }.map(foldedScalar)
    }

    public var isEmpty: Bool { chars.isEmpty }

    /// Where `text` first holds it, from its first letter to past its last one and the marks on that.
    public func within(_ text: String) -> Range<String.Index>? {
        guard let first = chars.first else { return nil }
        let u = text.unicodeScalars
        var i = u.startIndex
        while i < u.endIndex {
            if foldedScalar(u[i]) == first, !joins(u[i]), let end = ends(u, u.index(after: i)) { return i..<end }
            i = u.index(after: i)
        }
        return nil
    }

    private func ends(_ u: String.UnicodeScalarView, _ at: String.Index) -> String.Index? {
        var (i, k) = (at, 1)
        while i < u.endIndex {
            if !joins(u[i]) {
                if k == chars.count { return i }
                if foldedScalar(u[i]) != chars[k] { return nil }
                k += 1
            }
            i = u.index(after: i)
        }
        return k == chars.count ? i : nil
    }
}

/// Whether `text` holds `part`, case and accents ignored.
public func containsFolded(_ text: String, _ part: String) -> Bool { part.isEmpty || Wanted(part).within(text) != nil }

/// The line of `text` that holds `q`, as a chat's row shows it (`found_line`): its Markdown's marks and
/// runs of spaces left out, begun at a word a little before what was found, "…" where it is cut.
public func foundLine(_ text: String, _ q: Wanted) -> String {
    guard let at = q.within(text) else { return "" }
    let start = text[..<at.lowerBound].lastIndex(where: \.isNewline).map { text.index(after: $0) } ?? text.startIndex
    let end = text[at.upperBound...].firstIndex(where: \.isNewline) ?? text.endIndex
    let near = text.index(at.lowerBound, offsetBy: -200, limitedBy: start) ?? start
    let far = text.index(at.upperBound, offsetBy: 300, limitedBy: end) ?? end
    let raw = String(text[near..<far])
    var line = oneSpaced(linePlain(raw))
    if q.within(line) == nil { line = oneSpaced(raw) }
    guard let a = q.within(line)?.lowerBound else { return "" }
    var head = line.index(a, offsetBy: -foundLead, limitedBy: line.startIndex) ?? line.startIndex
    let cut = head > line.startIndex || near > start
    if head > line.startIndex { head = line[head..<a].firstIndex(of: " ").map { line.index(after: $0) } ?? a }
    let tail = line.index(head, offsetBy: foundMost, limitedBy: line.endIndex) ?? line.endIndex
    return (cut ? "…" : "") + line[head..<tail] + (tail < line.endIndex || far < end ? "…" : "")
}

private let foundLead = 16
private let foundMost = 120

/// A line less what Markdown writes round its words.
private func linePlain(_ line: String) -> String {
    var s = line.trimmingCharacters(in: .whitespaces)
    while s.hasPrefix("#") || s.hasPrefix(">") || s.hasPrefix("- ") || s.hasPrefix("* ") { s = String(s.dropFirst()).trimmingCharacters(in: .whitespaces) }
    return s.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
}

private func oneSpaced(_ line: String) -> String { line.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\r" }).joined(separator: " ") }
