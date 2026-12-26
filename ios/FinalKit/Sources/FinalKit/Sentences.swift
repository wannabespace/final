import Foundation

// Streamed text comes in a sentence at a time, never a character at a time (lib/sentences.blood):
// what a stream holds is cut where its whole sentences end, and its unfinished tail waits until
// it is whole, the stream ends or pauses, or it runs long. Offsets are UTF-8 bytes, as the Mac's.

/// How long a stream holds still before its unfinished tail shows anyway, at a word (`QUIET`).
public let sentenceQuiet = 0.4
/// How long an unfinished sentence grows before it shows, a step of this many bytes at a time (`TAIL_MOST`).
public let tailMost = 160
/// How long the whole sentences of a paragraph being written run before they show ahead of it (`PARA_EARLY`).
public let paraEarly = 160

private func scalar(_ b: [UInt8], _ i: Int) -> (UInt32, Int) {
    let c = b[i]
    let n = c < 0x80 ? 1 : c < 0xE0 ? 2 : c < 0xF0 ? 3 : 4
    guard i + n <= b.count else { return (UInt32(c), 1) }
    var v = n == 1 ? UInt32(c) : n == 2 ? UInt32(c & 0x1F) : n == 3 ? UInt32(c & 0x0F) : UInt32(c & 0x07)
    for k in 1..<n { v = v << 6 | UInt32(b[i + k] & 0x3F) }
    return (v, n)
}

private func closers(_ b: [UInt8], _ at: Int) -> Int {
    var j = at
    while j < b.count {
        let (c, n) = scalar(b, j)
        guard [0x22, 0x27, 0x29, 0x5D, 0x2A, 0x5F, 0x60, 0x201D, 0x2019, 0xBB].contains(c) else { break }
        j += n
    }
    return j
}

private func afterSpaces(_ b: [UInt8], _ at: Int) -> Int {
    var k = at
    while k < b.count, b[k] == 0x20 || b[k] == 0x09 { k += 1 }
    return k
}

private func smallLetter(_ b: [UInt8], _ at: Int) -> Bool {
    let c = scalar(b, at).0
    return (0x61...0x7A).contains(c) || ((0xDF...0xFF).contains(c) && c != 0xF7) || (0x3B1...0x3C9).contains(c) || (0x430...0x45F).contains(c)
}

private func dottedWord(_ b: [UInt8], _ at: Int) -> Bool {
    var k = at, dots = 0, run = 0
    while k > 0, b[k - 1] != 0x20, b[k - 1] != 0x0A, b[k - 1] != 0x28 {
        k -= 1
        if b[k] == 0x2E {
            if run == 0 || run > 2 { return false }
            dots += 1
            run = 0
        } else { run += 1 }
    }
    return dots > 0 && run > 0 && run <= 2
}

/// Where the whole sentences of `text` end (`sentences_end`): after a line's newline, or after an
/// end mark (with what closes after it) once a space and the next sentence's first character,
/// not a small letter, follow; 。！？ end one before any character. "e.g.", "app.toml", "1.5" end none.
public func sentencesEnd(_ text: String) -> Int { sentencesEnd(Array(text.utf8)) }

func sentencesEnd(_ b: [UInt8]) -> Int {
    var end = 0, i = 0
    let n = b.count
    func mark(_ j: Int) -> Bool { b[j] == 0x2E || b[j] == 0x21 || b[j] == 0x3F || scalar(b, j).0 == 0x2026 }
    while i < n {
        if b[i] == 0x0A { end = i + 1; i += 1; continue }
        let (c, len) = scalar(b, i)
        if c == 0x3002 || c == 0xFF01 || c == 0xFF1F {
            let j = closers(b, i + len)
            if j < n { end = afterSpaces(b, j) }
            i += len
            continue
        }
        guard mark(i) else { i += len; continue }
        var j = i
        while j < n, mark(j) { j += scalar(b, j).1 }
        j = closers(b, j)
        if j < n, b[j] == 0x20 || b[j] == 0x09 {
            let k = afterSpaces(b, j)
            if k < n, b[k] != 0x0A, !smallLetter(b, k), !(b[i] == 0x2E && dottedWord(b, i)) { end = k }
        }
        i = j
    }
    return end
}

/// Where the last whole word of `text` before `at` ends (`last_word_end`).
func wordEnd(_ b: [UInt8], _ at: Int) -> Int {
    if at >= b.count, at == 0 || b[b.count - 1] == 0x20 || b[b.count - 1] == 0x0A { return b.count }
    if at < b.count, b[at] == 0x20 || b[at] == 0x0A { return at }
    var k = min(at, b.count)
    while k > 0 {
        k -= 1
        if b[k] == 0x20 || b[k] == 0x0A { return k + 1 }
    }
    return 0
}

/// How much of `text`, a stream still being written, shows (`released`): its whole sentences; once
/// `quiet`, all of it to its last whole word; a sentence past `tailMost` a step at a time, at a word.
public func released(_ text: String, quiet: Bool) -> Int {
    let b = Array(text.utf8), se = sentencesEnd(b), n = b.count
    if quiet { return max(se, wordEnd(b, n)) }
    if n - se <= tailMost { return se }
    return max(se, wordEnd(b, se + (n - se) / tailMost * tailMost))
}

/// What of a reply being written its blocks are drawn from (`early_cut`): all of it, but a last
/// paragraph of prose whose whole sentences run past `paraEarly` only to where they end (a line
/// ended is whole too, its newline left out).
public func earlyCut(_ text: String) -> Int {
    let b = Array(text.utf8), n = b.count
    var start = n
    while start > 0, !(start >= 2 && b[start - 1] == 0x0A && b[start - 2] == 0x0A) { start -= 1 }
    let para = Array(b[start..<n])
    let s = String(decoding: para, as: UTF8.self)
    // A paragraph of prose closed by a blank line is whole, before the next block starts: with
    // nothing after it yet, or the first line of a block that is no prose (an item, a heading, a fence).
    if s.allSatisfy(\.isWhitespace) || (!para.contains(0x0A) && !prosePara(s)) {
        var body = Array(b[0..<start])
        while let l = body.last, l == 0x0A || l == 0x20 || l == 0x09 { body.removeLast() }
        var at = body.count
        while at > 0, !(at >= 2 && body[at - 1] == 0x0A && body[at - 2] == 0x0A) { at -= 1 }
        let text = String(decoding: body, as: UTF8.self)
        let fences = text.split(separator: "\n").filter { $0.drop(while: { $0 == " " }).hasPrefix("```") }.count
        return start >= 2 && fences % 2 == 0 && prosePara(String(decoding: body[at...], as: UTF8.self)) ? body.count : n
    }
    if !prosePara(s) { return n }
    let se = sentencesEnd(para)
    if se < paraEarly { return n }
    if se < para.count { return start + se }
    return para.last == 0x0A ? start + para.count - 1 : n
}

/// Whether `s` is a paragraph of prose: no fence, no indented code, and every line prose.
private func prosePara(_ s: String) -> Bool {
    if s.allSatisfy(\.isWhitespace) || s.contains("```") || s.contains("~~~") || s.hasPrefix("    ") || s.hasPrefix("\t") { return false }
    return s.split(separator: "\n", omittingEmptySubsequences: false).allSatisfy(proseLine)
}

/// Whether a paragraph's `line` reads as prose, not the start of an item, a row, a quote, a heading or a picture.
private func proseLine(_ line: Substring) -> Bool {
    guard let first = line.drop(while: { $0 == " " || $0 == "\t" }).first else { return true }
    return !("#-*+>|!".contains(first) || ("0"..."9").contains(first))
}

/// `text` to byte `k`.
public func cutText(_ text: String, _ k: Int) -> String {
    let b = Array(text.utf8)
    return k >= b.count ? text : String(decoding: b[0..<max(0, k)], as: UTF8.self)
}
