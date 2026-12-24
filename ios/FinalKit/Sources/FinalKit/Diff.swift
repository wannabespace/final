import Foundation

/// What became of a file since the last commit (lib/diff.blood).
public enum Change: Sendable, Equatable {
    case modified, added, deleted, renamed, untracked
    public var letter: String { switch self { case .modified: "M"; case .added: "A"; case .deleted: "D"; case .renamed: "R"; case .untracked: "U" } }
    public var word: String { switch self { case .modified: "Modified"; case .added: "Added"; case .deleted: "Deleted"; case .renamed: "Renamed"; case .untracked: "Untracked" } }
}

public enum Mark: Sendable, Equatable { case same, added, removed, hunk, note }

public struct DiffLine: Equatable, Sendable {
    public var mark: Mark
    public var text: String
    public var old = 0
    public var new = 0
}

public struct FileDiff: Equatable, Sendable, Identifiable {
    public var path: String
    public var from = ""
    public var change = Change.modified
    public var added = 0
    public var removed = 0
    public var binary = false
    public var lines: [DiffLine] = []
    public var id: String { path }

    /// Its folder, "" at the top.
    public var folder: String {
        guard let s = path.lastIndex(of: "/") else { return "" }
        return String(path[..<s])
    }
    public var name: String { path.components(separatedBy: "/").last ?? path }
}

/// The files of a unified diff as `git diff` prints it, in its order.
public func parseDiff(_ text: String) -> [FileDiff] {
    var out: [FileDiff] = []
    var inHunk = false
    var old = 0, new = 0
    func unquote(_ s: String) -> String { s.count >= 2 && s.hasPrefix("\"") && s.hasSuffix("\"") ? String(s.dropFirst().dropLast()) : s }
    func side(_ rest: String) -> String? {
        let s = unquote(rest.trimmingCharacters(in: .whitespaces))
        if s == "/dev/null" { return nil }
        return s.hasPrefix("a/") || s.hasPrefix("b/") ? String(s.dropFirst(2)) : s
    }
    func header(_ rest: String) -> String {
        let s = unquote(rest)
        let n = s.utf8.count
        if n >= 7, s.hasPrefix("a/"), (n - 1) % 2 == 0 {
            let half = (n - 1) / 2
            let b = Array(s.utf8)
            if b[half] == 0x20, b[2..<half].elementsEqual(b[(half + 3)...]) { return String(decoding: b[2..<half], as: UTF8.self) }
        }
        return s.hasPrefix("a/") ? String(s.dropFirst(2)) : s
    }
    func start(_ l: String, _ sign: String) -> Int {
        guard let r = l.range(of: " " + sign) else { return 0 }
        return Int(l[r.upperBound...].prefix { $0.isNumber }) ?? 0
    }
    for l in text.components(separatedBy: "\n") {
        if l.hasPrefix("diff --git ") {
            out.append(FileDiff(path: header(String(l.dropFirst(11)))))
            inHunk = false
            continue
        }
        guard !out.isEmpty else { continue }
        let f = out.count - 1
        if l.hasPrefix("@@ ") {
            inHunk = true
            old = start(l, "-")
            new = start(l, "+")
            out[f].lines.append(DiffLine(mark: .hunk, text: l))
            continue
        }
        if inHunk {
            if l.hasPrefix("+") { out[f].lines.append(DiffLine(mark: .added, text: l, new: new)); out[f].added += 1; new += 1 }
            else if l.hasPrefix("-") { out[f].lines.append(DiffLine(mark: .removed, text: l, old: old)); out[f].removed += 1; old += 1 }
            else if l.hasPrefix("\\") { out[f].lines.append(DiffLine(mark: .note, text: l)) }
            else if l.isEmpty { }
            else { out[f].lines.append(DiffLine(mark: .same, text: l, old: old, new: new)); old += 1; new += 1 }
            continue
        }
        if l.hasPrefix("new file mode") { out[f].change = .added }
        else if l.hasPrefix("deleted file mode") { out[f].change = .deleted }
        else if l.hasPrefix("rename from ") { out[f].change = .renamed; out[f].from = unquote(String(l.dropFirst(12))) }
        else if l.hasPrefix("rename to ") { out[f].path = unquote(String(l.dropFirst(10))) }
        else if l.hasPrefix("--- "), out[f].change != .renamed { if let p = side(String(l.dropFirst(4))) { out[f].path = p } }
        else if l.hasPrefix("+++ ") { if let p = side(String(l.dropFirst(4))) { out[f].path = p } }
        else if (l.hasPrefix("Binary files ") && l.hasSuffix(" differ")) || l == "GIT binary patch" { out[f].binary = true }
    }
    return out
}

/// What `Script.diff` printed: the tracked files' diff, then the untracked ones' as all added.
public func takeDiff(_ out: String) -> [FileDiff] {
    guard let r = out.range(of: Script.untracked) else { return parseDiff(out) }
    var files = parseDiff(String(out[..<r.lowerBound]))
    for var f in parseDiff(String(out[r.upperBound...])) {
        f.change = .untracked
        files.append(f)
    }
    return files
}

/// A diff's counts in short: "7 files +8 −3".
public func diffCounts(_ files: [FileDiff]) -> String {
    let plus = files.reduce(0) { $0 + $1.added }, minus = files.reduce(0) { $0 + $1.removed }
    var line = files.count == 1 ? "1 file" : "\(files.count) files"
    if plus > 0 { line += " +\(plus)" }
    if minus > 0 { line += " −\(minus)" }
    return line
}

/// A process a command left running (server/procs.blood's `Job`).
public struct Job: Equatable, Sendable, Identifiable {
    public var pid: Int
    public var group: Int
    public var command: String
    public var secs: Int
    public var id: Int { pid }
}

/// From what `Script.jobs` printed, the processes in the chat's groups whose command has returned.
public func leftRunning(_ out: String) -> [Job] {
    guard let r = out.range(of: "final-ps\n") else { return [] }
    var groups = Set<Int>()
    for l in out[..<r.lowerBound].split(separator: "\n") { if let g = Int(l.trimmingCharacters(in: .whitespaces)) { groups.insert(g) } }
    var rows: [Job] = []
    var alive = Set<Int>()
    for line in out[r.upperBound...].split(separator: "\n") {
        let f = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
        guard f.count >= 4, let pid = Int(f[0]), let pgid = Int(f[1]) else { continue }
        alive.insert(pid)
        if groups.contains(pgid) { rows.append(Job(pid: pid, group: pgid, command: shortCommand(String(f[3]).trimmingCharacters(in: .whitespaces)), secs: etime(String(f[2])))) }
    }
    return rows.filter { !alive.contains($0.group) }
}

/// A command line with its program named, not pathed.
public func shortCommand(_ command: String) -> String {
    let end = command.firstIndex(of: " ") ?? command.endIndex
    let program = command[..<end]
    guard let slash = program.lastIndex(of: "/") else { return command }
    return String(program[program.index(after: slash)...]) + command[end...]
}

/// `ps`'s elapsed time ("[[dd-]hh:]mm:ss") in seconds.
public func etime(_ s: String) -> Int {
    var days = 0
    var rest = s
    if let d = s.firstIndex(of: "-") { days = Int(s[..<d]) ?? 0; rest = String(s[s.index(after: d)...]) }
    return days * 86400 + rest.split(separator: ":").reduce(0) { $0 * 60 + (Int($1) ?? 0) }
}
