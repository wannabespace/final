import Testing
@testable import FinalKit

/// The chat of fork_tests.blood's `forked_app`: a message, a reply, a message, a reply.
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

@Test func aForksHandOverNamesItsOriginItsTranscriptAndThePoint() {
    let c = forked()
    #expect(firstWords("The login fails because the session cookie expires before the redirect lands", 60) == "The login fails because the session cookie expires before")
    #expect(firstWords("fix the login, it fails on **every** second try", 60) == "fix the login, it fails on every second try")
    #expect(firstWords("abcdefghij", 4) == "abcd")
    let h = c.forkHandoff(at: 1, pathThere: c.cwd)
    #expect(h.hasPrefix("Continue from our previous chat, \"Fix the login\", as it stood after the reply that begins \"The login fails because the session cookie expires before\"."))
    #expect(h.contains("~/.final/chats/-r-proj-worktrees-fix/c1.md: read it up to there, leave out what came after, then go on from that point."))
    let e = c.editHandoff(at: 2, pathThere: c.cwd)
    #expect(e.contains("just before my message that begins \"now add a test\"") && e.hasSuffix("go on from that point.\n\nnow add a test"))
}

@Test func aForkFromTheEndKeepsItsContextWhereItsAgentForksASession() {
    let c = forked()
    #expect(c.lastReply == 3)
    let end = c.fork(at: nil, pathThere: c.cwd)
    #expect(end?.0 == Origin(id: "c1", title: "Fix the login", kind: "session") && end?.1 == "")
    #expect(end?.0.words == "Forked from Fix the login · keeps its context")
    // From an earlier reply, from a folder that is gone, or on Grok: its transcript, named in the draft.
    #expect(c.fork(at: 1, pathThere: c.cwd)?.0.kind == "transcript" && c.fork(at: 1, pathThere: c.cwd)?.1 == c.forkHandoff(at: 1, pathThere: c.cwd))
    #expect(c.fork(at: nil, pathThere: c.cwd, gone: true)?.0.kind == "transcript")
    var g = forked()
    g.pick = "grok:grok-4.7"
    #expect(g.fork(at: nil, pathThere: g.cwd)?.1 == g.forkHandoff(at: 3, pathThere: g.cwd))
    var y = forked()
    y.pick = "agy:gemini-helium"
    #expect(y.fork(at: nil, pathThere: y.cwd)?.0.kind == "session")
    // Not from a message, and Edit in New Chat not from a reply.
    #expect(c.fork(at: 0, pathThere: c.cwd) == nil && c.editFork(at: 1, pathThere: c.cwd) == nil)
    #expect(c.editFork(at: 2, pathThere: c.cwd)?.1 == c.editHandoff(at: 2, pathThere: c.cwd))
    // While a turn runs, its own reply is no point to fork from; the earlier ones are.
    var r = forked()
    r.items += [Item(kind: .user, text: "and the docs"), Item(kind: .assistant, text: "Writing them now.")]
    r.busy = true
    #expect(!r.forksAt(5) && r.forksAt(3) && r.lastReply == 3)
    #expect(r.fork(at: nil, pathThere: r.cwd)?.0.kind == "transcript")
}

@MainActor @Test func aForkSaysWhereItCameFromBeforeItsFirstMessage() {
    let p = Project(machine: Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), path: "/r/proj")
    p.send("f1", cwd: "/r/proj.worktrees/fix", text: "and the docs", pick: "opus", origin: Origin(id: "c1", title: "Fix the login", kind: "session"))
    #expect(p.outbox.contains(records("origin\tf1\t/r/proj.worktrees/fix", ["c1", "Fix the login", "session"]) + "\n"))
    let pick = p.outbox.firstIndex { $0.hasPrefix("pick\t") }, origin = p.outbox.firstIndex { $0.hasPrefix("origin\t") }, send = p.outbox.firstIndex { $0.hasPrefix("send\t") }
    #expect(pick! < origin! && origin! < send!)
    #expect(p.chat("f1")?.title == "Fork of Fix the login")
    // Said once: the next message says nothing of it.
    p.outbox.removeAll()
    p.send("f1", text: "more", origin: Origin(id: "c1", title: "Fix the login", kind: "session"))
    #expect(!p.outbox.contains { $0.hasPrefix("origin\t") })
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
