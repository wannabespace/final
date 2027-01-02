import Foundation
import Testing
@testable import FinalKit

private let row = "w-3\tlist\t\"/w\"\t\"Fix the login\"\t\"opus\"\t\"opus\"\t\"\"\t\"0\"\t\"\"\t\"\"\t\"1\"\t\"1\"\t\"\"\t\"\"\t\"yes\"\t\"7\"\t\"\"\t\"\"\t\"2\"\t\"5000\"\t\"200000\"\t\"1200\"\t\"800\"\t\"9000\"\t\"4000\"\t\"3\"\t\"0.41\"\t\"yes\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\""

/// A link that keeps what is written to it, and whether it was closed.
private final class Wire: Exec, @unchecked Sendable {
    let output = AsyncStream<Output> { _ in }
    var wrote: [String] = [], closed = false
    func write(_ text: String) { wrote.append(text) }
    func close() { closed = true }
    /// The parts of the messages written.
    var sent: [[String]] { wrote.filter { $0.hasPrefix("send\t") }.map { decodeAll(fields($0.trimmingCharacters(in: .newlines), 4)[3]) } }
}

/// The app as one launch of it: a project over the file the last one left.
@MainActor private func launch(_ store: URL?) -> Project { Project(machine: Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), path: "/w", store: store) }

/// The link made: the server's rows, and chat w-3's log once it is asked for.
@MainActor private func join(_ p: Project, rows: Bool = true, log: [String]? = nil) -> Wire {
    let wire = Wire()
    p.channel = wire
    p.state = .joined
    p.rejoin()
    p.flush()
    if rows { p.receive(row) }
    p.settle()
    if let log { for r in [record("open", "")] + log + [record("shown", "")] { p.receive("w-3\t" + r) } }
    return wire
}

private func scratch() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("unsent-\(UUID().uuidString)/w.json") }

@MainActor @Test func aMessageWrittenWithNoLinkOutlivesTheAppAndGoesOnce() throws {
    let store = scratch(), dir = store.deletingLastPathComponent()
    defer { try? FileManager.default.removeItem(at: dir) }
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let picture = dir.appendingPathComponent("a.png")
    try Data([1, 2, 3]).write(to: picture)
    let first = launch(store)
    _ = join(first, log: [record("user", "go"), "stopped\t"])
    first.state = .connecting("Lost")
    first.send("w-3", text: "look", images: [picture.path])
    first.again("w-3")
    #expect(first.chat("w-3")?.unsent.map(\.text) == ["look"] && first.chat("w-3")?.busy == false)
    // The app ends, and starts with no link yet.
    let next = launch(store)
    #expect(next.chat("w-3")?.unsent.first?.images == [picture.path] && next.chat("w-3")?.blank == false)
    let wire = join(next)
    #expect(wire.sent.isEmpty && next.chat("w-3")?.unsent.count == 1)
    next.show("w-3")
    for r in [record("open", ""), record("user", "go"), record("shown", "")] { next.receive("w-3\t" + r) }
    #expect(wire.sent == [["look", picture.path]] && wire.wrote.contains("image\ta.png\tAQID\n"))
    next.receive("w-3\t" + records("user", ["look", "/m/a.png"]))
    #expect(next.chat("w-3")?.unsent.isEmpty == true && !FileManager.default.fileExists(atPath: store.path))
    #expect(join(launch(store), log: []).sent.isEmpty)
}

/// Handed to a link as the app ended: only the chat's log says whether it goes again.
@MainActor @Test func aMessageHandedOverAsTheAppEndedGoesByTheLogAlone() throws {
    for arrived in [true, false] {
        let store = scratch()
        try FileManager.default.createDirectory(at: store.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: store.deletingLastPathComponent()) }
        let first = launch(store)
        let was = join(first, log: [record("user", "go")])
        first.send("w-3", text: "go")
        #expect(was.sent == [["go"]])
        let next = launch(store)
        #expect(next.chat("w-3")?.unsent.first?.lot == .given)
        let wire = join(next, log: [record("user", "go")] + (arrived ? [record("user", "go")] : []))
        #expect(wire.sent == (arrived ? [] : [["go"]]))
    }
}

/// A new chat's first message brings its chat back, with what makes it; removed, neither is ever sent.
@MainActor @Test func aNewChatsMessageComesBackWithItsChatAndCanBeRemoved() throws {
    let store = scratch()
    try FileManager.default.createDirectory(at: store.deletingLastPathComponent(), withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: store.deletingLastPathComponent()) }
    let first = launch(store), id = first.newID()
    first.send(id, cwd: "/w.worktrees/a", text: "build it", pick: "codex:gpt-6")
    first.send(id, text: "and test it")
    let next = launch(store)
    #expect(next.chat(id)?.cwd == "/w.worktrees/a" && next.chat(id)?.pick == "codex:gpt-6" && next.chat(id)?.title == "build it")
    var back = ""
    next.gaveBack = { _, it in back = it.text }
    next.unsend(id, 1, edit: true)
    #expect(back == "and test it" && next.chat(id)?.unsent.map(\.text) == ["build it"])
    let wire = join(next, rows: false)
    #expect(wire.wrote.filter { $0.contains(id) } == [records("pick\t\(id)\t/w.worktrees/a", ["codex:gpt-6"]) + "\n", records("send\t\(id)\t/w.worktrees/a", ["build it"]) + "\n"])
    #expect(next.chat(id)?.busy == true)
    let other = launch(nil), lone = other.newID()
    other.send(lone, text: "no", pick: "opus")
    other.unsend(lone, 0, edit: false)
    #expect(other.chat(lone) == nil && other.outbox.isEmpty)
}

@MainActor @Test func retrySendsWhatFailedWithItsPictures() {
    for (last, want) in [(["see", "/m/.final/images/b.png"], ["see", "/m/.final/images/b.png"]), (["", "/m/.final/images/b.png"], ["", "/m/.final/images/b.png"])] {
        let p = launch(nil)
        let wire = join(p, log: [record("user", "before"), records("user", last), records("fail", ["It broke", "x"])])
        p.again("w-3")
        #expect(wire.sent == [want])
    }
}

@MainActor @Test func aWorktreeThatIsNotMadeSaysWhy() async {
    let p = launch(nil)
    p.machine.canned = { _ in "fatal: not a valid object name: 'HEAD'\n" }
    #expect(await p.newTree("a", for: "n") == nil)
    #expect(p.unmade["n"] == "fatal: not a valid object name: 'HEAD'" && p.making.isEmpty)
    p.machine.canned = { _ in "Preparing worktree\nfinal-made\t/w.worktrees/a\n" }
    #expect(await p.newTree("a", for: "n") == "/w.worktrees/a" && p.unmade["n"] == nil)
}

/// A joined link is asked anew: its old rows count for nothing, and a turn that ended meanwhile is news once,
/// unseen in the rows and by no live end.
@MainActor @Test func aBackgroundCheckLooksAgainAtAJoinedLink() {
    let p = launch(nil), wire = join(p, log: [record("user", "go")])
    var ends = 0
    p.finished = { _ in ends += 1 }
    #expect(p.looked)
    p.lookAgain()
    #expect(!p.looked && wire.closed)
    let was = p.chat("w-3")?.unread
    p.channel = Wire()
    p.rejoin()
    p.receive(row.replacingOccurrences(of: "\"1\"\t\"1\"\t\"\"\t\"\"", with: "\"1\"\t\"1\"\t\"\"\t\"yes\""))
    p.settle()
    #expect(p.looked && was == false && p.chat("w-3")?.unread == true && ends == 0)
    // One that had failed is waited for too.
    p.loop = Task {}
    p.state = .failed("no", lasting: false)
    p.fails = 3
    p.lookAgain()
    #expect(!p.looked)
}

@Test func theWindowIsKnownDuringATurn() {
    var c = Chat(id: "c", cwd: "/w")
    c.apply(record: record("user", "go"))
    c.apply(record: "claude\t" + #"{"type":"assistant","message":{"usage":{"input_tokens":90,"output_tokens":10,"context_window":400},"content":[]}}"#)
    #expect(c.busy && c.meter.context == 100 && c.meter.window == 400)
}

@Test func anotherClisModelLeavesTheAccountBehind() {
    var c = Chat(id: "c", cwd: "/w")
    for r in [record("pick", "opus"), record("account", "2"), record("pick", "sonnet")] { c.apply(record: r) }
    #expect(c.account == "2")
    c.apply(record: record("pick", "codex:gpt-6"))
    #expect(c.account == "")
}

/// The sign-ins to choose from, the one a new chat takes, and a started chat put on another.
@MainActor @Test func anAccountIsPickedForAChat() {
    let p = launch(nil), wire = join(p, log: [record("user", "go")])
    let own = p.chat("w-3")?.agent ?? .claude
    #expect(p.accountsFor(own).isEmpty)
    p.accounts = [Account(id: "", name: "a@x.y"), Account(id: "2", name: "b@x.y"), Account(id: "3", name: "A@x.y"), Account(agent: .codex, id: "", name: "")]
    #expect(p.accountsFor(.claude).map(\.id) == ["", "2"] && p.accountsFor(.codex).isEmpty)
    p.useAccount("w-3", .claude, "2")
    #expect(wire.wrote.last == "account\tw-3\t/w\t\"2\"\n" && p.accountOf("w-3", .claude) == "2")
    let id = p.newID()
    p.send(id, text: "hi", pick: "opus")
    #expect(wire.wrote.suffix(3) == ["pick\t\(id)\t/w\t\"opus\"\n", "account\t\(id)\t/w\t\"2\"\n", "send\t\(id)\t/w\t\"hi\"\n"])
    // At its limit, a new chat takes the other.
    var l = Limits(agent: .claude)
    l.via = "2"
    l.windows = [LimitWindow(name: "five_hour", used: 100)]
    p.limits = [l]
    #expect(p.nextAccount(.claude) == "")
}
