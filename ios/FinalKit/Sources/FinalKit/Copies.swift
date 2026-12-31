import CryptoKit
import Foundation

// Files brought from a machine: one script says what is at a path and sends its bytes as they are,
// written to disk as they come, so a video of any size costs no memory and a cut one goes on from
// where it stopped.

/// What a machine says is at a path: nothing, a file it may not read, a folder and how many items it
/// has, or a file with its size and the time it last changed.
public enum FileThere: Equatable, Sendable { case gone, shut, folder(Int), file(Int, Int) }

extension Script {
    /// Says what is at path $1 (/~/ its home's), and with $2 then sends a file's bytes from the $2nd
    /// on (1 its first), or with $3 too only its first $3.
    public static let file = #"""
    exec </dev/null 2>/dev/null
    f=$1
    case "$f" in "/~/"*) f=$HOME/${f#"/~/"} ;; esac
    [ -d "$f" ] && { printf 'dir\t%s\n' "$(ls "$f" | wc -l | tr -d ' ')"; exit 0; }
    [ -f "$f" ] || { echo gone; exit 0; }
    [ -r "$f" ] || { echo shut; exit 0; }
    printf 'file\t%s\t%s\n' "$(wc -c < "$f" | tr -d ' ')" "$(stat -c %Y "$f" || stat -f %m "$f")"
    [ -n "$2" ] || exit 0
    if [ -n "$3" ]; then head -c "$3" "$f"; elif [ "$2" -gt 1 ]; then tail -c "+$2" "$f"; else cat "$f"; fi

    """#
}

/// Reads what Script.file prints as it comes: its first line, past any login noise, then bytes.
public struct FileReader: Sendable {
    public private(set) var there: FileThere?
    /// What came before that line: why there is none, when there is none.
    public private(set) var said: [UInt8] = []
    public init() {}

    /// The file's own bytes among `b`.
    public mutating func take(_ b: [UInt8]) -> [UInt8] {
        if there != nil { return b }
        said += b
        guard let mark = said.firstRange(of: Array((Script.mark + "\n").utf8)), let end = said[mark.upperBound...].firstIndex(of: 10) else { return [] }
        let w = String(decoding: said[mark.upperBound..<end], as: UTF8.self).components(separatedBy: "\t")
        switch w[0] {
        case "gone": there = .gone
        case "shut": there = .shut
        case "dir": there = .folder(w.count > 1 ? Int(w[1]) ?? 0 : 0)
        case "file" where w.count > 1: there = .file(Int(w[1]) ?? 0, w.count > 2 ? Int(w[2]) ?? 0 : 0)
        default: return []
        }
        return Array(said[(end + 1)...])
    }
}

/// Why what came of a file is not that file.
public enum CopyFailure: Error {
    case changed, cut
    public var words: String { self == .cut ? "It did not come whole." : "It changed while it came." }
}

/// How long a machine may send nothing before a fetch gives it up, in seconds.
let stillMost = 20.0

/// A fetch's end, told once whichever comes first (the end, the machine gone silent, Cancel), and when
/// it last heard something.
private final class Fetching: @unchecked Sendable {
    private let lock = NSLock()
    private var done: CheckedContinuation<FileThere, Error>?
    private var over: Result<FileThere, Error>?
    private var last = Date()

    func heard() { lock.withLock { last = Date() } }
    var still: Double { lock.withLock { Date().timeIntervalSince(last) } }
    func begin(_ c: CheckedContinuation<FileThere, Error>) {
        let ended = lock.withLock { if over == nil { done = c }; return over }
        if let ended { c.resume(with: ended) }
    }
    func end(_ r: Result<FileThere, Error>) {
        let c = lock.withLock { () -> CheckedContinuation<FileThere, Error>? in
            if over == nil { over = r }
            defer { done = nil }
            return done
        }
        c?.resume(with: r)
    }
}

extension Machine {
    /// What is at `path` there.
    public func look(_ path: String) async throws -> FileThere { try await ask([path]) { _ in } }

    /// What is at `path` there and its first `most` bytes.
    public func head(_ path: String, _ most: Int) async throws -> (FileThere, Data) {
        let got = Bytes()
        let there = try await ask([path, "1", "\(most)"]) { got.data.append(contentsOf: $0) }
        return (there, got.data)
    }

    /// Brings the file at `path`, `there` as `look` said it, to `to`, written as it comes; what a
    /// fetch cut off left is gone on from. `heard` is told how many bytes are here.
    public func copy(_ path: String, _ there: FileThere, to: URL, heard: @escaping @Sendable (Int) -> Void = { _ in }) async throws {
        guard case let .file(bytes, _) = there else { return }
        let part = to.appendingPathExtension("part"), fm = FileManager.default
        try fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !fm.fileExists(atPath: part.path) { fm.createFile(atPath: part.path, contents: nil) }
        let file = try FileHandle(forWritingTo: part)
        defer { try? file.close() }
        let have = Int(try file.seekToEnd())
        let got = Bytes(count: have)
        let now = have == bytes ? there : try await ask([path, "\(have + 1)"]) { b in
            try file.write(contentsOf: b)
            got.count += b.count
            heard(got.count)
        }
        // Written over meanwhile: what is here is of two files.
        if now != there || got.count > bytes { try? fm.removeItem(at: part); throw CopyFailure.changed }
        if got.count < bytes { throw CopyFailure.cut }
        try? fm.removeItem(at: to)
        try fm.moveItem(at: part, to: to)
    }

    /// Runs Script.file off the main thread, `take` given a file's bytes as they come, at most
    /// `fetchesMost` at once: a machine's sshd opens only so many channels on one connection.
    private func ask(_ args: [String], _ take: @escaping @Sendable ([UInt8]) throws -> Void) async throws -> FileThere {
        if canned != nil { return .gone }
        await turn()
        defer { over() }
        try Task.checkCancellation()
        let f = Fetching()
        let work = Task.detached { [self] in
            do {
                let ch = try await open(Script.command(Script.file, args))
                defer { ch.close() }
                var r = FileReader()
                for await o in ch.output {
                    guard case let .bytes(b) = o else { break }
                    f.heard()
                    let body = r.take(b)
                    if !body.isEmpty, !Task.isCancelled { try take(body) }
                }
                f.end(r.there.map { .success($0) } ?? .failure(SSHFailure.other(lastLine(String(decoding: r.said, as: UTF8.self)))))
            } catch { f.end(.failure(error)) }
        }
        let watch = Task {
            while !Task.isCancelled, f.still < stillMost { try? await Task.sleep(for: .seconds(1)) }
            // Silent: the connection is as good as gone, and the next ask makes it again.
            if !Task.isCancelled { f.end(.failure(SSHFailure.closed)); drop() }
        }
        defer { watch.cancel(); work.cancel() }
        return try await withTaskCancellationHandler { try await withCheckedThrowingContinuation { f.begin($0) } } onCancel: { f.end(.failure(CancellationError())) }
    }
}

/// Bytes counted or kept by the one task that reads them.
private final class Bytes: @unchecked Sendable {
    var data = Data()
    var count: Int
    init(count: Int = 0) { self.count = count }
}

/// What the copies brought from machines keep together at most (PICTURES_KEPT).
public let copiesKept = 536_870_912
/// How long one is kept after it was last shown, in seconds, as the Mac keeps a chat's (`COPIES_FOR`).
public let copiesFor: TimeInterval = 30 * 86400

/// What the names of machine `address`'s copies begin with, for all of them to go with it.
public func copiesTag(_ address: String) -> String { SHA256.hash(data: Data(address.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined() + "-" }

/// The kept copies that go: those last shown before `since`, then the oldest until the rest keep at most
/// `most` bytes together: each one's name, size and time.
public func copiesToDrop(_ files: [(name: String, size: Int, time: Date)], most: Int, since: Date = .distantPast) -> [String] {
    var total = files.reduce(0) { $0 + $1.size }
    var out: [String] = []
    for f in files.sorted(by: { $0.time < $1.time }) {
        if total <= most && f.time >= since { break }
        total -= f.size
        out.append(f.name)
    }
    return out
}

/// Takes all the copies of machine `address` out of `dir`, as it is forgotten.
public func forgetCopies(_ dir: URL, of address: String) {
    let tag = copiesTag(address), fm = FileManager.default
    for n in (try? fm.contentsOfDirectory(atPath: dir.path)) ?? [] where n.hasPrefix(tag) { try? fm.removeItem(at: dir.appendingPathComponent(n)) }
}

/// Keeps the copies in `dir`, a folder each, to those shown within `copiesFor` and under `most` bytes together,
/// the oldest going, but never `but`, the one just brought (`prune_pictures`).
public func pruneCopies(_ dir: URL, but: String = "", most: Int = copiesKept, now: Date = Date()) {
    let fm = FileManager.default
    let all = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0 != but }.map { n -> (name: String, size: Int, time: Date) in
        let at = dir.appendingPathComponent(n)
        let inside = ((try? fm.contentsOfDirectory(at: at, includingPropertiesForKeys: [.fileSizeKey])) ?? [])
        let size = inside.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        return (n, size, ((try? fm.attributesOfItem(atPath: at.path))?[.modificationDate] as? Date) ?? .distantPast)
    }
    for n in copiesToDrop(all, most: most, since: now - copiesFor) { try? fm.removeItem(at: dir.appendingPathComponent(n)) }
}
