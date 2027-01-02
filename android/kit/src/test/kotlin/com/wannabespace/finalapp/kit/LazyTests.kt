package com.wannabespace.finalapp.kit

import java.io.File
import java.time.Instant
import kotlin.test.Test

class LazyTests {
    // A `list` line as server/chats/records.blood's `list_line` writes it: the row of a chat whose last turn
    // failed, unseen, with its meter.
    private val row = "w-3\tlist\t\"/w\"\t\"Fix the login\"\t\"claude-opus-4-5\"\t\"claude-opus-4-5-20251101\"\t\"\"\t\"0\"\t\"\"\t\"\"\t\"1700000000000000000\"\t\"1690000000000000000\"\t\"\"\t\"yes\"\t\"yes\"\t\"7\"\t\"error\"\t\"Failed: boom\"\t\"2\"\t\"5000\"\t\"200000\"\t\"1200\"\t\"800\"\t\"9000\"\t\"4000\"\t\"3\"\t\"0.41\"\t\"yes\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\""

    private fun project(): Project = Project(Machine(Remote.of("ssh://u@h")!!, Provider.Ssh), "/w")

    private fun claude(json: String): String = "claude\t" + json

    @Test fun aListRecordIsTheRowAlone() {
        var c = Chat("w-3", "")
        c.applyRecord(fields(row, 2)[1])
        expect(!c.whole && c.items.isEmpty() && c.size == 7 && !c.blank)
        expect(c.cwd == "/w" && c.title == "Fix the login" && c.pick == "claude-opus-4-5")
        expect(c.unread && !c.busy && c.failed && c.hasAsked && c.kidState == "failed")
        expect(c.ended == "Failed: boom")
        expect(c.active == Instant.ofEpochSecond(1_700_000_000) && c.started == Instant.ofEpochSecond(1_690_000_000))
        expect(c.meter.turns == 2 && c.meter.context == 5000L && c.meter.window == 200000L && c.meter.tokens == 1200L && c.meter.cached == 800L)
        expect(c.meter.priced && c.meter.cost == 0.41 && c.meter.ms == 9000L)
        // The question its turn ended asking.
        expect(c.asksAs == "")
        var q = Chat("w-4", "")
        q.applyRecord(fields(row.replace("\"yes\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"", "\"yes\"\t\"Want me to open a pull request?\"\t\"\"\t\"\"\t\"\"\t\"\""), 2)[1])
        expect(q.asksAs == "Want me to open a pull request?")
        // Too few parts: a broken record changes nothing.
        var d = Chat("x", "/w")
        d.applyRecord(records("list", listOf("/w", "t")))
        expect(d.whole && d.title == "New chat")
    }

    @Test fun aChatOnScreenAsksForItsLogOnce() {
        val p = project()
        p.receive(row)
        expect(p.chats.size == 1 && p.chats[0].machine == "ssh://u@h" && p.chats[0].address == "ssh://u@h/w")
        p.show("w-3")
        p.show("w-3")
        expect(p.outbox.filter { it == "open\tw-3\n" }.size == 1)
        expect(p.outbox.contains("read\tw-3\n"))
    }

    @Test fun anOpenedChatsLogComesBetweenOpenAndShown() {
        val p = project()
        var ended = 0
        p.finished = { ended += 1 }
        p.receive(row)
        p.receive("w-3\topen\t\"\"")
        expect(!p.chats[0].whole && !p.chats[0].blank)
        for (rec in listOf(records("user", listOf("Fix the login")), claude($$"""{"type":"assistant","message":{"content":[{"type":"text","text":"Done."}]}}"""), claude($$"""{"type":"result","duration_ms":1000}"""), records("user", listOf("Again")), records("fail", listOf("boom", "")))) {
            p.receive("w-3\t" + rec)
        }
        p.receive("w-3\t" + record("earlier", "4"))
        p.receive(row)
        expect(!p.chats[0].whole && p.chats[0].items.size == 4 && p.chats[0].meter.window == 200000L)
        p.receive("w-3\t" + record("shown", ""))
        val c = p.chats[0]
        expect(c.whole && c.earlier == 4 && c.items.map { it.kind } == listOf(Kind.User, Kind.Assistant, Kind.User, Kind.Error) && c.failed)
        // A log opened is not a turn ending now: no banner.
        expect(ended == 0)
    }

    @Test fun earlierTurnsGoBeforeWithoutMovingWhatIsHeld() {
        val p = project()
        p.receive("w-3\t" + records("user", listOf("late")))
        p.receive("w-3\t" + record("earlier", "2"))
        val held = p.chats[0].items.map { it.id }
        p.more("w-3")
        p.more("w-3")
        expect(p.outbox.filter { it.startsWith("page\t") } == listOf(records("page", listOf("w-3", "2")) + "\n"))
        expect(p.paging("w-3"))
        p.receive("w-3\t" + record("page", ""))
        p.receive("w-3\tbefore\t" + records("user", listOf("first")))
        p.receive("w-3\tbefore\t" + claude($$"""{"type":"assistant","message":{"content":[{"type":"text","text":"One."}]}}"""))
        p.receive("w-3\t" + record("paged", "0"))
        val c = p.chats[0]
        expect(c.earlier == 0 && !p.paging("w-3"))
        expect(c.items.map { it.text } == listOf("first", "One.", "late"))
        expect(c.items.map { it.id }.takeLast(held.size) == held)
        expect(c.items.map { it.id }.toSet().size == 3)
        // All of them, for the top.
        p.receive("w-3\t" + record("earlier", "5"))
        p.more("w-3", all = true)
        expect(p.outbox.last() == records("page", listOf("w-3", "5", "all")) + "\n")
    }

    @Test fun theServerFindsWhatThisDeviceDoesNotHold() {
        val p = project()
        p.receive(row)
        expect(!p.matches(p.chats[0], "token"))
        expect(p.looking("token"))
        p.ready = true
        expect(p.looking("token"))
        p.search("token")
        p.search("token")
        expect(p.outbox.filter { it == record("find", "token") + "\n" }.size == 1)
        p.receive(records("lines", listOf("token", "w-3", "…the Token expired")))
        p.receive(records("found", listOf("token", "w-3")))
        expect(p.foundIn(p.chats[0], "token") == "…the Token expired" && p.foundIn(p.chats[0], "login").isEmpty() && p.foundIn(p.chats[0], "toke").isEmpty())
        expect(p.matches(p.chats[0], "token") && p.matches(p.chats[0], "LOGIN"))
        expect(!p.looking(" token") && p.looking("pelican"))
        p.receive(records("found", listOf("pelican")))
        expect(!p.looking("pelican") && p.looking("heron"))
        p.state = LinkState.Failed("No answer", lasting = false)
        expect(!p.looking("heron"))
        var c = Chat("h", "/w")
        c.applyRecord(records("user", listOf("About the Token")))
        expect(p.matches(c, "token") && !p.matches(c, "nothing"))
    }

    @Test fun theStoresNoteShowsTillClosed() {
        val p = project()
        p.receive(records("store", listOf("It was restored from its copy.")))
        expect(p.note == "It was restored from its copy.")
        p.closeNote()
        expect(p.note.isEmpty() && p.outbox.last() == "store\tseen\n")
    }

    // What a real server (this repo's `final --attach`, a scratch home with a 40-turn chat) sent a
    // phone that said `build`, `store` and `hello`, then `open` and `page` for 10 turns: Fixtures/open-paged.txt.
    @Test fun aRealServersLinesOpenAndPageAChat() {
        val lines = parts(File("../../ios/FinalKit/Fixtures/open-paged.txt").readText(), '\n')
        val p = Project(Machine(Remote.of("ssh://u@h")!!, Provider.Ssh), "/p")
        var ended = 0
        p.finished = { ended += 1 }
        val id = "1798100000000000000-9"
        // The rows alone, up to the open.
        val open = lines.indexOf(id + "\topen\t\"\"")
        for (l in lines.take(open)) { p.receive(l) }
        p.settle()
        expect(p.chats.size == 2 && p.chats.all { !it.whole } && p.found)
        val row = p.chat(id)!!
        expect(row.title == "Forty steps through the modules" && row.size == 80 && row.meter.turns == 40 && row.ended == "Step 40 is fine. Module 40 passes its checks.")
        expect(p.chat("1798119249663953000-2")?.meter?.priced == true)
        val paging = lines.indexOf(id + "\tpage\t\"\"")
        for (l in lines.subList(open, paging)) { p.receive(l) }
        var c = p.chat(id)!!
        expect(c.whole && c.earlier == 10 && c.items.filter { it.kind == Kind.User }.size == 30 && c.meter.turns == 40)
        expect(c.items.firstOrNull()?.text == "Step 11: check the module number 11" && !c.unread)
        val held = c.items.map { it.id }
        p.more(id)
        for (l in lines.drop(paging)) { p.receive(l) }
        c = p.chat(id)!!
        expect(c.earlier == 0 && c.items.filter { it.kind == Kind.User }.size == 40 && c.items.firstOrNull()?.text == "Step 1: check the module number 1")
        expect(c.items.map { it.id }.takeLast(held.size) == held)
        expect(ended == 0)
    }

    @Test fun aWakeIsActivity() {
        expect(lively(records("wake", listOf("Scheduled: x"))))
        expect(containsFolded("Héllo World", "WORLD") && !containsFolded("ab", "abc"))
        expect(containsFolded("Виправ Збірку", "збірку") && containsFolded("Résumé", "resume") && containsFolded("Re\u0301sume\u0301", "RÉSUMÉ") && containsFolded("Ёлка", "елка") && !containsFolded("йод", "иод"))
        val far = foundLine("The words before it go on for a good while and then the needle, " + "and more ".repeat(40), Wanted("needle"))
        expect(far.startsWith("…") && far.endsWith("…") && far.length <= 122 && far.contains("needle"))
        expect(foundLine("one\n- a **Needle** in `hay`\ntwo", Wanted("needle")) == "a Needle in hay" && foundLine("see **bold** here", Wanted("**bold")) == "see **bold** here")
        expect(firstNumber($$""""12"""") == 12 && firstNumber("x") == 0)
    }
}
