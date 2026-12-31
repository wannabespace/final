import Testing
@testable import FinalKit

@Test func whatAnAgentDidToAChatItStartedIsANotice() {
    var c = Chat(id: "k1", cwd: "/w")
    c.apply(record: records("user", ["Fix lint"]))
    c.apply(record: records("noted", ["by", "b", "Stop asked by Pip"]))
    #expect(c.items.last?.kind == .notice && c.items.last?.text == "Stop asked by Pip" && c.items.last?.detail == "by" && c.items.last?.callID == "b")
    // What an agent set of a chat that failed leaves it failed.
    c.apply(record: record("fail", "It broke."))
    c.apply(record: records("noted", ["set", "", "Pip set the name to Login"]))
    #expect(c.endMark == "error")
    c.apply(record: records("noted", ["stop", "", "Stop sent: 3 subagents", "3"]))
    #expect(c.items.last?.text == "Stop sent: 3 subagents" && c.items.last?.detail == "stop")
    // Not one of its own: no notice.
    c.apply(record: records("noted", ["stop"]))
    #expect(c.items.last?.text == "Stop sent: 3 subagents")
}

@Test func aMessageFromTheAgentReadsUnderItsName() {
    let text = "[final] From Pip (b-1), the agent that started you; 1 of 8 messages up or across since a person spoke:\n\nKeep the column.\n\nThen go on."
    #expect(saidFrom(text)?.name == "Pip" && saidFrom(text)?.id == "b-1" && saidFrom(text)?.text == "Keep the column.\n\nThen go on.")
    #expect(queuedWords("[final] From Pip (old) (b), an agent; 1 of 8 messages up or across since a person spoke:\n\nGo on.") == "Pip (old): Go on." && queuedWords("Go on.") == "Go on.")
    #expect(saidFrom("From Pip (b), an agent; 1 of 8 messages up or across since a person spoke:\n\nhi") == nil && saidFrom("[final] From Pip:\n\nhi") == nil)
    #expect(saidFrom("[final] From  (b), an agent; x of 8 messages up or across:\n\nhi") == nil && saidFrom("[final] Subagent k1 ended") == nil)
}

@Test func anAgentsMessageAloneDoesNotGoOnPastThePersonsStop() {
    let theirs = "[final] From Pip (b), an agent; 1 of 8 messages up or across since a person spoke:\n\nand the docs"
    for (texts, stop, goes) in [([theirs], "stop\t17", false), ([theirs, "mine"], "stop\t17", true), ([theirs], "stop\t", true)] {
        var c = Chat(id: "k1", cwd: "/w")
        c.apply(record: records("user", ["go"]))
        c.apply(record: "took\t1")
        for t in texts { c.apply(record: records("queued", [t])) }
        c.apply(record: stop)
        c.apply(record: "claude\t" + #"{"type":"result","duration_ms":10,"total_cost_usd":0}"#)
        #expect(c.busy == goes && c.queue.count == texts.count)
    }
}

@MainActor @Test func aSubagentOnAnotherMachineIsSaidToBeThere() {
    let p = Project(machine: Machine(remote: Remote(address: "ssh://u@mini")!, provider: .ssh), path: "/w")
    func kid(_ id: String, _ cwd: String) -> Chat { var c = Chat(id: id, cwd: cwd); c.parent = "b"; return c }
    let far = kid("k1", "ssh://dev@rack.tail1.ts.net/srv/w.worktrees/subagent-1"), here = kid("k2", "/w.worktrees/x")
    p.chats = [Chat(id: "b", cwd: "/w"), far, here]
    #expect(p.kidOn(far) == "rack" && p.machineName(far) == "rack" && p.kidDetail(far).hasPrefix("rack · "))
    #expect(p.kidOn(here).isEmpty && p.machineName(here) == "mini")
    // Its worktree is not one of this machine's, where it would be found gone.
    #expect(!far.inWorktree && here.inWorktree)
    #expect(rowPlace(far, Arrangement(), many: false, machine: "mini") == "rack · w · subagent-1")
    #expect(rowPlace(kid("k3", "ssh://dev@rack/srv/w"), Arrangement(), many: false, machine: nil) == "rack · w")
}

@MainActor @Test func whatIsAskedOfASubagentOnASilentMachineGoesThroughItsAgentsServer() {
    let far = Project(machine: Machine(remote: Remote(address: "ssh://u@mini")!, provider: .ssh), path: "/w")
    let own = Project(machine: Machine(remote: Remote(address: "ssh://dev@rack")!, provider: .ssh), path: "/srv/w")
    var copy = Chat(id: "k", cwd: "ssh://dev@rack/srv/w"), k = Chat(id: "k", cwd: "/srv/w")
    copy.busy = true; k.busy = true
    far.chats = [copy]; own.chats = [k]
    own.through = { id in far.passes(id) ? far : nil }
    // Neither is in reach: it waits for its own.
    own.archive("k")
    #expect(own.outbox == ["archive\tk\n"] && far.outbox.isEmpty)
    far.state = .joined
    own.interrupt("k")
    #expect(far.outbox == ["stop\tk\n"] && own.outbox == ["archive\tk\n"])
    let said = own.chat("k")!
    #expect(!said.busy && !said.stopping && said.items.last?.text == "Not reached: it may still work on rack.")
    own.unarchive("k")
    #expect(far.outbox.last == "unarchive\tk\n")
}

@Test func aStopIsOverWithTheTurnOfAChatThatIsOnlyARow() {
    var c = Chat(id: "k", cwd: "/w")
    func row(_ busy: String) -> String { records("list", ["/w", "t", "", "", "", "0", "b", "", "0", "0", busy] + Array(repeating: "", count: listFields - 11)) }
    c.apply(record: row("yes"))
    c.stopping = true
    c.apply(record: row("yes"))
    #expect(c.stopping)
    c.apply(record: row(""))
    #expect(!c.stopping)
}

@MainActor @Test func aStoppedSubagentIsNotShownAsDoneAndAMissingAgentIsTriedWithNoSecondMessage() {
    var c = Chat(id: "k1", cwd: "/w")
    c.apply(record: records("user", ["go"]))
    c.apply(record: record("stopped", ""))
    c.unread = true
    #expect(c.stoppedShort && c.kidState == "stopped")
    c.unread = false
    #expect(!c.stoppedShort)
    var d = Chat(id: "c1", cwd: "/w")
    d.apply(record: records("user", ["hello"]))
    d.apply(record: record("fail", "Codex is not installed on this machine."))
    let p = Project(machine: Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), path: "/w")
    p.chats = [d]
    p.again("c1")
    #expect(p.outbox == ["resume\tc1\n"])
}
