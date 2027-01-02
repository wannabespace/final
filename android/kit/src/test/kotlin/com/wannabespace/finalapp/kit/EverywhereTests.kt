package com.wannabespace.finalapp.kit

import java.time.Instant
import kotlin.test.Test

class EverywhereTests {
    // The Mac's own `list_line` for a chat (machines/ties_tests.blood has the same line).
    private val macList = "x\tlist\t\"/w/r.worktrees/fix\"\t\"Fix it\"\t\"opus\"\t\"claude-opus\"\t\"\"\t\"0\"\t\"\"\t\"\"\t\"1700000000000000000\"\t\"1699999999000000000\"\t\"\"\t\"yes\"\t\"yes\"\t\"3\"\t\"error\"\t\"Failed: boom\"\t\"2\"\t\"100\"\t\"1000\"\t\"500\"\t\"50\"\t\"3000\"\t\"0\"\t\"0\"\t\"0.25\"\t\"yes\"\t\"Shall I retry?\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\""

    @Test fun aListLineReadsAsTheMacsRow() {
        var c = Chat("x", "")
        c.applyRecord(fields(macList, 2)[1])
        expect(!c.whole && c.cwd == "/w/r.worktrees/fix" && c.title == "Fix it" && c.pick == "opus" && c.model == "claude-opus")
        expect(c.unread && !c.busy && c.failed && c.ended == "Failed: boom")
        expect(c.meter.turns == 2 && c.meter.context == 100L && c.meter.window == 1000L && c.meter.tokens == 500L && c.meter.cached == 50L && c.meter.ms == 3000L)
        expect(c.meter.cost == 0.25 && c.meter.priced)
        expect(c.active == Instant.ofEpochSecond(1_700_000_000) && c.started == Instant.ofEpochSecond(1_699_999_999))
        expect(c.home == "/w/r" && whereFrom(c, machine = "mini") == "mini · fix")
        expect(whereFrom(Chat("y", "/w/site"), machine = "box") == "box · site")
    }

    private fun row(id: String, cwd: String, busy: Boolean, unread: Boolean): String {
        val p = MutableList(LIST_FIELDS) { "" }
        p[0] = cwd; p[1] = "Chat " + id; p[10] = if (busy) "yes" else ""; p[11] = if (unread) "yes" else ""
        p[8] = "1700000000000000000"
        return id + "\t" + records("list", p)
    }

    @Test fun aMachinesEveryChatComesAsRowsAndRingsAsATurnEnds() {
        val m = Machine(Remote.of("ssh://mini")!!, Provider.Ssh)
        val p = Project(m, "*")
        val ended = mutableListOf<String>()
        p.finished = { ended += it.id }
        p.receive(row("a", "/w/r", busy = true, unread = false))
        p.receive(row("b", "/w/s.worktrees/x", busy = false, unread = false))
        expect(p.chats.map { it.cwd } == listOf("/w/r", "/w/s.worktrees/x"))
        expect(p.chats[0].busy && !p.chats[0].whole && p.chats[0].items.isEmpty())
        // Its turn ends: the row says it is unseen, and it rings once.
        p.receive(row("a", "/w/r", busy = false, unread = true))
        expect(ended == listOf("a") && p.chats[0].unread && !p.chats[0].busy)
        // Seen in a window: the row comes again, read.
        p.receive(row("a", "/w/r", busy = false, unread = false))
        expect(!p.chats[0].unread && ended == listOf("a"))
    }
}
