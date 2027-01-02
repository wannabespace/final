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

/// How a question's card stands (`AskState` in kit/ask.blood): live while the chat waits on it
/// and its choices take a tap; kept, drawn as live and taking nothing, while the chat waits on it
/// but cannot be answered yet; settled, its record once the chat went on.
public enum AskState: Sendable { case live, kept, settled }

/// One question of a card (`AskPage`): its words, its choices, and the one picked.
public struct AskPage: Equatable, Sendable {
    public var question: String
    public var choices: [String]
    public var picked: Int? = nil
}

/// The card a reply ends on (`App.asking` in chat/questions.blood): the reply's Markdown left as prose
/// above it (without the choices' lists and the question's sentence, which the card says), its
/// pages, and how it stands.
public struct Asking: Equatable, Sendable {
    /// The reply's text without what the card holds.
    public var prose: String
    /// One page for one question, one each for several.
    public var pages: [AskPage]
    /// The several questions, sent at the last pick as one message (`answersText`); none for one.
    public var several: [Asked]
    public var state: AskState = .live
}

/// What reply `text` asks with answers to pick from, as its card: nil when it asks nothing to pick.
public func askingOf(_ text: String) -> Asking? {
    let (several, taken) = severalAt(text)
    if !several.isEmpty { return Asking(prose: dropBlocks(text, taken, keep: nil), pages: several.map { AskPage(question: $0.lead, choices: $0.choices) }, several: several) }
    let q = questionOf(text), cs = choicesOf(text)
    if cs.isEmpty { return nil }
    let blocks = asksBlocks(ending(text))
    // The list is the last block (under its question line, kept when its items go), or the one
    // before a short question line.
    var prose = text
    let lead = blocks[blocks.count - 1].components(separatedBy: "\n")[0]
    if choices(blocks[blocks.count - 1]) == cs { prose = dropBlocks(text, 1, keep: listItem(lead) ? nil : lead) }
    else if blocks.count >= 2, choices(blocks[blocks.count - 2]) == cs { prose = dropBlocks(text, 2, keep: nil) + "\n\n" + blocks[blocks.count - 1] }
    return Asking(prose: proseWithout(prose, q), pages: [AskPage(question: q, choices: cs)], several: [])
}

/// `text` with its last paragraph losing the question `q` it ends on (`App.asking`'s use of
/// `without_question`), that paragraph gone when nothing else is left of it.
private func proseWithout(_ text: String, _ q: String) -> String {
    var lines = text.components(separatedBy: "\n")
    while let l = lines.last, l.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
    var from = lines.count
    while from > 0, !lines[from - 1].trimmingCharacters(in: .whitespaces).isEmpty { from -= 1 }
    let last = lines[from...].joined(separator: "\n")
    guard case .paragraph? = parseMarkdown(last).last, parseMarkdown(last).count == 1 else { return text }
    var head = Array(lines[..<from])
    if let p = withoutQuestion(last, q) { return (head + [p]).joined(separator: "\n") }
    while let l = head.last, l.trimmingCharacters(in: .whitespaces).isEmpty { head.removeLast() }
    return head.joined(separator: "\n")
}

/// Paragraph `p` (its Markdown) without the question `q` it ends on, as the card's head says it
/// (`without_question` in chat/questions.blood): nil when nothing is left of it; as it is when it does not
/// end on those words. A mark the question opened inside the paragraph goes with it.
public func withoutQuestion(_ p: String, _ q: String) -> String? {
    let t = p.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !q.isEmpty else { return t }
    var at = t.endIndex
    var found: String.Index?
    // The shortest end of it that reads as the question, its marks aside.
    while at > t.startIndex {
        at = t.index(before: at)
        let u = stripEnd(unmark(String(t[at...])), closing)
        if u == q { found = at; break }
        if u.count > q.count + 2 { break }
    }
    guard let cut = found else { return t }
    var head = String(t[..<cut]).trimmingCharacters(in: .whitespacesAndNewlines)
    for m in ["**", "__", "`", "*", "_"] where head.hasSuffix(m) && head.components(separatedBy: m).count % 2 == 0 {
        head = String(head.dropLast(m.count)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    return head.isEmpty ? nil : head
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
    /// The last turn's final reply: none for a turn that failed or was stopped.
    private var finalReply: Item? {
        for it in items.reversed() {
            if it.kind == .error || (it.kind == .notice && it.text.hasPrefix("Stopped")) || it.kind == .user || it.kind == .wake { return nil }
            if it.kind == .assistant && !it.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return it }
        }
        return nil
    }

    /// The question the last turn's final reply ends asking (server/chats/chat.blood's `Chat.asking`),
    /// read from its items as its turn ends. The server's own reading comes in each `list`
    /// record (`asksAs`), so a chat not opened has it too.
    func endsAsking() -> String { finalReply.map { questionOf($0.text) } ?? "" }

    /// Whether the running or last turn is one the server started (`Chat.woken`), not one the
    /// person's message began.
    public var woken: Bool {
        for it in items.reversed() {
            if it.kind == .user { return false }
            if it.kind == .wake { return true }
        }
        return false
    }

    /// The reply that asks the question the chat waits on (`Chat.asked_at`): the newest that asks
    /// it with no message of the person's after it, a turn the server started perhaps between.
    var askedReply: Item? {
        guard !asksAs.isEmpty else { return nil }
        for it in items.reversed() {
            if it.kind == .user { return nil }
            if it.kind == .assistant && questionOf(it.text) == asksAs { return it }
        }
        return nil
    }

    /// The reply the chat waits on the person for, with what it asks to pick: the reply that
    /// asks (`asksAs`, the one reading of whether it does), turns the server started since
    /// perhaps after it, when the question comes with something to pick; nil while the chat works.
    public var asking: (id: Int, ask: Asking)? {
        guard !busy, unsent.isEmpty, whole, let it = askedReply else { return nil }
        return askingOf(it.text).map { (it.id, $0) }
    }

    /// Whether item `i` is the reply its turn ends on (`final_reply` in chat/transcript.blood): no
    /// command nor other reply after it in its turn.
    func endsTurn(_ i: Int) -> Bool {
        var k = i + 1
        while k < items.count && !items[k].opens && items[k].kind != .carry {
            if items[k].kind == .tool || (items[k].kind == .assistant && !items[k].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) { return false }
            k += 1
        }
        return true
    }

    /// The card reply `i` ends on (`App.asking` in chat/questions.blood), for a turn's final reply that
    /// asks with answers to pick from: live while the chat waits on it (`asking`), kept while it
    /// waits and cannot be answered yet or its answer has just gone, settled once the chat went on, with what the person's
    /// next message picked (`chosen`, `picksOf`), read from the transcript and never kept.
    public func card(_ i: Int) -> Asking? {
        guard i >= 0, i < items.count, items[i].kind == .assistant, !(busy && !setsOut && i == items.count - 1), endsTurn(i), var a = askingOf(items[i].text) else { return nil }
        var k = i + 1
        while k < items.count && items[k].kind != .user { k += 1 }
        let waits = askedReply?.id == items[i].id
        a.state = asking?.id == items[i].id ? .live : waits ? .kept : .settled
        guard a.state == .settled else { return a }
        if a.several.isEmpty { a.pages[0].picked = chosen(i) }
        else if k < items.count { for (g, n) in picksOf(a.several, saidFrom(items[k].text)?.text ?? items[k].text).enumerated() { a.pages[g].picked = n } }
        return a
    }

    /// The choice of item `i`'s question that the person's next message answered with, word for
    /// word (`chosen_of` in chat/questions.blood): none when another reply of its turn came between;
    /// turns the server started between are no answer and hide none.
    public func chosen(_ i: Int) -> Int? {
        guard i >= 0, i < items.count else { return nil }
        var k = i + 1
        var woke = false
        while k < items.count && items[k].kind != .user {
            if items[k].kind == .wake || items[k].kind == .carry { woke = true }
            if !woke && items[k].kind == .assistant && !items[k].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
            k += 1
        }
        guard k < items.count else { return nil }
        return chosenOf(items[i].text, said: saidFrom(items[k].text)?.text ?? items[k].text)
    }
}

/// The choice of a question the person's next message answered with, word for word (`chosen_of`).
public func chosenOf(_ reply: String, said: String) -> Int? {
    if said.utf8.count > choiceMax * 4 || questionOf(reply).isEmpty { return nil }
    let s = said.trimmingCharacters(in: .whitespacesAndNewlines)
    return choicesOf(reply).firstIndex(of: s)
}
