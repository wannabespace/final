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
    let text = "[final] From Pip, the agent that started you:\n\nKeep the column.\n\nThen go on."
    #expect(saidFrom(text)?.name == "Pip" && saidFrom(text)?.text == "Keep the column.\n\nThen go on.")
    #expect(saidFrom("[final] From the chat that started you:\n\nGo on.")?.name == "")
    #expect(saidFrom("From Pip, the agent that started you:\n\nhi") == nil && saidFrom("[final] From Pip:\n\nhi") == nil)
    #expect(saidFrom("[final] From , the agent that started you:\n\nhi") == nil && saidFrom("[final] Subagent k1 ended") == nil)
}
