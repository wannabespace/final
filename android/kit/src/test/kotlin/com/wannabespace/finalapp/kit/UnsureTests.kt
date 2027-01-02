package com.wannabespace.finalapp.kit

import kotlin.test.Test
import kotlinx.coroutines.channels.Channel

class UnsureTests {
    private val row = "w-3\tlist\t\"/w\"\t\"Fix the login\"\t\"opus\"\t\"opus\"\t\"\"\t\"0\"\t\"\"\t\"\"\t\"1\"\t\"1\"\t\"\"\t\"\"\t\"yes\"\t\"7\"\t\"\"\t\"\"\t\"2\"\t\"5000\"\t\"200000\"\t\"1200\"\t\"800\"\t\"9000\"\t\"4000\"\t\"3\"\t\"0.41\"\t\"yes\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\""

    /** A link that keeps what is written to it. */
    private class Wire : Exec {
        override val output = Channel<ByteArray>()
        val wrote = mutableListOf<String>()
        override fun write(text: String) { wrote += text }
        override fun close() {}

        /** The messages written since it was last asked. */
        fun sent(): List<String> = wrote.filter { it.startsWith("send\t") }.map { decodeAll(fields(it.removeSuffix("\n"), 4)[3])[0] }.also { wrote.clear() }
    }

    private fun joined(p: Project) {
        p.rejoin()
        p.receive(row)
        p.settle()
    }

    private fun log(p: Project, vararg recs: String) {
        for (r in listOf(record("open", "")) + recs + record("shown", "")) p.receive("w-3\t$r")
    }

    // A message goes once: again only when its chat's log does not have it past where it was sent, the
    // same words said before not being it (machines/ties_tests.blood's cases).
    @Test fun aMessageTheLinkDroppedWithGoesOnce() {
        for ((arrived, others) in listOf(true to false, true to true, false to false, false to true)) {
            val p = Project(Machine(Remote.of("ssh://u@h")!!, Provider.Ssh), "/w")
            val wire = Wire()
            p.channel = wire
            p.state = LinkState.Joined
            joined(p)
            p.show("w-3")
            log(p, record("user", "go"))
            p.send("w-3", "go")
            expect(wire.sent() == listOf("go"))
            joined(p)
            p.send("w-3", "then")
            expect("open\tw-3\n" in wire.wrote && wire.sent().isEmpty())
            log(p, *(listOf(record("user", "go")) + (if (others) listOf(record("queued", "from another window")) else emptyList()) + (if (arrived) listOf(record("queued", "go")) else emptyList())).toTypedArray())
            expect(wire.sent() == if (arrived) listOf("then") else listOf("go", "then"))
        }
    }

    // One typed while the link was down is not in doubt: it goes once the rows and its chat's log are in.
    @Test fun aMessageTypedWhileTheLinkIsDownGoesOnce() {
        val p = Project(Machine(Remote.of("ssh://u@h")!!, Provider.Ssh), "/w")
        val wire = Wire()
        joined(p)
        log(p, record("user", "go"))
        p.send("w-3", "go")
        p.channel = wire
        p.state = LinkState.Joined
        joined(p)
        log(p, record("user", "go"))
        expect(wire.sent() == listOf("go"))
        joined(p)
        log(p, record("user", "go"), record("user", "go"))
        expect(wire.sent().isEmpty())
    }

    // Interrupt, Edit and Remove ask the server for the message by its place and its words.
    @Test fun aQueuedMessageIsAskedForByItsPlace() {
        val p = Project(Machine(Remote.of("ssh://u@h")!!, Provider.Ssh), "/w")
        val wire = Wire()
        p.channel = wire
        p.state = LinkState.Joined
        joined(p)
        p.show("w-3")
        log(p, record("user", "go"), "took\t1", record("queued", "one"), record("queued", "two"))
        wire.sent()
        p.interrupt("w-3", 1)
        expect(records("now\tw-3\t1", listOf("two")) + "\n" in wire.wrote)
        expect(p.canUnqueue("w-3", 0))
        var back = ""
        p.gaveBack = { _, q -> back = q.text }
        p.unqueue("w-3", 0, edit = true)
        expect(back.isEmpty())
        p.receive("w-3\t" + records("unqueued", listOf("0", "one")))
        expect(back == "one" && p.chat("w-3")?.queue?.map { it.text } == listOf("two"))
        p.receive("w-3\tgave\t1")
        expect(!p.canUnqueue("w-3", 0))
    }

    // A server of other lines is not talked to, and the sentence says which of the two to update.
    @Test fun aServerOfOtherLinesSaysWhatToUpdate() {
        expect(otherFinal("build\t9\t$SERVER_LINES", "mini") == "")
        expect(otherFinal("build\t9", "mini") == "Update Final on mini.")
        expect(otherFinal("build\t9\t${SERVER_LINES + 1}", "mini") == "Update Final on this phone.")
    }

    // Continue asks the server once the person stopped the turn, not with the second tap of a double tap on Stop.
    @Test fun aStoppedTurnGoesOn() {
        val p = Project(Machine(Remote.of("ssh://u@h")!!, Provider.Ssh), "/w")
        val wire = Wire()
        p.channel = wire
        p.state = LinkState.Joined
        joined(p)
        p.show("w-3")
        log(p, record("user", "go"), "took\t1")
        expect(!p.canResume("w-3"))
        p.receive("w-3\tstop\t17")
        p.receive("w-3\tstopped\t")
        wire.sent()
        p.resume("w-3")
        expect(p.canResume("w-3") && "resume\tw-3\n" !in wire.wrote)
        p.chat("w-3")?.rested = java.time.Instant.now().minusSeconds(1)
        p.resume("w-3")
        expect("resume\tw-3\n" in wire.wrote)
    }
}
