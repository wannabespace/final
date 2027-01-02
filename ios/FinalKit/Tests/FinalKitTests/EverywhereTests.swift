import Testing
import Foundation
@testable import FinalKit

/// The Mac's own `list_line` for a chat (machines/ties_tests.blood has the same line).
private let macList = "x\tlist\t\"/w/r.worktrees/fix\"\t\"Fix it\"\t\"opus\"\t\"claude-opus\"\t\"\"\t\"0\"\t\"\"\t\"\"\t\"1700000000000000000\"\t\"1699999999000000000\"\t\"\"\t\"yes\"\t\"yes\"\t\"3\"\t\"error\"\t\"Failed: boom\"\t\"2\"\t\"100\"\t\"1000\"\t\"500\"\t\"50\"\t\"3000\"\t\"0\"\t\"0\"\t\"0.25\"\t\"yes\"\t\"Shall I retry?\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\""

@Test func aListLineReadsAsTheMacsRow() {
    var c = Chat(id: "x", cwd: "")
    c.apply(record: fields(macList, 2)[1])
    #expect(!c.whole && c.cwd == "/w/r.worktrees/fix" && c.title == "Fix it" && c.pick == "opus" && c.model == "claude-opus")
    #expect(c.unread && !c.busy && c.failed && c.ended == "Failed: boom")
    #expect(c.meter.turns == 2 && c.meter.context == 100 && c.meter.window == 1000 && c.meter.tokens == 500 && c.meter.cached == 50 && c.meter.ms == 3000)
    #expect(c.meter.cost == 0.25 && c.meter.priced)
    #expect(c.active == Date(timeIntervalSince1970: 1.7e9) && c.started == Date(timeIntervalSince1970: 1.699999999e9))
    #expect(c.home == "/w/r" && whereFrom(c, machine: "mini") == "mini · r")
    #expect(whereFrom(Chat(id: "y", cwd: "/w/site"), machine: "box") == "box · site")
}

private func row(_ id: String, _ cwd: String, busy: Bool, unread: Bool) -> String {
    var p = Array(repeating: "", count: listFields)
    p[0] = cwd; p[1] = "Chat " + id; p[10] = busy ? "yes" : ""; p[11] = unread ? "yes" : ""
    p[8] = "1700000000000000000"
    return id + "\t" + records("list", p)
}

@MainActor @Test func aMachinesEveryChatComesAsRowsAndRingsAsATurnEnds() {
    let m = Machine(remote: Remote(address: "ssh://mini")!, provider: .ssh)
    let p = Project(machine: m, path: "*")
    var ended: [String] = []
    p.finished = { ended.append($0.id) }
    p.receive(row("a", "/w/r", busy: true, unread: false))
    p.receive(row("b", "/w/s.worktrees/x", busy: false, unread: false))
    #expect(p.chats.map(\.cwd) == ["/w/r", "/w/s.worktrees/x"])
    #expect(p.chats[0].busy && !p.chats[0].whole && p.chats[0].items.isEmpty)
    // Its turn ends: the row says it is unseen, and it rings once.
    p.receive(row("a", "/w/r", busy: false, unread: true))
    #expect(ended == ["a"] && p.chats[0].unread && !p.chats[0].busy)
    // Seen in a window: the row comes again, read.
    p.receive(row("a", "/w/r", busy: false, unread: false))
    #expect(!p.chats[0].unread && ended == ["a"])
}
