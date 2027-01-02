import Foundation

/// A picture a reply names (`Pic` in lib/markdown.blood): where its Markdown points and its alt text.
public struct Pic: Equatable, Sendable, Hashable {
    public var dest: String
    public var alt: String
    public init(dest: String, alt: String = "") { self.dest = dest; self.alt = alt }
}

/// An image: its alt text, and where it points, in angle brackets (which hold spaces) or bare (whose
/// round brackets pair up).
private let onePicture = #"!\[([^\]]*)\]\(\s*(?:<([^<>\n]+)>|([^<()\s](?:[^()\s]|\([^()\s]*\))*))(?:\s+"[^"]*")?\s*\)"#

/// The pictures of a paragraph that holds nothing but images and the blanks between them, as
/// lib/markdown.blood makes it an Image block (pictured); nil for any other paragraph.
public func picturesOnly(_ text: String) -> [Pic]? {
    guard text.contains("![") else { return nil }
    let one = onePicture
    guard let whole = try? NSRegularExpression(pattern: #"^\s*(?:"# + one + #"\s*)+$"#),
          whole.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil,
          let each = try? NSRegularExpression(pattern: one) else { return nil }
    let ns = text as NSString
    return each.matches(in: text, range: NSRange(location: 0, length: ns.length)).map {
        Pic(dest: ns.substring(with: $0.range(at: $0.range(at: 2).length > 0 ? 2 : 3)), alt: ns.substring(with: $0.range(at: 1)))
    }
}

/// The pictures reply text names as image blocks, quotes' and lists' too (named_pictures).
public func namedPictures(_ text: String) -> [Pic] {
    guard text.contains("![") else { return [] }
    func walk(_ bs: [Block]) -> [Pic] {
        bs.flatMap { b -> [Pic] in
            switch b {
            case let .image(p): return p
            case let .quote(inner): return walk(inner)
            case let .list(_, _, items): return items.flatMap { walk($0.blocks) }
            default: return []
            }
        }
    }
    return walk(parseMarkdown(text))
}

/// Whether the app looks for the file a Markdown image's dest names, rather than read it as a
/// link: a path (absolute, from ~, or from the chat's folder) or a file:// URL; never a web
/// address or anything else with a scheme (names_file).
public func namesFile(_ dest: String) -> Bool {
    let d = dest.trimmingCharacters(in: .whitespaces)
    if d.isEmpty || d.hasPrefix("#") || d.hasPrefix("//") { return false }
    if d.hasPrefix("file://") { return true }
    guard let colon = d.firstIndex(of: ":") else { return true }
    // A colon after the first slash is part of a path, not a scheme's.
    return colon > (d.firstIndex(of: "/") ?? d.endIndex)
}

/// The path on the chat's machine of the file dest names for a chat working in cwd (~ there
/// as /~, for Script.file to read), or "" for what names no file (picture_at: the phone's
/// chats are all another machine's).
public func pictureAt(_ dest: String, cwd: String) -> String {
    guard namesFile(dest) else { return "" }
    var d = dest.trimmingCharacters(in: .whitespaces)
    if d.hasPrefix("file://") {
        d = unescapeURL(String(d.dropFirst(7)))
        if d.hasPrefix("localhost/") { d = String(d.dropFirst(9)) }
        if !d.hasPrefix("/") { return "" }
    }
    if d.hasPrefix("/") { return d }
    if d == "~" || d.hasPrefix("~/") { return "/" + d }
    let rest = d.hasPrefix("./") ? String(d.dropFirst(2)) : d
    // A subagent's on another machine is written as an address (`path_there`).
    let cwd = Remote(address: cwd)?.path ?? cwd
    return (cwd.hasSuffix("/") ? String(cwd.dropLast()) : cwd) + "/" + rest
}

/// s with its %XX escapes read back (`std.enc.push_percent_decode_lossy` in files/reply_files.blood's `picture_at`).
public func unescapeURL(_ s: String) -> String {
    let b = Array(s.utf8)
    var out: [UInt8] = []
    var i = 0
    func hex(_ c: UInt8) -> UInt8? {
        switch c {
        case 48...57: c - 48
        case 97...102: c - 87
        case 65...70: c - 55
        default: nil
        }
    }
    while i < b.count {
        if b[i] == 37, i + 2 < b.count, let hi = hex(b[i + 1]), let lo = hex(b[i + 2]) { out.append(hi * 16 + lo); i += 3; continue }
        out.append(b[i]); i += 1
    }
    return String(decoding: out, as: UTF8.self)
}

/// The largest picture shown (PICTURE_MOST).
public let pictureMost = 33_554_432

/// What is held in memory, at most `most` of them, the one used longest ago going first.
public struct Recent<V> {
    public let most: Int
    private var order: [String] = []
    private var held: [String: V] = [:]
    public init(most: Int) { self.most = most }
    public var count: Int { held.count }

    public mutating func get(_ key: String) -> V? {
        guard let v = held[key] else { return nil }
        order.removeAll { $0 == key }
        order.append(key)
        return v
    }

    public mutating func put(_ key: String, _ v: V) {
        if held[key] == nil { order.append(key) }
        held[key] = v
        while order.count > most { held[order.removeFirst()] = nil }
    }
}

/// `text` with the tag of its `k`-th picture, `[Image k]`, numbered `to[k - 1]`, or taken out where that is 0, a space
/// after it too where one is before (`retold` in server/chats/images.blood). One past `to` is only words.
public func retold(_ text: String, _ to: [Int]) -> String {
    let parts = text.components(separatedBy: "[Image ")
    var out = parts[0]
    for p in parts.dropFirst() {
        guard let end = p.firstIndex(of: "]"), let k = Int(p[..<end]), k > 0, k <= to.count else { out += "[Image " + p; continue }
        var rest = p[p.index(after: end)...]
        if to[k - 1] > 0 { out += "[Image \(to[k - 1])]" }
        else if rest.first == " ", out.last.map({ $0 == " " || $0 == "\n" }) ?? true { rest = rest.dropFirst() }
        out += rest
    }
    return out
}

/// `text` without the tags of the `n` pictures sent with it, for where they do not go along.
public func untagged(_ text: String, _ n: Int) -> String { retold(text, Array(repeating: 0, count: n)) }

extension Kept.Draft {
    /// Takes in the pictures at `paths` and gives their tags to put between `before` and `after`, each a word of its own.
    public mutating func attach(_ paths: [String], before: String, after: String) -> String {
        let tags = paths.indices.map { "[Image \(images.count + $0 + 1)]" }.joined(separator: " ")
        images += paths
        return (before.last.map { !$0.isWhitespace } ?? false ? " " : "") + tags + (after.first?.isWhitespace ?? false ? "" : " ")
    }

    /// Takes out picture `k` with its tag, the later ones numbered down.
    public mutating func detach(_ k: Int) {
        text = retold(text, images.indices.map { $0 < k ? $0 + 1 : $0 == k ? 0 : $0 })
        images.remove(at: k)
    }

    /// The draft once message `q` is taken back into it, ahead of what is there, each tag numbered as its picture is now.
    public func behind(_ q: Item) -> Kept.Draft {
        let mine = retold(text, images.indices.map { q.images.count + $0 + 1 })
        return Kept.Draft(text: mine.isEmpty ? q.text : q.text + "\n\n" + mine, images: q.images + images, pastes: pastes)
    }
}
