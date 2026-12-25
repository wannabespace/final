import Foundation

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

// What a reply names that the transcript links, as the Mac reads it: paths (lib/paths.blood),
// pull requests (lib/pr_link.blood) and the commits a turn's commands made (lib/commits.blood).

/// How a link to a pull request reads (lib/pr_link.blood's `pr_name`): "owner/repo#42" for
/// GitHub's and Bitbucket's, "group/repo!42" for GitLab's; "" for any other link. Nothing is fetched.
public func prName(_ href: String) -> String {
    let rest: Substring
    if href.hasPrefix("https://") { rest = href.dropFirst(8) } else if href.hasPrefix("http://") { rest = href.dropFirst(7) } else { return "" }
    let path = rest.split(separator: "?", omittingEmptySubsequences: false)[0].split(separator: "#", omittingEmptySubsequences: false)[0]
    let parts = path.split(separator: "/").map(String.init)
    guard parts.count >= 5 else { return "" }
    let n = parts[parts.count - 1]
    if n.isEmpty || !n.allSatisfy({ $0.isASCII && $0.isNumber }) || n.hasPrefix("0") {
        // A tab of it (/files, /commits) names the same pull request.
        if parts.count >= 6 && ["files", "commits", "checks", "diffs"].contains(n) { return prName("https://" + parts.dropLast().joined(separator: "/")) }
        return ""
    }
    let kind = parts[parts.count - 2], host = parts[0]
    if kind == "merge_requests" && parts.count >= 6 && parts[parts.count - 3] == "-" { return parts[1..<(parts.count - 3)].joined(separator: "/") + "!" + n }
    if parts.count == 5 && ((kind == "pull" && host == "github.com") || (kind == "pull-requests" && host == "bitbucket.org")) { return "\(parts[1])/\(parts[2])#\(n)" }
    return ""
}

/// A place in text that may name a file or folder (lib/paths.blood's `PathAt`): characters
/// `from..<to` of the text, the path as written, and the line and column after it, 0 when none.
public struct PathAt: Equatable, Sendable {
    public var from: Int
    public var to: Int
    public var path: String
    public var line = 0
    public var col = 0
}

private let pathBreaks = Set(" \t\n\r\"'`()[]{}<>,;|=")
private let pathTails = Set(".,:;!?*")

/// The places in `text` that may name a file or folder (`path_spots`), in order.
public func pathSpots(_ text: String) -> [PathAt] {
    let c = Array(text)
    var out: [PathAt] = []
    var i = 0
    while i < c.count {
        while i < c.count && pathBreaks.contains(c[i]) { i += 1 }
        let start = i
        while i < c.count && !pathBreaks.contains(c[i]) { i += 1 }
        if i > start, let p = wordPath(c, start, i) { out.append(p) }
    }
    return out
}

private func wordPath(_ c: [Character], _ at: Int, _ to: Int) -> PathAt? {
    var end = to
    while end > at && pathTails.contains(c[end - 1]) { end -= 1 }
    // Stars around it are Markdown's emphasis; before it alone, a glob's.
    var from = at
    while from < end && c[from] == "*" { from += 1 }
    if from > at && !c[end..<to].contains("*") { return nil }
    guard end > from else { return nil }
    let (path, line, col) = splitLine(String(c[from..<end]))
    let url = path.hasPrefix("file://")
    let named = url ? fileURLPath(path) : path
    if !url && !mayBePath(named) { return nil }
    if url && !named.hasPrefix("/") { return nil }
    return PathAt(from: from, to: end, path: named, line: line, col: col)
}

/// `word` without a `:line` or `:line:column` at its end, and those numbers (`split_line`).
public func splitLine(_ word: String) -> (String, Int, Int) {
    func after(_ s: String) -> (String, Int) {
        let digits = s.reversed().prefix { $0.isASCII && $0.isNumber }.count
        guard digits > 0, digits <= 7, s.count - digits >= 2, s[s.index(s.endIndex, offsetBy: -digits - 1)] == ":" else { return (s, 0) }
        let v = Int(s.suffix(digits)) ?? 0
        return v == 0 ? (s, 0) : (String(s.dropLast(digits + 1)), v)
    }
    let (head, last) = after(word)
    if last == 0 { return (word, 0, 0) }
    let (head2, first) = after(head)
    return first > 0 ? (head2, first, last) : (head, last, 0)
}

/// Whether `p`, read from prose, may name a file or folder (`may_be_path`).
public func mayBePath(_ p: String) -> Bool {
    if p.isEmpty || p.contains("://") || p.contains("//") { return false }
    if p.contains(where: { "*$\\@%#^&".contains($0) }) { return false }
    if ["/", "~", "~/", ".", "..", "./", "../"].contains(p) { return false }
    if p.hasPrefix("/") || p.hasPrefix("~/") || p.hasPrefix("./") || p.hasPrefix("../") { return true }
    if p.hasPrefix("~") || p.hasPrefix("-") || p.hasPrefix(":") { return false }
    if p.contains("/") { return true }
    return dotfile(p) || hasExtension(p)
}

private func dotfile(_ p: String) -> Bool {
    let c = Array(p)
    guard c.count >= 3, c[0] == ".", c[1].isASCII && c[1].isLetter else { return false }
    return c.dropFirst().allSatisfy { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "." || $0 == "-" || $0 == "_" }
}

/// Whether the last part of `p` has a name and an extension that starts with a letter (`has_extension`).
public func hasExtension(_ p: String) -> Bool {
    let name = Array(p.split(separator: "/", omittingEmptySubsequences: false).last ?? "")
    guard let dot = name.lastIndex(of: ".") else { return false }
    let ext = name[(dot + 1)...]
    guard dot >= 1, !ext.isEmpty, ext.count <= 10, let f = ext.first, f.isASCII && f.isLetter else { return false }
    return ext.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
}

/// Whether `p` names a place on another machine without being checked there (`sure_path`):
/// it starts at / or ~/ and has an extension or a line after it. The phone is always elsewhere.
public func surePath(_ p: PathAt) -> Bool {
    (p.path.hasPrefix("/") || p.path.hasPrefix("~/")) && p.path.count > 2 && (p.line > 0 || hasExtension(p.path))
}

/// A `file://` URL's path, its escapes read; "" for another host's (`file_url_path`).
public func fileURLPath(_ url: String) -> String {
    var rest = String(url.dropFirst(7))
    if rest.hasPrefix("localhost/") { rest = String(rest.dropFirst(9)) }
    guard rest.hasPrefix("/") else { return "" }
    return rest.removingPercentEncoding ?? rest
}

/// The scheme a linked path's address has in a reply: a tap on it asks what to do with it.
public let pathScheme = "finalpath"

/// The path and line of a `pathScheme` address.
public func linkedPath(_ url: URL) -> (String, Int)? {
    guard url.scheme == pathScheme, let c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
    let q = c.queryItems ?? []
    guard let p = q.first(where: { $0.name == "p" })?.value else { return nil }
    return (p, Int(q.first { $0.name == "l" }?.value ?? "") ?? 0)
}

private func pathLink(_ p: PathAt) -> String {
    var c = URLComponents()
    c.scheme = pathScheme
    c.host = "path"
    c.queryItems = [URLQueryItem(name: "p", value: p.path)] + (p.line > 0 ? [URLQueryItem(name: "l", value: "\(p.line)")] : [])
    return c.string ?? ""
}

/// A reply's Markdown with what the Mac links linked (`link_parts` and the autolinks of
/// lib/markdown.blood): a path that is surely one, as written, to a `pathScheme` address; a bare
/// web address to itself, named as its pull request when it is one (`pr_name`). Fenced code
/// keeps its text; an inline code span that is a path alone is linked whole; links already
/// written and autolinks stay as they are.
public func linkReply(_ md: String) -> String {
    var out: [String] = []
    var fence = false
    for line in md.components(separatedBy: "\n") {
        let t = line.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("```") || t.hasPrefix("~~~") { fence.toggle(); out.append(line); continue }
        out.append(fence ? line : linkLine(line))
    }
    return out.joined(separator: "\n")
}

private func linkLine(_ line: String) -> String {
    guard line.contains("/") || line.contains(".") else { return line }
    // Pieces kept as they are: code spans, written links and images, autolinks.
    let kept = try! NSRegularExpression(pattern: #"(`+)[^`]*?\1|!?\[[^\]]*\]\([^)]*\)|<[a-z]+:[^>]*>"#)
    let ns = line as NSString
    var out = "", at = 0
    for m in kept.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
        out += linkProse(ns.substring(with: NSRange(location: at, length: m.range.location - at)))
        let piece = ns.substring(with: m.range)
        if piece.hasPrefix("`"), !piece.hasPrefix("``") {
            let inner = String(piece.dropFirst().dropLast())
            if let p = pathSpots(inner).first, p.from == 0, p.to == inner.count, surePath(p) { out += "[\(piece)](\(pathLink(p)))" } else { out += piece }
        } else { out += piece }
        at = m.range.location + m.range.length
    }
    return out + linkProse(ns.substring(from: at))
}

private func linkProse(_ s: String) -> String {
    let c = Array(s)
    // Bare web addresses, their closing punctuation left out, then paths surely ones (never a
    // web address: `may_be_path` refuses one), in order.
    var spans: [(Int, Int, String)] = []
    var i = 0
    while i < c.count {
        let head = String(c[i..<min(i + 8, c.count)])
        if (i == 0 || pathBreaks.contains(c[i - 1])) && (head.hasPrefix("http://") || head.hasPrefix("https://")) {
            var e = i
            while e < c.count && !c[e].isWhitespace && c[e] != "<" && c[e] != ">" && c[e] != "`" { e += 1 }
            while e > i && ".,:;!?)]\"'".contains(c[e - 1]) { e -= 1 }
            let url = String(c[i..<e])
            let named = prName(url)
            spans.append((i, e, "[\(named.isEmpty ? url : named)](\(url))"))
            i = e
            continue
        }
        i += 1
    }
    for p in pathSpots(s) where surePath(p) && !spans.contains(where: { p.from < $0.1 && p.to > $0.0 }) {
        spans.append((p.from, p.to, "[\(String(c[p.from..<p.to]))](\(pathLink(p)))"))
    }
    var out = "", last = 0
    for (a, b, link) in spans.sorted(by: { $0.0 < $1.0 }) {
        out += String(c[last..<a]) + link
        last = b
    }
    return out + String(c[last...])
}

/// A commit a command said it made (lib/commits.blood's `Commit`).
public struct Commit: Equatable, Sendable {
    public var hash: String
    public var subject: String
}

/// The commits `output` says were made, in its order, each once (`commits_said`): the lines
/// `git commit`, `cherry-pick` and `revert` print ("[main 3f2a1bc] Fix the parser").
public func commitsSaid(_ output: String) -> [Commit] {
    var out: [Commit] = []
    for raw in output.components(separatedBy: "\n") {
        var line = Substring(raw)
        while let l = line.last, l.isWhitespace { line = line.dropLast() }
        guard line.hasPrefix("["), let close = line.range(of: "] ") else { continue }
        let words = line[line.index(after: line.startIndex)..<close.lowerBound].split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        if words.count < 2 || words.contains(where: \.isEmpty) { continue }
        let hash = words[words.count - 1]
        let named = words[1..<(words.count - 1)].allSatisfy { $0 == "(root-commit)" || ($0 == "HEAD" && words[0] == "detached") }
        if !named || hash.count < 7 || hash.count > 40 || !hash.allSatisfy({ "0123456789abcdef".contains($0) }) { continue }
        let subject = line[close.upperBound...].trimmingCharacters(in: .whitespaces)
        if subject.isEmpty || out.contains(where: { $0.hash == hash }) { continue }
        out.append(Commit(hash: hash, subject: subject))
    }
    return out
}

/// The commits a turn's commands said they made (view/transcript.blood's `turn_commits`): in a
/// git command's output, in their order, each once.
public func turnCommits(_ items: [Item]) -> [Commit] {
    var out: [Commit] = []
    for it in items where it.kind == .tool && it.detail.contains("git") {
        for c in commitsSaid(it.output) where !out.contains(where: { $0.hash == c.hash }) { out.append(c) }
    }
    return out
}
