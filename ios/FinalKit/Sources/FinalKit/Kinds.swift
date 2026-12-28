import Foundation

// What a file a reply shows is (lib/kinds.blood): its kind, read from its name's extension, else
// from its first bytes. The phone has no Quick Look thumbnails inline: a picture shows as itself,
// a table's and a text's head as the Mac draws them, and anything else as a card that fetches on a
// tap and opens full screen.

/// The kinds of file a reply shows (ShownKind).
public enum ShownKind: String, Sendable, Equatable, CaseIterable {
    case image, pdf, video, audio, web, table, text, model, doc, folder, other
}

/// The kind a file's extension says, if it says one (kind_by_ext).
public func kindByExt(_ name: String) -> ShownKind? {
    let base = name.trimmingCharacters(in: .whitespaces)
    guard let dot = base.lastIndex(of: ".") else { return nil }
    if let slash = base.lastIndex(of: "/"), dot < slash { return nil }
    let ext = base[base.index(after: dot)...].lowercased()
    if ext.isEmpty { return nil }
    let lists: [(ShownKind, Set<String>)] = [
        (.image, ["png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "tif", "tiff", "bmp", "svg", "ico"]),
        (.pdf, ["pdf"]),
        (.video, ["mp4", "mov", "m4v", "webm", "mkv", "avi"]),
        (.audio, ["mp3", "m4a", "wav", "aiff", "aif", "flac", "ogg", "aac"]),
        (.web, ["html", "htm", "xhtml"]),
        (.table, ["csv", "tsv"]),
        (.text, ["md", "markdown", "txt", "log", "json", "jsonl", "yaml", "yml", "toml", "xml", "ini", "conf", "py", "js", "ts", "tsx", "jsx", "rs", "go", "c", "h", "m", "swift", "rb", "sh", "css", "sql", "blood", "java", "kt"]),
        (.model, ["usdz", "usd", "usda", "usdc", "reality", "obj", "stl", "dae", "ply"]),
        (.doc, ["doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key", "rtf", "rtfd", "odt", "ods", "odp", "epub", "ttf", "otf", "ttc", "sketch"]),
        (.other, ["zip", "gz", "tgz", "bz2", "xz", "tar", "7z", "rar", "dmg", "pkg", "iso", "app", "exe", "bin", "dylib", "so", "o", "a", "class", "jar", "wasm", "sqlite", "db", "webloc", "inetloc", "webarchive"]),
    ]
    return lists.first { $0.1.contains(ext) }?.0
}

/// The kind a file's first bytes say, if they say one (kind_by_head).
public func kindByHead(_ head: [UInt8]) -> ShownKind? {
    func at(_ i: Int, _ sig: [UInt8]) -> Bool { head.count >= i + sig.count && Array(head[i..<i + sig.count]) == sig }
    if at(0, [0x25, 0x50, 0x44, 0x46]) { return .pdf }
    if at(0, [0x89, 0x50, 0x4e, 0x47]) || at(0, [0xff, 0xd8, 0xff]) || at(0, [0x47, 0x49, 0x46, 0x38]) { return .image }
    if at(0, [0x52, 0x49, 0x46, 0x46]) && at(8, [0x57, 0x45, 0x42, 0x50]) { return .image }
    if at(4, [0x66, 0x74, 0x79, 0x70]) {
        // An ISO media file: HEIC and AVIF are pictures, the rest video.
        let pic = at(8, [0x68, 0x65, 0x69, 0x63]) || at(8, [0x68, 0x65, 0x69, 0x78]) || at(8, [0x6d, 0x69, 0x66, 0x31]) || at(8, [0x61, 0x76, 0x69, 0x66])
        return pic ? .image : .video
    }
    if at(0, [0x49, 0x44, 0x33]) || at(0, [0x66, 0x4c, 0x61, 0x43]) || at(0, [0x4f, 0x67, 0x67, 0x53]) { return .audio }
    if at(0, [0x50, 0x4b, 0x03, 0x04]) { return .other }
    let text = String(decoding: head, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if text.hasPrefix("<svg") || (text.hasPrefix("<?xml") && text.contains("<svg")) { return .image }
    if text.hasPrefix("<!doctype html") || text.hasPrefix("<html") { return .web }
    return nil
}

/// A file's kind from its name and first bytes: the extension first, else the bytes, else what
/// its type's identifier says (`uti`, "" when unknown), else other; a folder is folder (kind_of).
public func kindOf(_ name: String, head: [UInt8], uti: String = "", folder: Bool = false) -> ShownKind {
    if folder { return .folder }
    if let k = kindByExt(name) { return k }
    if let k = kindByHead(head) { return k }
    if uti.hasPrefix("public.image") || uti == "public.jpeg" || uti == "public.png" { return .image }
    if uti == "com.adobe.pdf" { return .pdf }
    if uti.contains("movie") || uti.contains("video") { return .video }
    if uti.contains("audio") { return .audio }
    if uti == "public.comma-separated-values-text" { return .table }
    if uti == "public.plain-text" || uti.contains("source") || uti == "public.json" { return .text }
    return .other
}

/// Whether a kind is read for what it holds (a table's rows, a text's lines), of which only its
/// head is fetched (read_inline).
public func readInline(_ k: ShownKind) -> Bool { k == .table || k == .text }

/// The most bytes of a kind fetched from a machine: a video 64 MB, a page 4 MB, the rest 32 MB
/// (far_most).
public let showVideoMost = 67_108_864
public let showWebMost = 4_194_304
public func farMost(_ k: ShownKind) -> Int { k == .video ? showVideoMost : k == .web ? showWebMost : pictureMost }

/// The most of a table or a text fetched to show it (SHOW_HEAD).
public let showHead = 262_144

/// What Script.picture is given for a file of kind `k` at `path`: a table's or a text's head,
/// else the whole file within its kind's limit (as the Mac's main.blood asks).
public func pictureArgs(_ path: String, _ k: ShownKind) -> [String] {
    readInline(k) || k == .web ? [path, "\(showHead)", "\(showHead)"] : [path, "\(farMost(k))"]
}

/// A kind in a word or two (kind_words).
public func kindWords(_ k: ShownKind) -> String {
    switch k {
    case .image: "Image"
    case .pdf: "PDF"
    case .video: "Video"
    case .audio: "Audio"
    case .web: "Web page"
    case .table: "Table"
    case .text: "Text"
    case .model: "3D model"
    case .doc: "Document"
    case .folder: "Folder"
    case .other: "File"
    }
}

/// A size as the window says it (size_words in bots.blood): "812 bytes", "4 KB", "1.2 MB".
public func fileSizeWords(_ b: Int) -> String {
    if b < 1024 { return "\(b) \(b == 1 ? "byte" : "bytes")" }
    if b < 1024 * 1024 { return "\((b + 512) / 1024) KB" }
    let tenths = (b * 10 + 512 * 1024) / (1024 * 1024)
    return "\(tenths / 10).\(tenths % 10) MB"
}

/// The line under a shown file: its kind (`what`, the Mac's name for its type, when given), then
/// its pages, a folder's items, or its size (shown_detail).
public func shownDetail(_ k: ShownKind, what: String = "", bytes: Int, pages: Int = 0, items: Int = 0) -> String {
    var parts = [what.isEmpty || k == .pdf || k == .folder ? kindWords(k) : what]
    if k == .folder { parts.append("\(items) \(items == 1 ? "item" : "items")") } else {
        if pages > 1 { parts.append(k == .image ? "animated" : "\(pages) pages") }
        parts.append(fileSizeWords(bytes))
    }
    return parts.joined(separator: " · ")
}

/// A local server's address (lib/local_url.blood's LocalAddress): http or https to localhost,
/// 127.0.0.1 or [::1], with a port or none, and its path.
public struct LocalAddress: Equatable, Sendable {
    public var scheme: String
    public var host: String
    public var port: Int = 0
    public var path: String = ""
    public var name: String { port > 0 ? "\(host):\(port)" : host }
    public var origin: String { "\(scheme)://\(name)" }
    public var url: String { origin + (path.isEmpty ? "/" : path) }
}

/// `text` read as a local address, or nil for anything else (local_address).
public func localAddress(_ text: String) -> LocalAddress? {
    let t = text.trimmingCharacters(in: .whitespaces)
    let scheme: String
    if t.hasPrefix("http://") { scheme = "http" } else if t.hasPrefix("https://") { scheme = "https" } else { return nil }
    let rest = String(t.dropFirst(scheme.count + 3))
    let end = rest.firstIndex { $0 == "/" || $0 == "?" || $0 == "#" } ?? rest.endIndex
    let auth = rest[..<end].lowercased()
    let path = String(rest[end...])
    if auth.isEmpty || auth.contains("@") || path.contains(" ") || path.contains("\t") || path.contains("\n") { return nil }
    let host: String, after: String
    if auth.hasPrefix("[::1]") { host = "[::1]"; after = String(auth.dropFirst(5)) } else {
        let colon = auth.firstIndex(of: ":") ?? auth.endIndex
        host = String(auth[..<colon]); after = String(auth[colon...])
    }
    if host != "localhost" && host != "127.0.0.1" && host != "[::1]" { return nil }
    var port = 0
    if !after.isEmpty {
        let digits = after.dropFirst()
        if !after.hasPrefix(":") || digits.isEmpty || digits.count > 5 || !digits.allSatisfy({ $0.isASCII && $0.isNumber }) { return nil }
        port = Int(digits) ?? 0
        if port == 0 || port > 65535 { return nil }
    }
    return LocalAddress(scheme: scheme, host: host, port: port, path: path)
}
