package com.wannabespace.finalapp.kit

import kotlin.test.Test

class KidsTests {
    @Test fun whatAnAgentDidToAChatItStartedIsANotice() {
        var c = Chat("k1", "/w")
        c.applyRecord(records("user", listOf("Fix lint")))
        c.applyRecord(records("noted", listOf("by", "b", "Stop asked by Pip")))
        expect(c.items.lastOrNull()?.kind == Kind.Notice && c.items.lastOrNull()?.text == "Stop asked by Pip" && c.items.lastOrNull()?.detail == "by" && c.items.lastOrNull()?.callID == "b")
        // What an agent set of a chat that failed leaves it failed.
        c.applyRecord(record("fail", "It broke."))
        c.applyRecord(records("noted", listOf("set", "", "Pip set the name to Login")))
        expect(c.endMark == "error")
        c.applyRecord(records("noted", listOf("stop", "", "Stop sent: 3 subagents", "3")))
        expect(c.items.lastOrNull()?.text == "Stop sent: 3 subagents" && c.items.lastOrNull()?.detail == "stop")
        // Not one of its own: no notice.
        c.applyRecord(records("noted", listOf("stop")))
        expect(c.items.lastOrNull()?.text == "Stop sent: 3 subagents")
    }

    @Test fun aMessageFromTheAgentReadsUnderItsName() {
        val text = "[final] From Pip (b-1), the agent that started you; 1 of 8 messages up or across since a person spoke:\n\nKeep the column.\n\nThen go on."
        expect(saidFrom(text) == FromAgent("Pip", "b-1", "Keep the column.\n\nThen go on."))
        expect(queuedWords("[final] From Pip (old) (b), an agent; 1 of 8 messages up or across since a person spoke:\n\nGo on.") == "Pip (old): Go on." && queuedWords("Go on.") == "Go on.")
        expect(saidFrom("From Pip (b), an agent; 1 of 8 messages up or across since a person spoke:\n\nhi") == null && saidFrom("[final] From Pip:\n\nhi") == null)
        expect(saidFrom("[final] From  (b), an agent; x of 8 messages up or across:\n\nhi") == null && saidFrom("[final] Subagent k1 ended") == null)
    }

    // The twin of chat/subagent_questions_tests.blood: a subagent's question in its agent's chat.
    @Test fun aSubagentsQuestionWaitsInItsAgentsChatAndIsAnsweredThere() {
        val p = Project(Machine(Remote.of("ssh://u@h")!!, Provider.Ssh), "/w")
        val done = "claude\t" + """{"type":"result","duration_ms":1000}"""
        p.chats = listOf(Chat("b", "/w"), Chat("k", "/w", parent = "b", name = "Drop the column", asksAs = "Drop it or keep it?"))
        val asked = listOf("Drop it or keep it?", "Drop it or keep it?", "Drop it\nKeep it")
        p.receive("b\t" + records("bot", listOf("Iris", "7")))
        p.receive("b\t" + records("wake", listOf("Asked: Drop the column", "", "p", "", "k:9")))
        p.receive("b\t" + records("asks", listOf("k:9", "waits", "", "") + asked))
        expect(!p.needsYou(p.chat("b")!!))
        p.receive("b\t$done")
        val ask = p.chat("b")!!.asks[0]
        expect(p.chat("b")!!.items[0].callID == "k:9" && p.takes(ask) && ask.qs[0].choices == listOf("Drop it", "Keep it"))
        // The agent's chat needs the person, not the subagent's, and says what is asked.
        expect(p.needsYou(p.chat("b")!!) && !p.needsYou(p.chat("k")!!) && p.asksNow(p.chat("b")!!) == "Drop the column asks: Drop it or keep it?")
        // Answered here, it takes no second answer while the first is on its way.
        p.send("k", "Keep it")
        expect(!p.takes(ask) && !p.needsYou(p.chat("b")!!.copy(unread = false)))
        p.receive("b\t" + records("asks", listOf("k:9", "agent", "Rename it", "") + asked))
        expect(p.chat("b")!!.asks.size == 1 && p.chat("b")!!.asks[0].answered("Iris") == "Iris answered: Rename it")
    }

    @Test fun anAgentsMessageAloneDoesNotGoOnPastThePersonsStop() {
        val theirs = "[final] From Pip (b), an agent; 1 of 8 messages up or across since a person spoke:\n\nand the docs"
        for ((texts, stop, goes) in listOf(Triple(listOf(theirs), "stop\t17", false), Triple(listOf(theirs, "mine"), "stop\t17", true), Triple(listOf(theirs), "stop\t", true))) {
            val c = Chat("k1", "/w")
            c.applyRecord(records("user", listOf("go")))
            c.applyRecord("took\t1")
            for (t in texts) c.applyRecord(records("queued", listOf(t)))
            c.applyRecord(stop)
            c.applyRecord("claude\t" + """{"type":"result","duration_ms":10,"total_cost_usd":0}""")
            expect(c.busy == goes && c.queue.size == texts.size)
        }
    }

    @Test fun aSubagentOnAnotherMachineIsSaidToBeThere() {
        val p = Project(Machine(Remote.of("ssh://u@mini")!!, Provider.Ssh), "/w")
        val far = Chat("k1", "ssh://dev@rack.tail1.ts.net/srv/w.worktrees/subagent-1", parent = "b")
        val here = Chat("k2", "/w.worktrees/x", parent = "b")
        p.chats = listOf(Chat("b", "/w"), far, here)
        expect(p.kidOn(far) == "rack" && p.machineName(far) == "rack" && p.kidDetail(far).startsWith("rack · "))
        expect(p.kidOn(here).isEmpty() && p.machineName(here) == "mini")
        // Its worktree is not one of this machine's, where it would be found gone.
        expect(!far.inWorktree && here.inWorktree)
        expect(rowPlace(far, Arrangement(), many = false, machine = "mini") == "rack · subagent-1")
        expect(rowPlace(Chat("k3", "ssh://dev@rack/srv/w"), Arrangement(), many = false, machine = null) == "rack · w")
        // A row not opened says how its last turn ended.
        expect(Chat("k4", "/w", whole = false, ends = "error", endedAs = "Failed: rack is gone.").kidNow == "Failed: rack is gone.")
        expect(Chat("k5", "/w", whole = false, endedAs = "Finished").kidNow == "")
    }

    @Test fun whatIsAskedOfASubagentOnASilentMachineGoesThroughItsAgentsServer() {
        val far = Project(Machine(Remote.of("ssh://u@mini")!!, Provider.Ssh), "/w")
        val own = Project(Machine(Remote.of("ssh://dev@rack")!!, Provider.Ssh), "/srv/w")
        far.chats = listOf(Chat("k", "ssh://dev@rack/srv/w", busy = true))
        own.chats = listOf(Chat("k", "/srv/w", busy = true))
        own.through = { id -> if (far.passes(id)) far else null }
        // Neither is in reach: it waits for its own.
        own.archive("k")
        expect(own.outbox == listOf("archive\tk\n") && far.outbox.isEmpty())
        far.state = LinkState.Joined
        own.interrupt("k")
        expect(far.outbox == listOf("stop\tk\n") && own.outbox == listOf("archive\tk\n"))
        val said = own.chat("k")!!
        expect(!said.busy && !said.stopping && said.items.last().text == "Not reached: it may still work on rack.")
        own.unarchive("k")
        expect(far.outbox.last() == "unarchive\tk\n")
    }

    @Test fun aStopIsOverWithTheTurnOfAChatThatIsOnlyARow() {
        val c = Chat("k", "/w")
        fun row(busy: String) = records("list", listOf("/w", "t", "", "", "", "0", "b", "", "0", "0", busy) + List(LIST_FIELDS - 11) { "" })
        c.applyRecord(row("yes"))
        c.stopping = true
        c.applyRecord(row("yes"))
        expect(c.stopping)
        c.applyRecord(row(""))
        expect(!c.stopping)
    }

    @Test fun aStoppedSubagentIsNotShownAsDoneAndAMissingAgentIsTriedWithNoSecondMessage() {
        val c = Chat("k1", "/w")
        c.applyRecord(records("user", listOf("go")))
        c.applyRecord(record("stopped", ""))
        c.unread = true
        expect(c.stoppedShort && c.kidState == "stopped")
        c.unread = false
        expect(!c.stoppedShort)
        val d = Chat("c1", "/w")
        d.applyRecord(records("user", listOf("hello")))
        d.applyRecord(record("fail", "Codex is not installed on this machine."))
        val p = Project(Machine(Remote.of("ssh://u@h")!!, Provider.Ssh), "/w")
        p.chats = listOf(d)
        p.again("c1")
        expect(p.outbox == listOf("resume\tc1\n"))
    }
}
