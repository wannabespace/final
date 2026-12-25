import Foundation

// The server's line protocol, as server/server.blood and server/chat.blood write it. A window sends lines such as
// "send\t<id>\t<cwd>\t<json text>\t<json image>…" and gets back "<chat id>\t<record>": a kind, a tab,
// then one or more JSON strings each after a tab ("claude" records carry a raw stream-json line).

/// One record: a kind, a tab, then the JSON string of `text`.
public func record(_ kind: String, _ text: String) -> String { kind + "\t" + jsonString(text) }

/// A record with several JSON strings, each after a tab. JSON escapes tabs, so they split back.
public func records(_ kind: String, _ parts: [String]) -> String { kind + parts.map { "\t" + jsonString($0) }.joined() }

/// The JSON strings of `line`, one per tab-separated field, or none when one is broken.
public func decodeAll<S: StringProtocol>(_ line: S) -> [String] {
    let f = line.split(separator: "\t", omittingEmptySubsequences: false)
    let parts = f.compactMap(decodeJSONString)
    return parts.count == f.count ? parts : []
}

/// `line` cut at its first `n - 1` tabs; the last field keeps any further tabs.
public func fields(_ line: String, _ n: Int) -> [String] {
    line.split(separator: "\t", maxSplits: n - 1, omittingEmptySubsequences: false).map(String.init)
}

/// Whether a record is the chat doing something (a message, a reply, an end).
public func lively(_ rec: String) -> Bool {
    rec.hasPrefix("user\t") || rec.hasPrefix("wake\t") || rec.hasPrefix("queued\t") || rec.hasPrefix("claude\t") || rec.hasPrefix("fail\t") || rec.hasPrefix("stopped\t")
}

/// How many parts a `list` record has (server/chat.blood's `LIST_FIELDS`).
public let listFields = 26

/// Whether `text` holds `part`, ignoring ASCII case; other bytes compare as they are
/// (server/chat.blood's `contains_folded`).
public func containsFolded(_ text: String, _ part: String) -> Bool {
    if part.isEmpty { return true }
    func fold(_ s: String) -> [UInt8] { s.utf8.map { $0 >= 65 && $0 <= 90 ? $0 + 32 : $0 } }
    let t = fold(text), p = fold(part)
    guard p.count <= t.count else { return false }
    outer: for i in 0...(t.count - p.count) {
        for j in 0..<p.count where t[i + j] != p[j] { continue outer }
        return true
    }
    return false
}

/// The number a record's one JSON string holds, as `earlier` and `paged` send it (`first_number`).
public func firstNumber(_ rest: String) -> Int { Int(decodeAll(rest).first ?? "") ?? 0 }

/// `s` as a JSON string literal, slashes left as they are.
public func jsonString(_ s: String) -> String {
    let e = JSONEncoder()
    e.outputFormatting = .withoutEscapingSlashes
    return String(decoding: try! e.encode(s), as: UTF8.self)
}

/// The string a JSON string literal holds, or nil when `text` is not one.
public func decodeJSONString<S: StringProtocol>(_ text: S) -> String? { try? JSONDecoder().decode(String.self, from: Data(text.utf8)) }

/// Splits every complete line off `buffer`, keeping the unfinished tail.
public func takeLines(_ buffer: inout [UInt8]) -> [String] {
    var out: [String] = []
    var start = 0
    for i in 0..<buffer.count where buffer[i] == 10 {
        out.append(String(decoding: buffer[start..<i], as: UTF8.self))
        start = i + 1
    }
    if start > 0 { buffer.removeFirst(start) }
    return out
}
