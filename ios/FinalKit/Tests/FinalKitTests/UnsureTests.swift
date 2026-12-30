import Foundation
import Testing
@testable import FinalKit

private let row = "w-3\tlist\t\"/w\"\t\"Fix the login\"\t\"opus\"\t\"opus\"\t\"\"\t\"0\"\t\"\"\t\"\"\t\"1\"\t\"1\"\t\"\"\t\"\"\t\"yes\"\t\"7\"\t\"\"\t\"\"\t\"2\"\t\"5000\"\t\"200000\"\t\"1200\"\t\"800\"\t\"9000\"\t\"4000\"\t\"3\"\t\"0.41\"\t\"yes\""

/// A link that keeps what is written to it.
private final class Wire: Exec, @unchecked Sendable {
    let output = AsyncStream<Output> { _ in }
    var wrote: [String] = []
    func write(_ text: String) { wrote.append(text) }
    func close() {}
    /// The messages written since it was last asked.
    func sent() -> [String] {
        defer { wrote = [] }
        return wrote.filter { $0.hasPrefix("send\t") }.map { decodeAll(fields($0.trimmingCharacters(in: .newlines), 4)[3])[0] }
    }
}

@MainActor private func joined(_ p: Project) {
    p.rejoin()
    p.receive(row)
    p.settle()
}

@MainActor private func log(_ p: Project, _ recs: [String]) {
    for r in [record("open", "")] + recs + [record("shown", "")] { p.receive("w-3\t" + r) }
}

/// A message goes once: again only when its chat's log does not have it past where it was sent, the
/// same words said before not being it (machines/ties_tests.blood's cases).
@MainActor @Test func aMessageTheLinkDroppedWithGoesOnce() {
    for (arrived, others) in [(true, false), (true, true), (false, false), (false, true)] {
        let p = Project(machine: Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), path: "/w")
        let wire = Wire()
        p.channel = wire
        p.state = .joined
        joined(p)
        p.show("w-3")
        log(p, [record("user", "go")])
        p.send("w-3", text: "go")
        #expect(wire.sent() == ["go"])
        joined(p)
        p.send("w-3", text: "then")
        #expect(wire.wrote.contains("open\tw-3\n") && wire.sent().isEmpty)
        log(p, [record("user", "go")] + (others ? [record("queued", "from another window")] : []) + (arrived ? [record("queued", "go")] : []))
        #expect(wire.sent() == (arrived ? ["then"] : ["go", "then"]))
    }
}

/// One typed while the link was down is not in doubt: it goes once the rows and its chat's log are in.
@MainActor @Test func aMessageTypedWhileTheLinkIsDownGoesOnce() {
    let p = Project(machine: Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), path: "/w")
    let wire = Wire()
    joined(p)
    log(p, [record("user", "go")])
    p.state = .connecting("Lost")
    p.send("w-3", text: "go")
    p.channel = wire
    p.state = .joined
    joined(p)
    log(p, [record("user", "go")])
    #expect(wire.sent() == ["go"])
    joined(p)
    log(p, [record("user", "go"), record("user", "go")])
    #expect(wire.sent().isEmpty)
}

/// Interrupt, Edit and Remove ask the server for the message by its place and its words; an older one only stops.
@MainActor @Test func aQueuedMessageIsAskedForByItsPlace() {
    for nows in [true, false] {
        let p = Project(machine: Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), path: "/w")
        let wire = Wire()
        p.channel = wire
        p.state = .joined
        p.nows = nows
        joined(p)
        p.show("w-3")
        log(p, [record("user", "go"), "took\t1", record("queued", "one"), record("queued", "two")])
        wire.wrote = []
        p.interrupt("w-3", 1)
        #expect(wire.wrote.map { $0.trimmingCharacters(in: .newlines) } == (nows ? [records("now\tw-3\t1", ["two"])] : ["stop\tw-3"]))
        #expect(p.canUnqueue("w-3", 0) == nows)
        guard nows else { continue }
        var back = ""
        p.gaveBack = { _, q in back = q.text }
        p.unqueue("w-3", 0, edit: true)
        #expect(back.isEmpty)
        p.receive("w-3\t" + records("unqueued", ["0", "one"]))
        #expect(back == "one" && p.chat("w-3")?.queue.map(\.text) == ["two"])
        p.receive("w-3\tgave\t1")
        #expect(!p.canUnqueue("w-3", 0))
    }
}

/// Continue asks the server once the person stopped the turn, not with the second tap of a double tap on Stop,
/// nor of a server that does not know it.
@MainActor @Test func aStoppedTurnGoesOnWhereItsServerCan() {
    for can in ["compact unqueue now continue", "compact unqueue now"] {
        let p = Project(machine: Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), path: "/w")
        let wire = Wire()
        p.channel = wire
        p.state = .joined
        joined(p)
        p.can(can)
        p.show("w-3")
        log(p, [record("user", "go"), "took\t1"])
        #expect(!p.canResume("w-3"))
        p.receive("w-3\tstop\t17")
        p.receive("w-3\tstopped\t")
        wire.wrote = []
        p.resume("w-3")
        #expect(p.canResume("w-3") == can.hasSuffix("continue") && wire.wrote.isEmpty)
        if let i = p.chats.firstIndex(where: { $0.id == "w-3" }) { p.chats[i].rested = Date(timeIntervalSinceNow: -1) }
        p.resume("w-3")
        #expect(wire.wrote.map { $0.trimmingCharacters(in: .newlines) } == (can.hasSuffix("continue") ? ["resume\tw-3"] : []))
    }
}
