package com.wannabespace.finalapp.kit

import java.io.File
import java.time.Duration
import java.time.Instant
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.runBlocking

class UnsentTests {
    private val row = "w-3\tlist\t\"/w\"\t\"Fix the login\"\t\"opus\"\t\"opus\"\t\"\"\t\"0\"\t\"\"\t\"\"\t\"1\"\t\"1\"\t\"\"\t\"\"\t\"yes\"\t\"7\"\t\"\"\t\"\"\t\"2\"\t\"5000\"\t\"200000\"\t\"1200\"\t\"800\"\t\"9000\"\t\"4000\"\t\"3\"\t\"0.41\"\t\"yes\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\""

    /** A link that keeps what is written to it, and whether it was closed. */
    private class Wire : Exec {
        override val output = Channel<ByteArray>()
        val wrote = mutableListOf<String>()
        var closed = false
        override fun write(text: String) { wrote += text }
        override fun close() { closed = true }

        /** The parts of the messages written. */
        val sent: List<List<String>> get() = wrote.filter { it.startsWith("send\t") }.map { decodeAll(fields(it.removeSuffix("\n"), 4)[3]) }
    }

    /** The app as one launch of it: a project over the file the last one left. */
    private fun launch(store: File?) = Project(Machine(Remote.of("ssh://u@h")!!, Provider.Ssh), "/w", store = store)

    /** The link made: the server's rows, and chat w-3's log once it is asked for. */
    private fun join(p: Project, rows: Boolean = true, log: List<String>? = null): Wire {
        val wire = Wire()
        p.channel = wire
        p.state = LinkState.Joined
        p.rejoin()
        p.flush()
        if (rows) p.receive(row)
        p.settle()
        if (log != null) for (r in listOf(record("open", "")) + log + record("shown", "")) p.receive("w-3\t$r")
        return wire
    }

    private fun scratch() = File(folder("unsent"), "w")

    @BeforeTest fun shelf() { Kept.shelf = MemoryShelf() }

    @Test fun aMessageWrittenWithNoLinkOutlivesTheAppAndGoesOnce() {
        val store = scratch()
        val picture = File(store.parentFile, "a.png").apply { writeBytes(byteArrayOf(1, 2, 3)) }
        val first = launch(store)
        join(first, log = listOf(record("user", "go"), "stopped\t"))
        first.state = LinkState.Connecting("Lost")
        first.send("w-3", "look\nat \"it\"", listOf(picture.path))
        first.again("w-3")
        expect(first.chat("w-3")?.unsent?.map { it.text } == listOf("look\nat \"it\"") && first.chat("w-3")?.busy == false)
        // The app ends, and starts with no link yet.
        val next = launch(store)
        expect(next.chat("w-3")?.unsent?.first()?.images == listOf(picture.path) && next.chat("w-3")?.blank == false)
        val wire = join(next)
        expect(wire.sent.isEmpty() && next.chat("w-3")?.unsent?.size == 1)
        next.show("w-3")
        for (r in listOf(record("open", ""), record("user", "go"), record("shown", ""))) next.receive("w-3\t$r")
        expect(wire.sent == listOf(listOf("look\nat \"it\"", picture.path)) && "image\ta.png\tAQID\n" in wire.wrote)
        next.receive("w-3\t" + records("user", listOf("look\nat \"it\"", "/m/a.png")))
        expect(next.chat("w-3")?.unsent?.isEmpty() == true && !store.exists())
        expect(join(launch(store), log = emptyList()).sent.isEmpty())
    }

    // Handed to a link as the app ended: only the chat's log says whether it goes again.
    @Test fun aMessageHandedOverAsTheAppEndedGoesByTheLogAlone() {
        for (arrived in listOf(true, false)) {
            val store = scratch()
            val first = launch(store)
            val was = join(first, log = listOf(record("user", "go")))
            first.send("w-3", "go")
            expect(was.sent == listOf(listOf("go")))
            val next = launch(store)
            expect(next.chat("w-3")?.unsent?.first()?.lot == Lot.Given)
            val wire = join(next, log = listOf(record("user", "go")) + if (arrived) listOf(record("user", "go")) else emptyList())
            expect(wire.sent == if (arrived) emptyList() else listOf(listOf("go")))
        }
    }

    // A new chat's first message brings its chat back, with what makes it; removed, neither is ever sent.
    @Test fun aNewChatsMessageComesBackWithItsChatAndCanBeRemoved() {
        val store = scratch()
        val first = launch(store)
        val id = first.newID()
        first.send(id, "build it", cwd = "/w.worktrees/a", pick = "codex:gpt-6")
        first.send(id, "and test it")
        val next = launch(store)
        expect(next.chat(id)?.let { it.cwd == "/w.worktrees/a" && it.pick == "codex:gpt-6" && it.title == "build it" } == true)
        var back = ""
        next.gaveBack = { _, it -> back = it.text }
        next.unsend(id, 1, edit = true)
        expect(back == "and test it" && next.chat(id)?.unsent?.map { it.text } == listOf("build it"))
        val wire = join(next, rows = false)
        expect(wire.wrote.filter { id in it } == listOf(records("pick\t$id\t/w.worktrees/a", listOf("codex:gpt-6")) + "\n", records("send\t$id\t/w.worktrees/a", listOf("build it")) + "\n"))
        expect(next.chat(id)?.busy == true)
        val other = launch(null)
        val lone = other.newID()
        other.send(lone, "no", pick = "opus")
        other.unsend(lone, 0, edit = false)
        expect(other.chat(lone) == null && other.outbox.isEmpty())
    }

    @Test fun retrySendsWhatFailedWithItsPictures() {
        for (last in listOf(listOf("see", "/m/.final/images/b.png"), listOf("", "/m/.final/images/b.png"))) {
            val p = launch(null)
            val wire = join(p, log = listOf(record("user", "before"), records("user", last), records("fail", listOf("It broke", "x"))))
            p.again("w-3")
            expect(wire.sent == listOf(last))
        }
    }

    @Test fun aWorktreeThatIsNotMadeSaysWhy() = runBlocking {
        val p = launch(null)
        p.machine.canned = { "fatal: not a valid object name: 'HEAD'\n" }
        expect(p.newTree("a", "n") == null)
        expect(p.unmade["n"] == "fatal: not a valid object name: 'HEAD'" && p.making.isEmpty())
        p.machine.canned = { "Preparing worktree\nfinal-made\t/w.worktrees/a\n" }
        expect(p.newTree("a", "n") == "/w.worktrees/a" && p.unmade["n"] == null)
    }

    // A joined link is asked anew: its old rows count for nothing, and a turn that ended meanwhile is news once,
    // unseen in the rows and by no live end.
    @Test fun aBackgroundCheckLooksAgainAtAJoinedLink() {
        val p = launch(null)
        val wire = join(p, log = listOf(record("user", "go")))
        var ends = 0
        p.finished = { ends += 1 }
        expect(p.looked)
        p.lookAgain()
        expect(!p.looked && wire.closed)
        val was = p.chat("w-3")?.unread
        p.channel = Wire()
        p.rejoin()
        p.receive(row.replace("\"1\"\t\"1\"\t\"\"\t\"\"", "\"1\"\t\"1\"\t\"\"\t\"yes\""))
        p.settle()
        expect(p.looked && was == false && p.chat("w-3")?.unread == true && ends == 0)
        // One that had failed is waited for too.
        p.loop = Job()
        p.state = LinkState.Failed("no", lasting = false)
        p.fails = 3
        p.lookAgain()
        expect(!p.looked)
    }

    @Test fun theWindowIsKnownDuringATurn() {
        val c = Chat("c", "/w")
        c.applyRecord(record("user", "go"))
        c.applyRecord("claude\t" + """{"type":"assistant","message":{"usage":{"input_tokens":90,"output_tokens":10,"context_window":400},"content":[]}}""")
        expect(c.busy && c.meter.context == 100L && c.meter.window == 400L)
    }

    @Test fun anotherClisModelLeavesTheAccountBehind() {
        val c = Chat("c", "/w")
        for (r in listOf(record("pick", "opus"), record("account", "2"), record("pick", "sonnet"))) c.applyRecord(r)
        expect(c.account == "2")
        c.applyRecord(record("pick", "codex:gpt-6"))
        expect(c.account == "")
    }

    // The sign-ins to choose from, the one a new chat takes, and a started chat put on another.
    @Test fun anAccountIsPickedForAChat() {
        val p = launch(null)
        val wire = join(p, log = listOf(record("user", "go")))
        expect(p.accountsFor(Agent.Claude).isEmpty())
        p.accounts = listOf(Account("", "a@x.y"), Account("2", "b@x.y"), Account("3", "A@x.y"), Account("", "", Agent.Codex))
        expect(p.accountsFor(Agent.Claude).map { it.id } == listOf("", "2") && p.accountsFor(Agent.Codex).isEmpty())
        p.useAccount("w-3", Agent.Claude, "2")
        expect(wire.wrote.last() == "account\tw-3\t/w\t\"2\"\n" && p.accountOf("w-3", Agent.Claude) == "2")
        val id = p.newID()
        p.send(id, "hi", pick = "opus")
        expect(wire.wrote.takeLast(3) == listOf("pick\t$id\t/w\t\"opus\"\n", "account\t$id\t/w\t\"2\"\n", "send\t$id\t/w\t\"hi\"\n"))
        // At its limit, a new chat takes the other.
        p.limits = listOf(Limits(Agent.Claude, "2", listOf(LimitWindow("five_hour", 100))))
        expect(p.nextAccount(Agent.Claude) == "")
    }

    // A picture goes a day after it was attached, but not one a draft or a message not sent yet names.
    @Test fun picturesNothingNamesGo() {
        val dir = folder("kept")
        Kept.images = File(dir, "images").apply { mkdirs() }
        Kept.waiting = File(dir, "unsent")
        val old = Instant.now().minus(Duration.ofDays(2)).toEpochMilli()
        val (drafted, waits, loose, fresh) = listOf("drafted", "waits", "loose", "fresh").map { n -> File(Kept.images, "$n.png").apply { writeText(n); if (n != "fresh") setLastModified(old) } }
        Kept.setDraft("a#1", Kept.Draft("x", listOf(drafted.path)))
        launch(Kept.unsent("ssh://u@h/w")).send("w-3", "look", listOf(waits.path))
        expect(Kept.unsentPlaces() == listOf("ssh://u@h/w"))
        Kept.dropImages()
        expect(drafted.exists() && waits.exists() && fresh.exists() && !loose.exists())
    }
}
