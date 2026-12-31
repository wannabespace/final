package com.wannabespace.finalapp.kit

import kotlin.test.Test

class BotListTests {
    private fun board(): Project {
        val p = Project(Machine(Remote.of("ssh://u@h")!!, Provider.Ssh), "/w")
        p.receive("b\t" + records("bot", listOf("Juno", "42")))
        p.receive("b\t" + records("user", listOf("Ship it")))
        fun kid(id: String, cwd: String, recs: List<String>) {
            p.receive(id + "\t" + records("parent", listOf("b")))
            p.receive(id + "\t" + records("place", listOf(cwd)))
            for (r in recs) { p.receive(id + "\t" + r) }
        }
        val done = "claude\t" + $$"""{"type":"result","duration_ms":1000}"""
        kid("k1", "/w", listOf(records("user", listOf("old one")), done, record("read", "")))
        kid("k2", "/w.worktrees/fix", listOf(records("user", listOf("working one"))))
        kid("k3", "/w", listOf(records("user", listOf("ended unseen")), done))
        kid("k4", "/w", listOf(records("user", listOf("failed unseen")), records("fail", listOf("boom", ""))))
        kid("k5", "/w", listOf(records("user", listOf("second working"))))
        return p
    }

    @Test fun aBotsAgentsListAsTheMacOrdersIt() {
        val p = board()
        expect(p.kidsNow("b").map { it.id } == listOf("k2", "k5", "k4", "k3", "k1"))
        expect(p.kidsLabel("b") == "2 working")
        // Under its row: what works and what failed unseen; one that ended well is its bot's news.
        expect(p.under("b").map { it.id } == listOf("k2", "k4", "k5"))
        p.watching = "k1"
        expect(p.under("b").map { it.id } == listOf("k1", "k2", "k4", "k5"))
        // Shut, the bot's row says what needs the person, and nothing of one that ended well.
        expect(p.carried("b") == ("1 failed" to true))
        expect(p.kidDetail(p.chat("k2")!!) == "fix")
        expect(p.kidDetail(p.chat("k4")!!) == "w · boom")
        expect(!p.kidsSpread("b"))
        p.interrupt("k2"); p.receive("k2\t" + record("stopped", ""))
        p.interrupt("k5"); p.receive("k5\t" + record("stopped", ""))
        expect(p.kidsLabel("b") == "5 subagents")
        expect(Project(p.machine, "/w").kidsLabel("b") == "")
    }

    // The twins of server/bots/subagents_tests.blood's notice and row, and of kids_sum.
    @Test fun whatAnAgentStartedInATurnIsOneNoticeWithEachAsItStands() {
        val p = board()
        p.receive("b\t" + records("noted", listOf("spawn", "k1", "One")))
        p.receive("b\t" + records("noted", listOf("spawn", "k2", "Two")))
        val it = p.chat("b")!!.items.last()
        expect(it.detail == "spawn" && it.callID == "k1 k2" && it.text == "Started: One, Two")
        expect(p.kidsFrom(it).map { k -> k.id } == listOf("k2", "k1"))
        expect(kidsSum(p.kidsFrom(it)) == ("1 working, 1 done" to false))
        p.receive("k2\t" + records("noted", listOf("sent", "k1", "Message sent: One", "to One: which table?")))
        expect(p.chat("k2")!!.wrote == "to One: which table?")
        // One not opened here says both by its row.
        val fields = MutableList(LIST_FIELDS) { "" }
        fields[10] = "yes"; fields[32] = "Run the tests"; fields[33] = "to One: hi"
        val row = Chat("r", "/w")
        row.applyRecord(records("list", fields))
        expect(row.kidNow == "Run the tests" && row.wrote == "to One: hi")
    }

    // The twin of bots/bots.blood's `App.needs_you` (and the rows of sidebar/sidebar.blood that say it).
    @Test fun needsYouIsTheMacsOneRuleForBotsAndChats() {
        val p = board()
        val done = "claude\t" + $$"""{"type":"result","duration_ms":1000}"""
        val ask = "claude\t" + $$"""{"type":"assistant","message":{"content":[{"type":"text","text":"Which one?\n\n1. A thing\n2. B thing"}]}}"""
        val tell = "claude\t" + $$"""{"type":"assistant","message":{"content":[{"type":"text","text":"Done: the tests pass."}]}}"""
        // A plain chat that ended asking needs the person until it is answered, seen or not.
        for (r in listOf(records("user", listOf("go")), ask, done)) { p.receive("q\t" + r) }
        expect(p.needsYou(p.chat("q")!!))
        p.receive("q\t" + record("read", ""))
        expect(p.needsYou(p.chat("q")!!) && !p.chat("q")!!.unread)
        // One that only finished is news, not a question.
        for (r in listOf(records("user", listOf("go")), tell, done)) { p.receive("t\t" + r) }
        expect(p.chat("t")!!.unread && !p.needsYou(p.chat("t")!!))
        // A chat not opened says it from its row (the list record's question).
        var row = Chat("r", "/w")
        row.unread = true
        row.asksAs = "Shall I retry?"
        p.chats += row
        expect(p.needsYou(p.chat("r")!!))
        // A bot whose agents still work waits on them; when they are done and it ended unseen, it needs you.
        p.receive("b\t" + done)
        expect(p.chat("b")!!.unread && !p.needsYou(p.chat("b")!!) && p.botState(p.chat("b")!!).first == BotState.Waiting)
        for (k in listOf("k2", "k5")) { p.interrupt(k); p.receive(k + "\t" + record("stopped", "")) }
        expect(p.needsYou(p.chat("b")!!) && p.botState(p.chat("b")!!).first == BotState.NeedsYou)
        // While it works, nothing needs you.
        p.receive("q\t" + records("user", listOf("again")))
        expect(!p.needsYou(p.chat("q")!!))
    }

    @Test fun aNewBotOutlivesANewLink() {
        val p = Project(Machine(Remote.of("ssh://u@h")!!, Provider.Ssh), "/w")
        p.receive("old\t" + records("user", listOf("hi")))
        val id = p.newBot(7uL)
        p.rejoin()
        expect(p.chats.map { it.id } == listOf(id) && p.chat(id)?.isBot == true)
    }

    @Test fun aNewBotSpeaksFirstInTheMacsWords() {
        var b = Chat("n", "/Users/me/final")
        b.seed = 42uL
        b.bot = "Juno"
        expect(botOpening(b, "mini") == "I'm Juno, working in final on mini. Give me a task; when it calls for it, I can start subagents and run things on a schedule. I keep notes in my own folder.")
        b.bot = "  "
        expect(botOpening(b, "mini").startsWith("I'm ${spriteName(42uL)}, working in"))
        b.folders = listOf("/a", "/b")
        expect(b.foldersLabel == "final +2")
    }

    @Test fun aBotsFoldersChangeAsTheMacsFoldersAfter() {
        var b = Chat("b", "/w/a"); b.bot = "Pip"; b.folders = listOf("/w/b")
        expect(b.foldersAfter(FolderOp.First, "/w/b") == listOf("/w/b", "/w/a"))
        expect(b.foldersAfter(FolderOp.First, "/w/a") == null)
        expect(b.foldersAfter(FolderOp.Add, "/w/c") == listOf("/w/a", "/w/b", "/w/c"))
        expect(b.foldersAfter(FolderOp.Add, "/w/b") == null)
        expect(b.foldersAfter(FolderOp.Remove, "/w/a") == listOf("/w/b"))
        b.folders = listOf()
        expect(b.foldersAfter(FolderOp.Remove, "/w/a") == null)
        b.folders = (1..<8).map { "/w/${it}" }
        expect(b.foldersAfter(FolderOp.Add, "/w/9") == null)
    }

    @Test fun aStartedBotsFoldersGoWholeAndItsSchedulesByNumber() {
        val p = Project(Machine(Remote.of("ssh://u@h")!!, Provider.Ssh), "/w")
        p.receive("b\t" + records("bot", listOf("Pip", "7")))
        p.receive("b\t" + records("place", listOf("/w/a")))
        p.receive("b\t" + records("user", listOf("hi")))
        p.receive("b\t" + records("folders", listOf("/w/b")))
        p.receive("b\tschedules\t\"at 2026-12-25 14:52\"\t\"Look at the queue\"\t\"1798203120000000000\"\t\"1798201329472982000\"\t\"0\"\t\"2026-12-25 14:52\"")
        p.botFolder("b", FolderOp.Add, "/w/c")
        expect(p.outbox.last() == records("folders\tb", listOf("/w/a", "/w/b", "/w/c")) + "\n")
        p.unschedule("b", 0)
        expect(p.outbox.last() == "unschedule\tb\t1\n")
        p.receive("b\t" + records("refused", listOf("there is no schedule 1")))
        expect(p.refused["b"] == "there is no schedule 1")
        p.receive("b\tscheduled")
        expect(p.refused["b"] == null)
        // A new first folder waits while it works.
        p.receive("b\t" + records("queued", listOf("more")))
        val n = p.outbox.size
        if (p.chat("b")?.busy == true) {
            p.botFolder("b", FolderOp.First, "/w/b")
            expect(p.outbox.size == n)
        }
        // A new bot's are its own until it is made, then sent after it.
        val id = p.newBot(3uL)
        p.botFolder(id, FolderOp.Add, "/w/d")
        expect(p.chat(id)?.places == listOf("/w", "/w/d"))
        p.send(id, "go")
        expect(p.outbox.contains(records("folders\t${id}", listOf("/w", "/w/d")) + "\n"))
    }

    // A subagent's files are on its own machine: by the phone's own link while it has one, else through the machine
    // that lists it, of whose channels it then takes.
    @Test fun aSubagentsFilesAreOnItsOwnMachine() {
        val here = Machine(Remote.of("ssh://u@h")!!, Provider.Ssh)
        val mini = Machine(Remote.of("ssh://mini")!!, Provider.Ssh)
        val p = Project(here, "/w")
        val k = Chat("k", "ssh://mini/w.worktrees/a")
        expect(p.holder(Chat("c", "/w")) === here && p.holder(Chat("c", "ssh://u@h/w")) === here)
        val far = p.holder(k)
        expect(far !== here && far.fetches === here.fetches && far.id == "ssh://mini" && far.name == "mini" && p.holder(k) === far)
        // One only its agent's machine reaches is named for itself, and had the same way.
        val orb = p.holder(Chat("o", "through://me@studio!dev@orb/w"))
        expect(orb.fetches === here.fetches && orb.id == "through://me@studio!dev@orb" && orb.name == "dev")
        p.linkedTo = { if (it == mini.id) mini else null }
        expect(p.holder(k) === mini)
    }
}
