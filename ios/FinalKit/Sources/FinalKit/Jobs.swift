import Foundation

/// A process a command left running (server/agents/running_commands.blood's `Job`).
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
