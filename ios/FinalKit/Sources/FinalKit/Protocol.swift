import Foundation

// The server's line protocol, as server/server.blood and server/chat.blood write it. A window sends lines such as
// "send\t<id>\t<cwd>\t<json text>\t<json image>…" and gets back "<chat id>\t<record>": a kind, a tab,
// then one or more JSON strings each after a tab ("claude" records carry a raw stream-json line).

/// One record: a kind, a tab, then the JSON string of `text`.
public func record(_ kind: String, _ text: String) -> String { kind + "\t" + jsonString(text) }

/// A record with several JSON strings, each after a tab. JSON escapes tabs, so they split back.
public func records(_ kind: String, _ parts: [String]) -> String {
    var out = kind
    for p in parts { out += "\t" + jsonString(p) }
    return out
}

/// The JSON strings of `line`, one per tab-separated field, or none when one is broken.
public func decodeAll(_ line: Substring) -> [String] {
    var out: [String] = []
    for f in line.split(separator: "\t", omittingEmptySubsequences: false) {
        guard let s = decodeJSONString(f) else { return [] }
        out.append(s)
    }
    return out
}

public func decodeAll(_ line: String) -> [String] { decodeAll(line[...]) }

/// `line` cut at its first `n - 1` tabs; the last field keeps any further tabs.
public func fields(_ line: String, _ n: Int) -> [String] {
    var out: [String] = []
    var rest = line[...]
    while out.count + 1 < n, let tab = rest.firstIndex(of: "\t") {
        out.append(String(rest[..<tab]))
        rest = rest[rest.index(after: tab)...]
    }
    out.append(String(rest))
    return out
}

/// Whether a record is the chat doing something (a message, a reply, an end).
public func lively(_ rec: String) -> Bool {
    rec.hasPrefix("user\t") || rec.hasPrefix("queued\t") || rec.hasPrefix("claude\t") || rec.hasPrefix("fail\t") || rec.hasPrefix("stopped\t")
}

/// `s` as a JSON string literal.
public func jsonString(_ s: String) -> String {
    var out = "\""
    out.reserveCapacity(s.utf8.count + 2)
    for u in s.unicodeScalars {
        switch u {
        case "\"": out += "\\\""
        case "\\": out += "\\\\"
        case "\n": out += "\\n"
        case "\r": out += "\\r"
        case "\t": out += "\\t"
        case "\u{08}": out += "\\b"
        case "\u{0C}": out += "\\f"
        default:
            if u.value < 0x20 { out += String(format: "\\u%04x", u.value) } else { out.unicodeScalars.append(u) }
        }
    }
    out += "\""
    return out
}

/// The string a JSON string literal holds, or nil when `text` is not one.
public func decodeJSONString(_ text: Substring) -> String? {
    let b = Array(text.utf8)
    guard b.count >= 2, b.first == 0x22, b.last == 0x22 else { return nil }
    var out: [UInt8] = []
    out.reserveCapacity(b.count)
    var i = 1
    let end = b.count - 1
    func hex(_ at: Int) -> UInt32? {
        guard at + 4 <= end else { return nil }
        var v: UInt32 = 0
        for k in at..<at + 4 {
            let c = b[k]
            let d: UInt32
            switch c {
            case 0x30...0x39: d = UInt32(c - 0x30)
            case 0x41...0x46: d = UInt32(c - 0x41 + 10)
            case 0x61...0x66: d = UInt32(c - 0x61 + 10)
            default: return nil
            }
            v = v * 16 + d
        }
        return v
    }
    while i < end {
        let c = b[i]
        if c == 0x22 { return nil }
        if c != 0x5C { out.append(c); i += 1; continue }
        guard i + 1 < end else { return nil }
        let e = b[i + 1]
        i += 2
        switch e {
        case 0x22: out.append(0x22)
        case 0x5C: out.append(0x5C)
        case 0x2F: out.append(0x2F)
        case 0x62: out.append(0x08)
        case 0x66: out.append(0x0C)
        case 0x6E: out.append(0x0A)
        case 0x72: out.append(0x0D)
        case 0x74: out.append(0x09)
        case 0x75:
            guard var v = hex(i) else { return nil }
            i += 4
            if v >= 0xD800, v < 0xDC00, i + 6 <= end, b[i] == 0x5C, b[i + 1] == 0x75, let lo = hex(i + 2), lo >= 0xDC00, lo < 0xE000 {
                v = 0x10000 + ((v - 0xD800) << 10) + (lo - 0xDC00)
                i += 6
            }
            let scalar = Unicode.Scalar(v) ?? "\u{FFFD}"
            out.append(contentsOf: Array(String(Character(scalar)).utf8))
        default: return nil
        }
    }
    return String(decoding: out, as: UTF8.self)
}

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
