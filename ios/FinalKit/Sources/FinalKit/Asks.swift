import Foundation

// Whether a reply ends by asking the person something, read from its Markdown text alone: the
// twin of the Mac's lib/asks.blood (ported from the rich worktree's, 2026-12-25, before it
// landed in main), read conservatively: only how the reply ends counts, and only a question
// plainly put to the person.

public let questionMax = 160, choicesMax = 6
let choiceMax = 90, endingMax = 4000

/// The question `text` ends asking (its last sentence, plain, cut at `questionMax`), or "" (`question_of`).
public func questionOf(_ text: String) -> String {
    let blocks = asksBlocks(ending(text))
    guard let last = blocks.last else { return "" }
    if listItems(last).count >= 2 {
        let lines = last.components(separatedBy: "\n")
        let lead = !listItem(lines[0]) ? lines[0] : blocks.count >= 2 ? blocks[blocks.count - 2] : ""
        if choices(last).isEmpty { return "" }
        return asked(lead)
    }
    return asked(last)
}

/// The choices the reply offers with its question (`choices_of`): a list of two to `choicesMax`
/// short ones right before or after it, or "…: A or B?"; each as the person would answer it.
public func choicesOf(_ text: String) -> [String] {
    if questionOf(text).isEmpty { return [] }
    let blocks = asksBlocks(ending(text))
    let last = blocks[blocks.count - 1]
    let after = choices(last)
    if !after.isEmpty { return after }
    if blocks.count >= 2 {
        let before = choices(blocks[blocks.count - 2])
        if !before.isEmpty && last.components(separatedBy: "\n").count <= 2 { return before }
    }
    return either(questionOf(text))
}

/// One of several questions a reply ends asking (`Asked`): its words as the reply puts them, the
/// question itself and its choices.
public struct Asked: Equatable, Sendable {
    public var lead: String
    public var question: String
    public var choices: [String]
}

/// The questions `text` ends asking when it asks several, each with its own choices, in order
/// (`questions_of`); none for one, or for anything else at the end.
public func questionsOf(_ text: String) -> [Asked] { severalAt(text).0 }

/// `questionsOf` and how many of the reply's last blocks they take.
func severalAt(_ text: String) -> ([Asked], Int) {
    let blocks = asksBlocks(ending(text))
    var back: [Asked] = []
    var k = blocks.count
    while k > 0 {
        let b = blocks[k - 1]
        let nested = nestedQuestions(b)
        if !nested.isEmpty { back += nested.reversed(); k -= 1; continue }
        let cs = choices(b)
        if cs.isEmpty { break }
        let first = b.components(separatedBy: "\n")[0]
        let lead: String
        if !listItem(first) { lead = first } else if k >= 2 { lead = blocks[k - 2] } else { break }
        let q = asked(lead)
        if q.isEmpty { break }
        back.append(Asked(lead: unmark(lead.replacingOccurrences(of: "\n", with: " ")), question: q, choices: cs))
        k -= listItem(first) ? 2 : 1
    }
    return back.count < 2 ? ([], 0) : (back.reversed(), blocks.count - k)
}

private func nestedQuestions(_ b: String) -> [Asked] {
    var out: [Asked] = []
    var lead = "", cs: [String] = []
    for l in b.components(separatedBy: "\n") {
        let indented = l.hasPrefix(" ") || l.hasPrefix("\t")
        if !listItem(l) { return [] }
        let t = l.trimmingCharacters(in: .whitespaces)
        if !indented {
            if !lead.isEmpty, !keep(&out, lead, cs) { return [] }
            if itemText(t) == t || !(l.first?.isASCII == true && l.first?.isNumber == true) { return [] }
            lead = itemText(t); cs = []
        } else {
            if lead.isEmpty { return [] }
            cs.append(unmark(itemText(t)).trimmingCharacters(in: .whitespaces))
        }
    }
    if lead.isEmpty || !keep(&out, lead, cs) { return [] }
    return out
}

private func keep(_ out: inout [Asked], _ lead: String, _ cs: [String]) -> Bool {
    let q = asked(lead)
    if q.isEmpty || cs.count < 2 || cs.count > choicesMax { return false }
    if cs.contains(where: { $0.isEmpty || $0.utf8.count > choiceMax }) { return false }
    out.append(Asked(lead: unmark(lead), question: q, choices: cs))
    return true
}

/// The person's one message answering several questions (`answers_text`): a line each, in order.
public func answersText(_ qs: [Asked], _ picks: [String]) -> String {
    qs.enumerated().map { i, q in "\(i + 1). \(stripEnd(q.question, ["?", "？", "؟", " "])): \(i < picks.count ? picks[i] : "")" }.joined(separator: "\n")
}

/// The picks a message of the person's made of questions `qs` (`picks_of`); none unless every line is one.
public func picksOf(_ qs: [Asked], _ said: String) -> [Int] {
    let lines = said.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n")
    guard lines.count == qs.count else { return [] }
    var out: [Int] = []
    for (i, q) in qs.enumerated() {
        let l = lines[i].trimmingCharacters(in: .whitespaces)
        guard let n = q.choices.firstIndex(where: { l.hasSuffix(": \($0)") }) else { return [] }
        out.append(n)
    }
    return out
}

private func ending(_ text: String) -> String {
    guard text.utf8.count > endingMax else { return text }
    let tail = String(decoding: Array(text.utf8).suffix(endingMax), as: UTF8.self)
    guard let nl = tail.firstIndex(of: "\n") else { return tail }
    return String(tail[nl...])
}

/// The reply's blocks, blank lines apart, trimmed; none when it ends in a code block.
func asksBlocks(_ text: String) -> [String] {
    var out: [String] = [], cur = ""
    var fenced = false, lastFenced = false
    for raw in text.components(separatedBy: "\n") {
        var line = raw
        while let l = line.last, l.isWhitespace { line.removeLast() }
        let lead = line.drop { $0 == " " || $0 == "\t" }
        if lead.hasPrefix("```") || lead.hasPrefix("~~~") {
            fenced.toggle(); lastFenced = true
            if !cur.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { out.append(cur.trimmingCharacters(in: .whitespacesAndNewlines)) }
            cur = ""
            continue
        }
        if fenced { continue }
        if line.trimmingCharacters(in: .whitespaces).isEmpty {
            if !cur.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { out.append(cur.trimmingCharacters(in: .whitespacesAndNewlines)) }
            cur = ""
            continue
        }
        lastFenced = false
        cur = cur.isEmpty ? line : cur + "\n" + line
    }
    if !cur.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { out.append(cur.trimmingCharacters(in: .whitespacesAndNewlines)) }
    return fenced || lastFenced ? [] : out
}

private let closing = [")", "\"", "'", "”", "»", "*", "_", " "]

private func asked(_ b: String) -> String {
    let t = b.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !t.isEmpty else { return "" }
    let lines = t.components(separatedBy: "\n")
    let line = lines[lines.count - 1]
    if t.hasPrefix("#") || t.hasPrefix(">") || t.hasPrefix("|") || listItem(line) { return "" }
    // A question mark inside code is the code's.
    if stripEnd(line, closing).hasSuffix("`") { return "" }
    let end = stripEnd(unmark(line), closing)
    guard end.hasSuffix("?") || end.hasSuffix("？") || end.hasSuffix("؟") else { return "" }
    // An address's query is not a question.
    if end.split(separator: " ").last?.contains("://") == true { return "" }
    let q = lastSentence(end)
    if closer(q) { return "" }
    if q.utf8.count > questionMax { return String(decoding: Array(q.utf8).prefix(questionMax - 1), as: UTF8.self).trimmingCharacters(in: CharacterSet(charactersIn: "\u{FFFD}")) + "…" }
    return q
}

private func lastSentence(_ t: String) -> String {
    let body = String(t.dropLast())
    var at = body.startIndex
    for sep in [". ", "! ", "? ", "。", "！", "？"] {
        guard let r = body.range(of: sep, options: .backwards) else { continue }
        if r.upperBound > at && r.upperBound < body.endIndex { at = r.upperBound }
    }
    return String(t[at...]).trimmingCharacters(in: .whitespaces)
}

private func closer(_ q: String) -> Bool {
    let l = q.lowercased()
    return ["let me know", "feel free", "anything else", "any other questions", "any questions", "what else can i", "how else can i", "something else i can", "need anything else", "hope this helps", "make sense?", "does that help", "does this help", "sound good?", "sounds good?", "happy to help"].contains { l.contains($0) }
}

private func choices(_ b: String) -> [String] {
    let items = listItems(b)
    if items.count < 2 || items.count > choicesMax { return [] }
    if items.contains(where: { $0.isEmpty || $0.utf8.count > choiceMax }) { return [] }
    return items
}

private func listItems(_ b: String) -> [String] {
    var out: [String] = []
    for (i, raw) in b.components(separatedBy: "\n").enumerated() {
        let l = raw.trimmingCharacters(in: .whitespaces)
        if listItem(l) { out.append(unmark(itemText(l)).trimmingCharacters(in: .whitespaces)) } else if i > 0 { return [] }
    }
    return out
}

private func listItem(_ l: String) -> Bool { let t = l.trimmingCharacters(in: .whitespaces); return itemText(t) != t }

private func itemText(_ l: String) -> String {
    for m in ["- [ ] ", "- ", "* ", "+ ", "• "] where l.hasPrefix(m) { return String(l.dropFirst(m.count)) }
    let b = Array(l.utf8)
    var k = 0
    while k < b.count && k < 3 && b[k] >= 48 && b[k] <= 57 { k += 1 }
    if k == 0 && b.count > 2 && ((b[0] >= 97 && b[0] <= 104) || (b[0] >= 65 && b[0] <= 72)) { k = 1 }
    if k > 0 && k + 1 < b.count && (b[k] == 46 || b[k] == 41) && b[k + 1] == 32 { return String(decoding: b[(k + 2)...], as: UTF8.self) }
    return l
}

private func either(_ q: String) -> [String] {
    let body = stripEnd(q, ["?", "？", " "])
    if let r = body.range(of: ", or ") {
        let a = String(body[..<r.lowerBound]), b = String(body[r.upperBound...])
        if a.split(separator: " ").count <= 6 && b.split(separator: " ").count <= 6 && !b.contains(" or ") { return [upperFirst(a), upperFirst(b)] }
        return []
    }
    var at: String.Index?
    for sep in [": ", ", ", " — ", " - "] {
        guard let r = body.range(of: sep, options: .backwards) else { continue }
        if at == nil || r.upperBound > at! { at = r.upperBound }
    }
    guard let from = at else { return [] }
    let parts = body[from...].components(separatedBy: " or ")
    guard parts.count == 2 else { return [] }
    var a = parts[0].trimmingCharacters(in: .whitespaces)
    if a.hasPrefix("(") { a.removeFirst() }
    let b = stripEnd(parts[1].trimmingCharacters(in: .whitespaces), [")"])
    if a.isEmpty || b.isEmpty || a.split(separator: " ").count > 4 || b.split(separator: " ").count > 4 { return [] }
    return [upperFirst(a), upperFirst(b)]
}

private func upperFirst(_ s: String) -> String {
    guard let f = s.first, f.isASCII, f.isLowercase else { return s }
    return f.uppercased() + s.dropFirst()
}

func unmark(_ s: String) -> String {
    var out = s.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "__", with: "").replacingOccurrences(of: "`", with: "")
    // A link reads as its words.
    while let k = out.range(of: "]("), let open = out[..<k.lowerBound].lastIndex(of: "["), let close = out[k.lowerBound...].firstIndex(of: ")") {
        out = String(out[..<open]) + String(out[out.index(after: open)..<k.lowerBound]) + String(out[out.index(after: close)...])
    }
    return out.trimmingCharacters(in: .whitespacesAndNewlines)
}

private func stripEnd(_ s: String, _ ends: [String]) -> String {
    var out = s
    while let e = ends.first(where: { out.hasSuffix($0) }) { out = String(out.dropLast(e.count)) }
    return out
}

/// What the end of a reply asks, as the transcript shows it: the reply's Markdown without the
/// lists its choices are (they become buttons in its place), and the question.
public struct Asking: Equatable, Sendable {
    /// The reply's text without the choices' lists, or without the several questions.
    public var body: String
    /// One question's choices (none: a question with nothing to pick, which the composer answers).
    public var choices: [String]
    /// Several questions, one at a time.
    public var several: [Asked]
}

/// What reply `text` asks, for a reply the chat waits on (`Chat.asking` on the Mac: the last
/// turn's final reply, the turn neither failed nor stopped); nil when it asks nothing to pick.
public func askingOf(_ text: String) -> Asking? {
    let (several, taken) = severalAt(text)
    if !several.isEmpty { return Asking(body: dropBlocks(text, taken, keep: nil), choices: [], several: several) }
    let cs = choicesOf(text)
    if cs.isEmpty { return nil }
    let blocks = asksBlocks(ending(text))
    // The list is the last block (under its question), or the one before a short question line.
    if choices(blocks[blocks.count - 1]) == cs { return Asking(body: dropBlocks(text, 1, keep: listLead(blocks[blocks.count - 1])), choices: cs, several: []) }
    if blocks.count >= 2, choices(blocks[blocks.count - 2]) == cs {
        let q = blocks[blocks.count - 1]
        return Asking(body: dropBlocks(text, 2, keep: nil) + "\n\n" + q, choices: cs, several: [])
    }
    return Asking(body: text, choices: cs, several: [])
}

/// The question line a list block starts with, kept when its items go.
private func listLead(_ b: String) -> String? {
    let first = b.components(separatedBy: "\n")[0]
    return listItem(first) ? nil : first
}

/// `text` without its last `n` blocks (as `asksBlocks` reads them), `keep` put back in their place.
private func dropBlocks(_ text: String, _ n: Int, keep: String?) -> String {
    var lines = text.components(separatedBy: "\n")
    var left = n
    while left > 0, !lines.isEmpty {
        while let l = lines.last, l.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
        while let l = lines.last, !l.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
        left -= 1
    }
    while let l = lines.last, l.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
    var out = lines.joined(separator: "\n")
    if let k = keep { out += (out.isEmpty ? "" : "\n\n") + k }
    return out
}

extension Chat {
    /// The question the last turn's final reply ends asking (server/chat.blood's `Chat.asking`),
    /// read from its items as its turn ends: none for a turn that failed or was stopped. The
    /// server's own reading comes in each `list` record (`asksAs`), so a chat not opened has it too.
    func endsAsking() -> String {
        for it in items.reversed() {
            if it.kind == .error || (it.kind == .notice && it.text.hasPrefix("Stopped")) || it.kind == .user || it.kind == .wake { return "" }
            if it.kind == .assistant && !it.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return questionOf(it.text) }
        }
        return ""
    }

    /// The reply the chat waits on the person for, with what it asks to pick: the last turn's
    /// final reply, when the chat asks (`asksAs`, the one reading of whether it does) and the
    /// question comes with something to pick; nil while the chat works.
    public var asking: (id: Int, ask: Asking)? {
        guard !busy, whole, !asksAs.isEmpty else { return nil }
        for it in items.reversed() {
            if it.kind == .error || (it.kind == .notice && it.text.hasPrefix("Stopped")) || it.kind == .user || it.kind == .wake { return nil }
            if it.kind == .assistant && !it.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return askingOf(it.text).map { (it.id, $0) } }
        }
        return nil
    }
}

/// The choice of a question the person's next message answered with, word for word (`chosen_of`).
public func chosenOf(_ reply: String, said: String) -> Int? {
    if said.utf8.count > choiceMax * 4 || questionOf(reply).isEmpty { return nil }
    let s = said.trimmingCharacters(in: .whitespacesAndNewlines)
    return choicesOf(reply).firstIndex(of: s)
}

/// A question the person answered, read back from the transcript, never kept: the choices it
/// offered and which of them was picked.
public struct Answered: Equatable, Sendable {
    public var choices: [String]
    public var pick: Int
    public init(choices: [String], pick: Int) { self.choices = choices; self.pick = pick }
}

extension Chat {
    /// The choice of item `i`'s question that the person's next message answered with, word for
    /// word (`chosen_of` in app.blood): none when another reply came between.
    public func chosen(_ i: Int) -> Int? {
        guard i >= 0, i < items.count else { return nil }
        var k = i + 1
        while k < items.count && items[k].kind != .user {
            if items[k].kind == .assistant && !items[k].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
            k += 1
        }
        guard k < items.count else { return nil }
        return chosenOf(items[i].text, said: items[k].text)
    }

    /// What reply `i`'s questions were answered with (`chosen_parts` in app.blood): its one
    /// question's pick, or one for each of several, parsed back from the one message that
    /// answered them all (`picksOf`); none when it was not answered with its choices.
    public func answered(_ i: Int) -> [Answered] {
        guard i >= 0, i < items.count, items[i].kind == .assistant else { return [] }
        let text = items[i].text
        if let n = chosen(i) { return [Answered(choices: choicesOf(text), pick: n)] }
        let qs = questionsOf(text)
        guard qs.count >= 2 else { return [] }
        var k = i + 1
        while k < items.count && items[k].kind != .user { k += 1 }
        guard k < items.count else { return [] }
        let picks = picksOf(qs, items[k].text)
        guard picks.count == qs.count else { return [] }
        return zip(qs, picks).map { Answered(choices: $0.choices, pick: $1) }
    }
}

/// The item of a list that was picked, when the list is a question's choices (its items read as
/// `choicesOf` reads them): the one the transcript draws with a check in place of its marker.
public func tick(_ items: [ListItem], _ answered: [Answered]) -> Int? {
    guard !answered.isEmpty else { return nil }
    let said = items.map { item -> String in
        guard case let .paragraph(t)? = item.blocks.first else { return "" }
        return unmark(t).trimmingCharacters(in: .whitespaces)
    }
    return answered.first { $0.choices == said && $0.pick < said.count }?.pick
}
