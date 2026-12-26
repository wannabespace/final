import Foundation

/// A picture a reply names (`Pic` in lib/markdown.blood): where its Markdown points and its alt text.
public struct Pic: Equatable, Sendable, Hashable {
    public var dest: String
    public var alt: String
    public init(dest: String, alt: String = "") { self.dest = dest; self.alt = alt }
}

/// The pictures of a paragraph that holds nothing but images and the blanks between them, as
/// lib/markdown.blood makes it an Image block (pictured); nil for any other paragraph.
public func picturesOnly(_ text: String) -> [Pic]? {
    guard text.contains("![") else { return nil }
    let one = #"!\[([^\]]*)\]\(\s*<?([^)\s>]+)>?(?:\s+"[^"]*")?\s*\)"#
    guard let whole = try? NSRegularExpression(pattern: #"^\s*(?:"# + one + #"\s*)+$"#),
          whole.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil,
          let each = try? NSRegularExpression(pattern: one) else { return nil }
    let ns = text as NSString
    return each.matches(in: text, range: NSRange(location: 0, length: ns.length)).map {
        Pic(dest: ns.substring(with: $0.range(at: 2)), alt: ns.substring(with: $0.range(at: 1)))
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
/// as /~, for Script.picture to read), or "" for what names no file (picture_at: the phone's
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
    return (cwd.hasSuffix("/") ? String(cwd.dropLast()) : cwd) + "/" + rest
}

/// s with its %XX escapes read back (`std.enc.push_percent_decode_lossy` in shown.blood's `picture_at`).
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

/// What Script.picture printed (Fetched).
public enum Fetched: Equatable, Sendable { case gone, dir(Int), big(Int), bytes(Data), head(Int, Data), failed(String) }

/// Reads what Script.picture printed; anything else (ssh's own words, a broken copy) is a
/// failure in its first line's words (read_fetch).
public func readFetch(_ out: String) -> Fetched {
    let nl = out.firstIndex(of: "\n") ?? out.endIndex
    let head = out[..<nl].trimmingCharacters(in: .whitespaces)
    if head == "gone" { return .gone }
    if head.hasPrefix("dir\t") { return .dir(Int(head.dropFirst(4).trimmingCharacters(in: .whitespaces)) ?? 0) }
    if head.hasPrefix("big\t") { return .big(Int(head.dropFirst(4).trimmingCharacters(in: .whitespaces)) ?? 0) }
    if head == "file" || head.hasPrefix("head\t") {
        let body = nl < out.endIndex ? out[out.index(after: nl)...].trimmingCharacters(in: .whitespacesAndNewlines) : ""
        guard let d = Data(base64Encoded: body) else { return .failed("The copy that came was broken.") }
        return head == "file" ? .bytes(d) : .head(Int(head.dropFirst(5).trimmingCharacters(in: .whitespaces)) ?? 0, d)
    }
    let first = out.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n").first ?? ""
    return .failed(first.isEmpty ? "The machine did not answer." : first.trimmingCharacters(in: .whitespaces))
}

extension Script {
    /// Prints the file at path $1 (/~/ its home's): dir <items> for a folder, gone when there is
    /// none, head <bytes> and its first $3 bytes when $3 is given and it is longer (a table's or a
    /// text's head), big <bytes> when it is over $2 bytes, else file; the bytes on the next line
    /// in base64 (PICTURE_SCRIPT in shown.blood, the same text).
    public static let picture = #"""
    exec </dev/null 2>/dev/null
    f=$1
    case "$f" in "/~/"*) f=$HOME/${f#"/~/"} ;; esac
    [ -d "$f" ] && { printf 'dir\t%s\n' "$(ls "$f" | wc -l | tr -d ' ')"; exit 0; }
    [ -f "$f" ] || { echo gone; exit 0; }
    n=$(wc -c < "$f" | tr -d ' ')
    [ -n "$3" ] && [ "$n" -gt "$3" ] && { printf 'head\t%s\n' "$n"; head -c "$3" "$f" | base64 | tr -d '\n'; exit 0; }
    [ "$n" -le "$2" ] || { printf 'big\t%s\n' "$n"; exit 0; }
    echo file
    base64 < "$f" | tr -d '\n'

    """#
}

/// What the copies fetched from machines keep together at most (PICTURES_KEPT).
public let picturesKept = 536_870_912

/// The kept copies that go so the rest keep at most `most` bytes together, the oldest first:
/// each one's name, size and time (`pictures_to_drop` in shown.blood).
public func picturesToDrop(_ files: [(name: String, size: Int, time: Date)], most: Int) -> [String] {
    var total = files.reduce(0) { $0 + $1.size }
    var out: [String] = []
    for f in files.sorted(by: { $0.time < $1.time }) {
        if total <= most { break }
        total -= f.size
        out.append(f.name)
    }
    return out
}

/// Keeps the copies fetched from machines in `dir` (`.img` files: what waits there to be sent
/// is never touched) under `most` bytes together, the oldest going (`prune_pictures`).
public func prunePictures(_ dir: URL, most: Int = picturesKept) {
    let fm = FileManager.default
    let names = (try? fm.contentsOfDirectory(atPath: dir.path)) ?? []
    let files = names.filter { $0.hasSuffix(".img") }.compactMap { n -> (name: String, size: Int, time: Date)? in
        guard let a = try? fm.attributesOfItem(atPath: dir.appendingPathComponent(n).path) else { return nil }
        return (n, (a[.size] as? Int) ?? 0, (a[.modificationDate] as? Date) ?? .distantPast)
    }
    for n in picturesToDrop(files, most: most) { try? fm.removeItem(at: dir.appendingPathComponent(n)) }
}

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
