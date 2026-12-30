import Testing
@testable import FinalKit

/// The chat of chat/fork_tests.blood's `forked_app`: a message, a reply, a message, a reply.
private func forked() -> Chat {
    var c = Chat(id: "c1", cwd: "/r/proj.worktrees/fix")
    c.name = "Fix the login"
    c.pick = "opus"
    c.items = [
        Item(kind: .user, text: "fix the login, it fails on **every** second try"),
        Item(kind: .assistant, text: "The login fails because the session cookie expires before the redirect lands; I moved the check after it."),
        Item(kind: .user, text: "now add a test"),
        Item(kind: .assistant, text: "Added a test."),
    ]
    for k in c.items.indices { c.items[k].id = k }
    return c
}

@Test func aForkIsACopyWithoutTheMessagesAfterItsPoint() {
    let c = forked()
    #expect(c.lastReply == 3 && c.fork() == 0 && c.fork(at: 1) == 1)
    // Not from a message, and Edit in New Chat not from a reply.
    #expect(c.fork(at: 0) == nil && c.editFork(at: 1) == nil)
    let e = c.editFork(at: 2)
    #expect(e?.after == 1 && e?.text == "now add a test")
    // Before the first message there is nothing to copy, but when earlier turns are not held here.
    let first = c.editFork(at: 0)
    #expect(first != nil && first?.after == nil)
    var p = forked()
    p.earlier = 4
    #expect(p.editFork(at: 0)?.after == 2)
    // While a turn runs, its own reply is no point to fork from; the earlier ones are.
    var r = forked()
    r.items += [Item(kind: .user, text: "and the docs"), Item(kind: .assistant, text: "Writing them now.")]
    r.busy = true
    #expect(!r.forksAt(5) && r.lastReply == 3 && r.fork() == 1)
}

@MainActor @Test func aForkOpensAtOnceAndItsServerMakesIt() {
    let p = Project(machine: Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), path: "/r/proj")
    p.chats.append(forked())
    let new = p.fork("c1", after: 1, place: "/r/proj.worktrees/fix")!
    #expect(p.outbox.contains(records("fork\t\(new)\t/r/proj.worktrees/fix", ["c1", "1"]) + "\n"))
    #expect(p.chat(new)?.title == "Fork of Fix the login" && p.chat(new)?.whole == false && p.chat(new)?.pick == "opus")
}

@Test func aCopyBeginsItsOwnSession() {
    var c = forked()
    c.session = "s1"
    c.meter.turns = 2
    c.meter.context = 900
    c.apply(record: records("origin", ["c0", "Fix", "session"]))
    #expect(c.session.isEmpty && c.title == "Fork of Fix" && c.meter.turns == 0 && c.meter.context == 900)
}

@Test func theOriginRecordIsReadAsTheMacReadsIt() {
    var c = Chat(id: "f1", cwd: "/w")
    c.apply(record: records("origin", ["c1", "Fix", "session"]))
    #expect(c.forkedFrom == Origin(id: "c1", title: "Fix", kind: "session"))
}

@Test func forkIsOnOnceAChatHasAWholeReply() {
    #expect(slashOn(forked())["fork"] == "Fork Chat")
    var c = Chat(id: "a", cwd: "/p")
    c.items = [Item(kind: .user, text: "hi")]
    c.busy = true
    #expect(slashOn(c)["fork"] == nil)
}
