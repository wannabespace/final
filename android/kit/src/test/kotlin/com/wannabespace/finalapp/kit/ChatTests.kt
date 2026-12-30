package com.wannabespace.finalapp.kit

import java.time.Duration
import java.time.Instant
import java.time.ZoneOffset
import kotlin.test.Test

class ChatTests {
    private fun claude(json: String): String = "claude\t" + json

    @Test fun aTurnReplays() {
        var c = Chat("1-1", "/w")
        c.applyRecord(records("user", listOf("Run the tests")))
        expect(c.busy && c.waiting)
        expect(c.title == "Run the tests")
        c.applyRecord(claude($$"""{"type":"stream_event","event":{"type":"content_block_start","content_block":{"type":"text"}}}"""))
        c.applyRecord(claude($$"""{"type":"stream_event","event":{"type":"content_block_delta","delta":{"text":"Hel"}}}"""))
        c.applyRecord(claude($$"""{"type":"stream_event","event":{"type":"content_block_delta","delta":{"text":"lo"}}}"""))
        expect(c.items.lastOrNull()?.text == "Hello")
        expect(c.items.lastOrNull()?.done == false)
        c.applyRecord(claude($$"""{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t","input":{"command":"ls","description":"List files"}}]}}"""))
        c.applyRecord(claude($$"""{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t","content":"a\nb"}]}}"""))
        c.applyRecord(claude($$"""{"type":"assistant","message":{"content":[{"type":"text","text":"Done."}]}}"""))
        c.applyRecord(claude($$"""{"type":"result","duration_ms":3000,"model_usage_since_last_result":{"m":{"inputTokens":10,"outputTokens":5,"contextWindow":1000}}}"""))
        expect(!c.busy)
        expect(c.items.map { it.kind } == listOf(Kind.User, Kind.Assistant, Kind.Tool, Kind.Assistant, Kind.Notice))
        expect(c.items[2].output == "a\nb")
        expect(c.items.lastOrNull()?.text == "Worked for 3s")
        expect(c.meter.turns == 1)
        expect(!c.meter.priced)
        expect(c.meter.line == "15 tokens (0% cached) · 3s")
        expect(c.items.map { it.id } == listOf(0, 1, 2, 3, 4))
    }

    @Test fun aTurnsEndIsUnseenUntilRead() {
        var c = Chat("1", "/w")
        for (line in listOf(records("user", listOf("go")), claude($$"""{"type":"result","duration_ms":1000}"""))) { c.applyRecord(line) }
        expect(!c.busy && c.unread)
        c.applyRecord(record("read", ""))
        expect(!c.unread)
        c.applyRecord(records("user", listOf("again")))
        c.applyRecord(records("fail", listOf("Claude Code stopped.", "")))
        expect(c.unread)
        c.applyRecord(record("archive", "yes"))
        expect(!c.unread)
    }

    @Test fun briefsReadAsTheServerSendsThem() {
        val b = Brief.of(decodeAll(records("brief", listOf("x", "/p2.worktrees/t", "Fix it", "unseen", "9")).drop(6)))
        expect(b?.id == "x" && b?.state == "unseen" && b?.active == 9.0)
        expect(b?.within("/p2") == true && b?.within("/p") == false)
        expect(Brief.of(listOf("*")) == null)
    }

    @Test fun aBannerSaysHowATurnEnded() {
        var c = Chat("c", "/w")
        c.items = listOf(Item(Kind.User, "go"), Item(Kind.Assistant, "\n  All done.\nMore."))
        expect(c.ended == "All done.")
        c.items += Item(Kind.Assistant, "x".repeat(200))
        expect(c.ended == "x".repeat(120) + "…")
        c.items += Item(Kind.Error, "Not signed in")
        expect(c.ended == "Failed: Not signed in")
        c.items += listOf(Item(Kind.User, "again"), Item(Kind.Notice, "Stopped after 3s"))
        expect(c.ended == "Stopped")
        c.items += Item(Kind.User, "more")
        expect(c.ended == "Finished")
    }

    @Test fun aCompactedContextSaysSo() {
        var c = Chat("b", "/w")
        c.applyRecord("claude\t" + """{"type":"system","subtype":"compact_boundary","compact_metadata":{"post_tokens":8680}}""")
        expect(c.items.lastOrNull()?.text == "Context compacted by Claude Code" && c.meter.context == 8680L)
    }

    /** The records of a compaction as the server writes them (server/chats/compaction_tests.blood says the same words). */
    @Test fun aCompactionIsOneRowAndTheChatWorksThroughIt() {
        val c = Chat("c", "/w")
        val done = claude("""{"type":"result","duration_ms":8000,"model_usage_since_last_result":{"m":{"inputTokens":12000,"contextWindow":272000}}}""")
        c.applyRecord(records("user", listOf("fix the login")))
        c.applyRecord(claude("""{"type":"assistant","message":{"usage":{"context_tokens":204000},"content":[{"type":"text","text":"The cookie expires first."}]}}"""))
        c.applyRecord("cut\t")
        c.applyRecord(claude("""{"type":"result","is_error":true,"result":"interrupted"}"""))
        expect(c.busy && !c.unread && c.items.size == 2)
        c.applyRecord(records("wake", listOf("Compacting", "handover", "line")))
        expect(c.handing && c.items.last().carryWords == "Compacting…")
        c.applyRecord(claude("""{"type":"assistant","message":{"content":[{"type":"text","text":"Tests are next."}]}}"""))
        c.applyRecord(records("queued", listOf("and the docs")))
        c.applyRecord(done)
        expect(c.busy)
        c.applyRecord(records("carried", listOf("line", "204000", "204000", "go", "172", "2", "1")))
        expect(c.busy && !c.unread && !c.handing && c.session == "" && c.meter.context == 0L && c.meter.window == 272000L)
        expect(c.items.last().text == "Tests are next." && c.items.last().carryWords == "Compacted · 204K to about 46 tokens" && c.queue.size == 1)
        c.applyRecord(records("wake", listOf("Going on", "carried")))
        c.applyRecord(claude("""{"type":"assistant","message":{"usage":{"context_tokens":3000},"content":[{"type":"text","text":"Done."}]}}"""))
        expect(c.contextShares.sumOf { it.tokens } == 3000L && c.contextShares.any { it.label == "Carried over" && it.tokens == 45L })
        // Stopped by the person within it, nothing goes on.
        c.applyRecord(records("wake", listOf("Compacting", "handover", "line")))
        c.applyRecord("stop\t")
        c.applyRecord(claude("""{"type":"result","is_error":true,"result":"interrupted"}"""))
        c.applyRecord(records("carried", listOf("line", "9000", "204000", "stopped", "172", "2", "1")))
        expect(!c.busy && !c.stopping && c.items.last().detail == "Stopped")
    }

    @Test fun aMoveTakesPlaceWithTheCutItsHandOverEndsIn() {
        val done = claude("""{"type":"result","result":"ok"}""")
        val c = Chat("b", "/w")
        for (r in listOf(record("bot", "Pip"), record("user", "go"), done, records("wake", listOf("Compacting", "handover", "moved", record("pick", "codex:gpt-5") + "\n" + record("place", "/api"))))) c.applyRecord(r)
        expect(c.pick == "" && c.cwd == "/w" && c.busy)
        for (r in listOf(done, records("carried", listOf("moved", "9000", "204000", "", "172", "2", "1")))) c.applyRecord(r)
        expect(c.pick == "codex:gpt-5" && c.cwd == "/api" && !c.busy && c.items.last().input == "")
    }

    @Test fun aCutTurnSaysAllOfItsWorkAndOneThatEndedByItselfEnds() {
        val ran = claude("""{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t1","input":{"command":"make"}}]}}""")
        val said = claude("""{"type":"assistant","message":{"content":[{"type":"text","text":"Built."}]}}""")
        val cut = claude("""{"type":"result","subtype":"error_during_execution","is_error":true,"duration_ms":5000}""")
        val done = claude("""{"type":"result","subtype":"success","duration_ms":7000,"result":"Built."}""")
        var c = Chat("b", "/w")
        for (r in listOf(record("user", "go"), ran, record("cut", ""), cut, records("carried", listOf("line", "9000", "204000", "go", "172", "2", "1")), records("wake", listOf("Going on", "carried")), ran, said, done)) c.applyRecord(r)
        expect(!c.busy && c.items.last().text == "Worked for 12s")
        c = Chat("b", "/w")
        for (r in listOf(record("user", "go"), ran, record("cut", ""), said, done)) c.applyRecord(r)
        expect(!c.busy && c.items.last().text == "Worked for 7s")
    }

    @Test fun aHandOverThatFailedSaysSoAndOneThatPassesLeavesTheSession() {
        val done = claude("""{"type":"result","duration_ms":8000,"result":"ok"}""")
        val failed = claude("""{"type":"result","is_error":true,"result":"API Error: 529 Overloaded"}""")
        val asks = claude("""{"type":"assistant","message":{"content":[{"type":"text","text":"It is ready. Should I deploy it?"}]}}""")
        for ((last, then) in listOf("carried" to "", "uncut" to "", "uncut" to "next")) {
            val c = Chat("b", "/w")
            for (r in listOf(record("user", "go"), claude("""{"type":"system","subtype":"init","session_id":"s1","model":"m"}"""), asks, done, records("wake", listOf("Compacting", "handover", "line")))) c.applyRecord(r)
            if (then == "next") c.applyRecord(records("queued", listOf("more")))
            c.applyRecord(failed)
            c.applyRecord("read\t")
            c.applyRecord(if (last == "carried") records("carried", listOf("line", "9000", "204000", "", "172", "2", "1")) else record("uncut", then))
            expect(c.busy == (then == "next") && !c.handing && !c.unread && c.asksAs == "Should I deploy it?")
            if (last == "carried") expect(c.items.last().carryWords == "Compacted · 9K to about 43 tokens · no hand-over" && c.session == "")
            else expect(c.session == "s1" && c.items.last().kind == Kind.Notice && c.items.last().text.startsWith("Not compacted: ") && c.items.none { it.kind == Kind.Carry })
            expect(c.items.map { it.id }.toSet().size == c.items.size)
        }
    }

    @Test fun aHandOverThatFailedAtALimitHoldsNothingAndTellsNothingNew() {
        val c = Chat("b", "/w")
        val limited = claude("""{"type":"result","is_error":true,"result":"You've hit your session limit · resets 3:45pm"}""")
        for (r in listOf(record("user", "go"), limited)) c.applyRecord(r)
        val n = c.count
        expect(c.limitItem != null)
        // Asked and failed twice: each says so, and the old limit holds nothing.
        repeat(2) {
            for (r in listOf(records("wake", listOf("Compacting", "handover", "asked")), limited, record("uncut", ""))) c.applyRecord(r)
            expect(c.limitItem == null && c.count == n && c.items.last().text.startsWith("Not compacted: "))
        }
        // A turn after it counts whole, and its own limit is its own.
        for (r in listOf(record("user", "again"), limited)) c.applyRecord(r)
        expect(c.count == c.items.size && c.limitItem == c.items.size - 1)
    }

    @Test fun aTurnTheServerBeganKeepsTheQuestionAndALimitBeforeACompactionHoldsNothing() {
        val c = Chat("b", "/w")
        val done = claude("""{"type":"result","duration_ms":8000,"result":"ok"}""")
        for (r in listOf(record("user", "go"), claude("""{"type":"assistant","message":{"content":[{"type":"text","text":"It is ready. Should I deploy it?"}]}}"""), done)) c.applyRecord(r)
        for (r in listOf(record("wake", "Ended: Look"), claude("""{"type":"assistant","message":{"content":[{"type":"text","text":"Noted."}]}}"""), done)) c.applyRecord(r)
        expect(c.asksAs == "Should I deploy it?")
        c.applyRecord(record("user", "again"))
        expect(c.asksAs == "")
        c.applyRecord(claude("""{"type":"result","is_error":true,"result":"You've hit your session limit · resets 3:45pm"}"""))
        expect(c.limitItem != null && !c.full)
        c.applyRecord(records("carried", listOf("moved", "9000", "204000", "", "172", "2", "1")))
        expect(c.limitItem == null)
        c.applyRecord(record("user", "again"))
        c.applyRecord(claude("""{"type":"result","is_error":true,"result":"Prompt is too long"}"""))
        expect(c.full)
        c.applyRecord(records("carried", listOf("full", "9000", "204000", "go", "172", "2", "1")))
        expect(!c.full && c.busy)
    }

    @Test fun aFreshStartEmptiesTheSessionAndTheContext() {
        var c = Chat("b", "/w")
        c.applyRecord(record("user", "go"))
        c.session = "s-1"
        c.meter = c.meter.copy(context = 4000, tokens = 900)
        c.applyRecord(record("fresh", ""))
        expect(c.session == "" && c.meter.context == 0L && c.meter.tokens == 900L)
        expect(c.items.lastOrNull()?.text == "Fresh start")
    }

    @Test fun aCommandsTimeIsTheLogs() {
        val use = claude($$"""{"type":"assistant","timestamp":"2026-12-24T20:27:26.314Z","message":{"content":[{"type":"tool_use","id":"t1","input":{"command":"sleep 5"}}]}}""")
        val result = claude($$"""{"type":"user","timestamp":"2026-12-24T20:27:31.578Z","message":{"content":[{"type":"tool_result","tool_use_id":"t1","content":""}]}}""")
        for (late in listOf(0L, 3600L)) {
            var c = Chat("1", "/w")
            c.applyRecord(records("user", listOf("go")))
            c.applyRecord(use)
            c.stamp(Instant.ofEpochSecond(1000))
            c.applyRecord(result)
            c.stamp(Instant.ofEpochSecond(1000 + late))
            expect(c.items[1].ms == 5264L)
        }
    }

    @Test fun aMessageLeftQueuedIsTakenBack() {
        val c = Chat("1", "/w")
        c.applyRecord(records("user", listOf("first")))
        for (text in listOf("same", "other", "same")) c.applyRecord(records("queued", listOf(text)))
        c.applyRecord(records("fail", listOf("Claude Code stopped.", "boom")))
        c.applyRecord(records("unqueued", listOf("2", "same")))
        expect(c.queue.map { it.text } == listOf("same", "other"))
        c.applyRecord(records("unqueued", listOf("7", "same")))
        c.applyRecord(records("unqueued", listOf("0", "never")))
        expect(c.queue.map { it.text } == listOf("other") && !c.busy)
    }

    @Test fun queuedMessagesWaitForTheirEcho() {
        var c = Chat("1", "/w")
        c.applyRecord(records("user", listOf("first")))
        c.applyRecord(records("queued", listOf("second")))
        expect(c.queue.size == 1)
        c.applyRecord("took\t1")
        expect(c.queue.size == 1)
        c.applyRecord("took\t1")
        expect(c.queue.isEmpty())
        expect(c.items.filter { it.kind == Kind.User }.size == 2)
    }

    @Test fun failuresStopAndSpecialRecords() {
        var c = Chat("1", "/w")
        c.applyRecord(records("user", listOf("go")))
        c.applyRecord("stop\t")
        expect(c.stopping)
        c.applyRecord("stopped\t")
        expect(!c.busy && c.items.lastOrNull()?.text == "Stopped")
        c.applyRecord(records("fail", listOf("Codex stopped.", "why")))
        expect(c.failed)
        c.applyRecord(record("archive", "yes"))
        expect(c.archived)
        c.applyRecord(record("name", "Named by hand"))
        expect(c.title == "Named by hand")
        c.applyRecord("at\t1700000000000000000")
        expect(c.active == Instant.ofEpochSecond(1_700_000_000))
        c.applyRecord(record("pick", "codex:gpt-6"))
        expect(c.agent == Agent.Codex)
    }

    @Test fun aWokenTurnSaysWhy() {
        var c = Chat("1", "/w")
        c.applyRecord(claude($$"""{"type":"system","subtype":"task_notification","tool_use_id":"t","summary":"Background command failed"}"""))
        c.applyRecord(claude($$"""{"type":"system","subtype":"init","model":"m","session_id":"s"}"""))
        expect(c.items.firstOrNull()?.kind == Kind.Wake)
        expect(c.busy)
    }

    @Test fun contextShares() {
        var c = Chat("1", "/w")
        c.applyRecord(records("user", listOf("a".repeat(400))))
        c.applyRecord(claude($$"""{"type":"assistant","message":{"usage":{"input_tokens":1100},"content":[{"type":"text","text":"ok"}]}}"""))
        val parts = c.contextShares
        expect(parts.sumOf { it.tokens } == 1100L)
        expect(parts.firstOrNull()?.label == "System prompt and tool")
        expect(c.heaviest(5).firstOrNull()?.note == "Message")
    }

    @Test fun handoffNamesTheTranscript() {
        var c = Chat("9-2", "ssh://m/home/u/p")
        c.applyRecord(records("user", listOf("Fix it")))
        expect(c.handoff("/home/u/p").contains("~/.final/chats/-home-u-p/9-2.md"))
    }

    @Test fun groupsByDay() {
        val now = Instant.parse("2026-12-24T10:00:00Z")
        fun back(d: Long) = now.minus(Duration.ofDays(d))
        expect(dayGroup(back(0), now, ZoneOffset.UTC) == "Today")
        expect(dayGroup(back(1), now, ZoneOffset.UTC) == "Yesterday")
        expect(dayGroup(back(7), now, ZoneOffset.UTC) == "Previous 7 days")
        expect(dayGroup(back(30), now, ZoneOffset.UTC) == "Previous 30 days")
        expect(dayGroup(back(60), now, ZoneOffset.UTC) == "October")
        expect(dayGroup(Instant.parse("2026-01-05T00:00:00Z"), now, ZoneOffset.UTC) == "January")
        expect(dayGroup(Instant.parse("2025-12-30T00:00:00Z"), now, ZoneOffset.UTC) == "2025")
        var c = Chat("1", "/w")
        c.applyRecord("at\t1798128404664411218")
        c.applyRecord("at\t1798128504664411218")
        expect(c.started!! < c.active!!)
    }

    @Test fun forkOrigin() {
        var f = Chat("f1", "/w")
        f.applyRecord(records("origin", listOf("c1", "Fix the login", "transcript")))
        f.applyRecord(record("user", "Continue from our previous chat"))
        expect(f.origin == "c1" && f.originTitle == "Fix the login" && f.originKind == "transcript" && f.title == "Fork of Fix the login")
        f.applyRecord(record("name", "Login, again"))
        expect(f.title == "Login, again")
    }

    @Test fun botRecords() {
        var b = Chat("b", "/w")
        b.applyRecord(records("bot", listOf("Pip", "42")))
        b.applyRecord(record("user", "make two files"))
        expect(b.bot == "Pip" && b.seed == 42uL && b.title == "Pip" && b.isBot)
        var k = Chat("k", "/w")
        k.applyRecord(record("parent", "b"))
        expect(k.parent == "b" && k.kidState == "new")
        k.applyRecord(record("user", "one"))
        k.applyRecord("claude\t" + $$"""{"type":"assistant","message":{"content":[{"type":"text","text":"Made one.txt\nand checked it"}]}}""")
        expect(k.kidState == "working" && k.kidLast == "and checked it")
        k.applyRecord("claude\t" + $$"""{"type":"result","subtype":"success","duration_ms":1000}""")
        expect(k.kidState == "done" && k.kidLast == "Made one.txt")
        b.applyRecord("claude\t" + $$"""{"type":"result","subtype":"success","duration_ms":1000}""")
        b.applyRecord(record("wake", "One file ended"))
        expect(b.busy && b.items.lastOrNull()?.kind == Kind.Wake && b.items.lastOrNull()?.text == "One file ended")
        expect(botWords(BotState.Waiting, 2) == "Waiting on 2 subagents" && botWords(BotState.Working, 1) == "Working · 1 subagent")
    }

    // A new bot is made with its first message, as the Mac's window makes it: the bot line with its
    // name, seed and notes, then its model, then the message.
    @Test fun newBotLines() {
        val p = Project(Machine(Remote.of("ssh://u@h")!!, Provider.Ssh), "/w")
        val id = p.newBot(42uL)
        expect(p.chat(id)?.bot == "Miso" && p.plain(p.chat(id)!!) == false)
        p.shuffle(id, 0uL)
        expect(p.chat(id)?.bot == "Rumi" && p.chat(id)?.seed == 0uL)
        p.botNotes = p.botNotes + (id to "Keep it short")
        p.send(id, "make two files", pick = "claude-opus-4-5")
        expect(p.outbox == listOf(
            records("bot\t${id}\t/w", listOf("Rumi", "0", "Keep it short")) + "\n",
            records("pick\t${id}\t/w", listOf("claude-opus-4-5")) + "\n",
            records("send\t${id}\t/w", listOf("make two files")) + "\n",
        ))
    }

    @Test fun aBotsSchedulesReadAsTheServerWritesThem() {
        var c = Chat("1-1", "/w")
        c.applyRecord(records("bot", listOf("Ledger", "7")))
        // A line as the server wrote it, six parts a schedule.
        c.applyRecord("schedules\t\"at 2026-12-25 14:52\"\t\"Look at the queue\"\t\"1798203120000000000\"\t\"1798201329472982000\"\t\"0\"\t\"2026-12-25 14:52\"\t\"0 9 * * 1-5\"\t\"Read the overnight CI failures\\nand file what is new\"\t\"1798441200000000000\"\t\"0\"\t\"2\"\t\"2026-12-28 09:00\"")
        expect(c.schedules.size == 2)
        expect(c.schedules[0].once && c.schedules[0].next == 1798203120000000000L && c.schedules[0].local == "2026-12-25 14:52")
        expect(c.schedules[1].line == "Read the overnight CI failures" && c.schedules[1].missed == 2 && !c.schedules[1].once)
        expect(c.schedules[0].words("2026-12-25") == "Once · 14:52")
        expect(c.schedules[1].words("2026-12-25") == "Weekdays at 09:00 · next Dec 28 at 09:00")
        expect(c.schedules[1].words("2025-12-25") == "Weekdays at 09:00 · next Dec 28, 2026 at 09:00")
        expect(c.timersLabel("2026-12-25") == "2 · next 14:52")
        // None is a record too; a missed run is a notice in the transcript.
        c.applyRecord("schedules\t")
        expect(c.schedules.isEmpty() && c.timersLabel("2026-12-25") == "")
        c.applyRecord(records("missed", listOf("Check the deploy queue (2 runs)")))
        expect(c.items.lastOrNull()?.kind == Kind.Notice && c.items.lastOrNull()?.text == "Missed: Check the deploy queue (2 runs)")
        // A chat of an older server has none, and reads the same.
        var old = Chat("1-2", "/w")
        old.applyRecord(records("bot", listOf("Pip", "3")))
        expect(old.schedules.isEmpty())
    }

    @Test fun aCronIsSaidInWordsWherePlain() {
        for ((cron, words) in listOf("* * * * *" to "Every minute", "*/15 * * * *" to "Every 15 minutes", "30 * * * *" to "Hourly at :30", "0 9 * * *" to "Daily at 09:00", "5 18 * * 1-5" to "Weekdays at 18:05", "0 9 * * 1" to "Mondays at 09:00", "0 9 * * 7" to "Sundays at 09:00", "0 0 1 * *" to "Monthly on day 1 at 00:00")) {
            expect(cronWords(cron) == words)
        }
        for (cron in listOf("0 9 * 1 *", "0,30 9 * * *", "0 9-17 * * *", "0 9 1 * 1", "*/0x * * * *", "every day")) { expect(cronWords(cron) == cron) }
    }

    @Test fun aBotsFoldersReadAsTheServerWritesThem() {
        var c = Chat("1-1", "/w")
        c.applyRecord(records("bot", listOf("Ledger", "7")))
        expect(c.places == listOf("/w"))
        // As the server writes them: the folders past the first, its place.
        c.applyRecord("folders\t\"/api\"\t\"/web\"")
        expect(c.places == listOf("/w", "/api", "/web"))
        c.applyRecord(records("place", listOf("/api")))
        c.applyRecord("folders\t\"/w\"\t\"/web\"")
        expect(c.cwd == "/api" && c.places == listOf("/api", "/w", "/web"))
        // Down to one, the record is empty; a chat of an older server has its one.
        c.applyRecord("folders\t")
        expect(c.places == listOf("/api"))
        var old = Chat("1-2", "/w")
        old.applyRecord(records("bot", listOf("Pip", "3")))
        expect(old.folders.isEmpty() && old.places == listOf("/w"))
        // What it keeps in its own folder, as its server counts it.
        c.applyRecord("kept\t\"3\"\t\"4300\"")
        expect(c.keptFiles == 3 && c.keptBytes == 4300L && old.keptFiles == 0)
    }

    // The queue's records, as server/chats/chat_tests.blood and server/server_tests.blood have them.
    @Test fun theQueueIsWhatTheServerSaysOfIt() {
        val c = Chat("1", "/w")
        for (r in listOf(record("user", "go"), "took\t1") + listOf("one", "two", "three").map { record("queued", it) }) c.applyRecord(r)
        expect((0..2).map(c::standsAs) == listOf("Next", "Then", "Then"))
        // Asked for now, it goes first; a second one is behind it.
        c.applyRecord(records("now", listOf("2", "three")))
        c.applyRecord("stop\t")
        c.applyRecord(records("now", listOf("2", "two")))
        expect(c.queue.map { it.text } == listOf("three", "two", "one"))
        c.applyRecord("claude\t{\"type\":\"result\",\"is_error\":true,\"result\":\"interrupted\"}")
        expect(c.busy && c.items.last().text.startsWith("Stopped"))
        c.applyRecord("gave\t1")
        expect(c.standsAs(0) == "Going in" && c.standsAs(1) == "Next")
        c.applyRecord("took\t1")
        expect(c.items.last().text == "three" && c.queue.map { it.text } == listOf("two", "one") && c.queue.none { it.now })
        // Given together; the CLI gives one back.
        c.applyRecord("gave\t2")
        c.applyRecord("back\t0")
        expect(c.queue.map { it.lot } == listOf(Lot.Given, Lot.Waits) && c.queue[1].text == "one")
        // It went before it said it read the other: only the person knows whether that goes again.
        c.applyRecord(records("fail", listOf("Codex stopped.", "")))
        expect(!c.busy && c.standsAs(0) == "Maybe not read" && c.standsAs(1) == "Not sent")
    }

    @Test fun aTurnThatFailsLeavesTheQueueAndOneThatEndsGoesOn() {
        for (failed in listOf(false, true)) {
            val c = Chat("1", "/w")
            for (r in listOf(record("user", "go"), "took\t1", record("queued", "one"), "claude\t{\"type\":\"result\",\"is_error\":$failed,\"result\":\"boom\"}")) c.applyRecord(r)
            expect(c.busy == !failed && c.queue.size == 1)
        }
    }

    @Test fun aMessagesPlaceIsItsOwnWhateverBecameOfTheQueue() {
        val c = Chat("1", "/w")
        for (r in listOf(record("user", "go")) + listOf("one", "two", "two").map { record("queued", it) }) c.applyRecord(r)
        c.beginsAt(7)
        for (r in listOf(records("now", listOf("2", "two")), records("unqueued", listOf("1", "one")), "gave\t1", "took\t1")) c.applyRecord(r)
        expect(c.spots == listOf(Spot(8) to "go", Spot(8, 1) to "one", Spot(8, 2) to "two", Spot(8, 3) to "two"))
    }

    @Test fun aTurnThatFailsBeforeItBeganLeavesItsMessageToSend() {
        val c = Chat("1", "/w")
        val failed = "claude\t{\"type\":\"result\",\"is_error\":true,\"result\":\"no such session\"}"
        for (r in listOf(record("user", "go"), "took\t1", record("queued", "one"), failed, "gave\t1", failed)) c.applyRecord(r)
        expect(!c.busy && c.standsAs(0) == "Not sent")
    }

    @Test fun aTurnThePersonStoppedCanGoOn() {
        val end = "claude\t{\"type\":\"result\",\"duration_ms\":134000}"
        fun stopped(stop: String, vararg then: String) = Chat("1", "/w").also { c -> for (r in listOf(records("user", listOf("build it")), "took\t1", stop, end) + then) c.applyRecord(r) }
        val c = stopped("stop\t1700000000000000000")
        expect(c.paused == 1700000000000000000 && c.pausedAt == c.items.last() && c.items.last().text == "Stopped after 2m 14s")
        // Not one its agent stopped, nor once something began or was said to be over.
        expect(stopped("stop\t").paused == 0L)
        expect(stopped("stop\t17", records("user", listOf("never mind"))).paused == 0L)
        expect(stopped("stop\t17", records("user", listOf("never mind")), end).paused == 0L)
        expect(stopped("stop\t17", records("wake", listOf("Continued", "continued"))).paused == 0L)
        expect(stopped("stop\t17", records("archive", listOf("yes"))).paused == 0L)
        expect(stopped("stop\t17", records("origin", listOf("2", "Its title"))).paused == 0L)
        // What it did to others after is no turn.
        expect(stopped("stop\t17", records("noted", listOf("stop", "3", "Stop sent: One"))).paused == 17L)
        // A row says it, past what an older server's says.
        val parts = listOf("/w", "", "", "", "", "0", "", "", "0", "0", "", "", "yes", "2", "stopped", "Stopped", "1", "0", "0", "0", "0", "0", "0", "0", "0", "")
        val row = Chat("1", "/w")
        row.applyRecord(records("list", parts + listOf("", "", "", "", "17")))
        expect(row.paused == 17L)
        row.applyRecord(records("list", parts))
        expect(row.paused == 0L)
    }
}
