package com.wannabespace.finalapp.kit

import kotlin.test.Test

class KidsTests {
    @Test fun whatAnAgentDidToAChatItStartedIsANotice() {
        var c = Chat("k1", "/w")
        c.applyRecord(records("user", listOf("Fix lint")))
        c.applyRecord(records("noted", listOf("by", "b", "Stop asked by Pip")))
        expect(c.items.lastOrNull()?.kind == Kind.Notice && c.items.lastOrNull()?.text == "Stop asked by Pip" && c.items.lastOrNull()?.detail == "by" && c.items.lastOrNull()?.callID == "b")
        c.applyRecord(records("noted", listOf("stop", "", "Stop sent: 3 subagents", "3")))
        expect(c.items.lastOrNull()?.text == "Stop sent: 3 subagents" && c.items.lastOrNull()?.detail == "stop")
        // Not one of its own: no notice.
        c.applyRecord(records("noted", listOf("stop")))
        expect(c.items.lastOrNull()?.text == "Stop sent: 3 subagents")
    }

    @Test fun aMessageFromTheAgentReadsUnderItsName() {
        val text = "[final] From Pip, the agent that started you:\n\nKeep the column.\n\nThen go on."
        expect(saidFrom(text) == ("Pip" to "Keep the column.\n\nThen go on."))
        expect(saidFrom("[final] From the chat that started you:\n\nGo on.")?.first == "")
        expect(saidFrom("From Pip, the agent that started you:\n\nhi") == null && saidFrom("[final] From Pip:\n\nhi") == null)
        expect(saidFrom("[final] From , the agent that started you:\n\nhi") == null && saidFrom("[final] Subagent k1 ended") == null)
    }
}
