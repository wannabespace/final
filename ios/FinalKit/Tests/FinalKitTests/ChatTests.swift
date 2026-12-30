import Testing
import Foundation
@testable import FinalKit

private func claude(_ json: String) -> String { "claude\t" + json }

@Test func aTurnReplays() {
    var c = Chat(id: "1-1", cwd: "/w")
    c.apply(record: records("user", ["Run the tests"]))
    #expect(c.busy && c.waiting)
    #expect(c.title == "Run the tests")
    c.apply(record: claude(#"{"type":"stream_event","event":{"type":"content_block_start","content_block":{"type":"text"}}}"#))
    c.apply(record: claude(#"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"text":"Hel"}}}"#))
    c.apply(record: claude(#"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"text":"lo"}}}"#))
    #expect(c.items.last?.text == "Hello")
    #expect(c.items.last?.done == false)
    c.apply(record: claude(#"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t","input":{"command":"ls","description":"List files"}}]}}"#))
    c.apply(record: claude(#"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t","content":"a\nb"}]}}"#))
    c.apply(record: claude(#"{"type":"assistant","message":{"content":[{"type":"text","text":"Done."}]}}"#))
    c.apply(record: claude(#"{"type":"result","duration_ms":3000,"model_usage_since_last_result":{"m":{"inputTokens":10,"outputTokens":5,"contextWindow":1000}}}"#))
    #expect(!c.busy)
    #expect(c.items.map(\.kind) == [.user, .assistant, .tool, .assistant, .notice])
    #expect(c.items[2].output == "a\nb")
    #expect(c.items.last?.text == "Worked for 3s")
    #expect(c.meter.turns == 1)
    #expect(!c.meter.priced)
    #expect(c.meter.line == "15 tokens (0% cached) · 3s")
    #expect(c.items.map(\.id) == [0, 1, 2, 3, 4])
}

@Test func aTurnsEndIsUnseenUntilRead() {
    var c = Chat(id: "1", cwd: "/w")
    for line in [records("user", ["go"]), claude(#"{"type":"result","duration_ms":1000}"#)] { c.apply(record: line) }
    #expect(!c.busy && c.unread)
    c.apply(record: record("read", ""))
    #expect(!c.unread)
    c.apply(record: records("user", ["again"]))
    c.apply(record: records("fail", ["Claude Code stopped.", ""]))
    #expect(c.unread)
    c.apply(record: record("archive", "yes"))
    #expect(!c.unread)
}

@Test func briefsReadAsTheServerSendsThem() {
    let b = Brief(decodeAll(String(records("brief", ["x", "/p2.worktrees/t", "Fix it", "unseen", "9"]).dropFirst(6))))
    #expect(b?.id == "x" && b?.state == "unseen" && b?.active == 9)
    #expect(b?.within("/p2") == true && b?.within("/p") == false)
    #expect(Brief(["*"]) == nil)
}

@Test func aBannerSaysHowATurnEnded() {
    var c = Chat(id: "c", cwd: "/w")
    c.items = [Item(kind: .user, text: "go"), Item(kind: .assistant, text: "\n  All done.\nMore.")]
    #expect(c.ended == "All done.")
    c.items.append(Item(kind: .assistant, text: String(repeating: "x", count: 200)))
    #expect(c.ended == String(repeating: "x", count: 120) + "…")
    c.items.append(Item(kind: .error, text: "Not signed in"))
    #expect(c.ended == "Failed: Not signed in")
    c.items += [Item(kind: .user, text: "again"), Item(kind: .notice, text: "Stopped after 3s")]
    #expect(c.ended == "Stopped")
    c.items.append(Item(kind: .user, text: "more"))
    #expect(c.ended == "Finished")
}

@Test func aCompactedContextSaysSo() {
    var c = Chat(id: "b", cwd: "/w")
    for e in parseEvents(#"{"type":"system","subtype":"compact_boundary","compact_metadata":{"trigger":"auto","pre_tokens":400100,"post_tokens":8680}}"#) { c.apply(e) }
    #expect(c.items.last?.text == "Context compacted by Claude Code" && c.meter.context == 8680)
    #expect(parseEvents(#"{"type":"system","subtype":"compact_boundary"}"#) == [.compacted(tokens: 0)])
}

/// The records of a compaction as the server writes them (server/chats/compaction_tests.blood says the same words).
@Test func aCompactionIsOneRowAndTheChatWorksThroughIt() {
    var c = Chat(id: "c", cwd: "/w")
    let done = claude(#"{"type":"result","duration_ms":8000,"model_usage_since_last_result":{"m":{"inputTokens":12000,"contextWindow":272000}}}"#)
    c.apply(record: records("user", ["fix the login"]))
    c.apply(record: claude(#"{"type":"assistant","message":{"usage":{"context_tokens":204000},"content":[{"type":"text","text":"The cookie expires first."}]}}"#))
    c.apply(record: "cut\t")
    c.apply(record: claude(#"{"type":"result","is_error":true,"result":"interrupted"}"#))
    #expect(c.busy && !c.unread && c.items.count == 2)
    c.apply(record: records("wake", ["Compacting", "handover", "line"]))
    #expect(c.handing && c.items.last?.carryWords == "Compacting…")
    c.apply(record: claude(#"{"type":"assistant","message":{"content":[{"type":"text","text":"Tests are next."}]}}"#))
    c.apply(record: records("queued", ["and the docs"]))
    c.apply(record: done)
    #expect(c.busy)
    c.apply(record: records("carried", ["line", "204000", "204000", "go", "172", "2", "1"]))
    #expect(c.busy && !c.unread && !c.handing && c.session == "" && c.meter.context == 0 && c.meter.window == 272000)
    #expect(c.items.last?.text == "Tests are next." && c.items.last?.carryWords == "Compacted · 204K to about 46 tokens" && c.queue.count == 1)
    c.apply(record: records("wake", ["Going on", "carried"]))
    c.apply(record: claude(#"{"type":"assistant","message":{"usage":{"context_tokens":3000},"content":[{"type":"text","text":"Done."}]}}"#))
    #expect(c.contextShares.reduce(0) { $0 + $1.tokens } == 3000 && c.contextShares.contains { $0.label == "Carried over" && $0.tokens == 45 })
    // Stopped by the person within it, nothing goes on.
    c.apply(record: records("wake", ["Compacting", "handover", "line"]))
    c.apply(record: "stop\t")
    c.apply(record: claude(#"{"type":"result","is_error":true,"result":"interrupted"}"#))
    c.apply(record: records("carried", ["line", "9000", "204000", "stopped", "172", "2", "1"]))
    #expect(!c.busy && !c.stopping && c.items.last?.detail == "Stopped" && c.meter.turns == 1 && c.ended == "Done.")
}

@Test func aMoveTakesPlaceWithTheCutItsHandOverEndsIn() {
    let done = claude(#"{"type":"result","result":"ok"}"#)
    var c = Chat(id: "b", cwd: "/w")
    for r in [record("bot", "Pip"), record("user", "go"), done, records("wake", ["Compacting", "handover", "moved", record("pick", "codex:gpt-5") + "\n" + record("place", "/api")])] { c.apply(record: r) }
    #expect(c.pick == "" && c.cwd == "/w" && c.busy)
    for r in [done, records("carried", ["moved", "9000", "204000", "", "172", "2", "1"])] { c.apply(record: r) }
    #expect(c.pick == "codex:gpt-5" && c.cwd == "/api" && !c.busy && c.items.last?.input == "")
}

@Test func aCutTurnSaysAllOfItsWorkAndOneThatEndedByItselfEnds() {
    let ran = claude(#"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t1","input":{"command":"make"}}]}}"#)
    let said = claude(#"{"type":"assistant","message":{"content":[{"type":"text","text":"Built."}]}}"#)
    let cut = claude(#"{"type":"result","subtype":"error_during_execution","is_error":true,"duration_ms":5000}"#)
    let done = claude(#"{"type":"result","subtype":"success","duration_ms":7000,"result":"Built."}"#)
    var c = Chat(id: "b", cwd: "/w")
    for r in [record("user", "go"), ran, record("cut", ""), cut, records("carried", ["line", "9000", "204000", "go", "172", "2", "1"]), records("wake", ["Going on", "carried"]), ran, said, done] { c.apply(record: r) }
    #expect(!c.busy && c.items.last?.text == "Worked for 12s")
    c = Chat(id: "b", cwd: "/w")
    for r in [record("user", "go"), ran, record("cut", ""), said, done] { c.apply(record: r) }
    #expect(!c.busy && c.items.last?.text == "Worked for 7s")
}

@Test func aHandOverThatFailedSaysSoAndOneThatPassesLeavesTheSession() {
    let done = claude(#"{"type":"result","duration_ms":8000,"result":"ok"}"#)
    let failed = claude(#"{"type":"result","is_error":true,"result":"API Error: 529 Overloaded"}"#)
    let asks = claude(#"{"type":"assistant","message":{"content":[{"type":"text","text":"It is ready. Should I deploy it?"}]}}"#)
    for (last, then) in [("carried", ""), ("uncut", ""), ("uncut", "next")] {
        var c = Chat(id: "b", cwd: "/w")
        for r in [record("user", "go"), claude(#"{"type":"system","subtype":"init","session_id":"s1","model":"m"}"#), asks, done, records("wake", ["Compacting", "handover", "line"])] { c.apply(record: r) }
        if then == "next" { c.apply(record: records("queued", ["more"])) }
        c.apply(record: failed)
        c.apply(record: "read\t")
        c.apply(record: last == "carried" ? records("carried", ["line", "9000", "204000", "", "172", "2", "1"]) : record("uncut", then))
        #expect(c.busy == (then == "next") && !c.handing && !c.unread && c.asksAs == "Should I deploy it?")
        if last == "carried" { #expect(c.items.last?.carryWords == "Compacted · 9K to about 43 tokens · no hand-over" && c.session.isEmpty) } else {
            #expect(c.session == "s1" && c.items.last?.kind == .notice && c.items.last?.text.hasPrefix("Not compacted: ") == true && !c.items.contains { $0.kind == .carry })
        }
        #expect(Set(c.items.map(\.id)).count == c.items.count)
    }
}

@Test func aHandOverThatFailedAtALimitHoldsNothingAndTellsNothingNew() {
    var c = Chat(id: "b", cwd: "/w")
    let limited = claude(#"{"type":"result","is_error":true,"result":"You've hit your session limit · resets 3:45pm"}"#)
    for r in [record("user", "go"), limited] { c.apply(record: r) }
    let n = c.count
    #expect(c.limitItem != nil)
    // Asked and failed twice: each says so, and the old limit holds nothing.
    for _ in 0..<2 {
        for r in [records("wake", ["Compacting", "handover", "asked"]), limited, record("uncut", "")] { c.apply(record: r) }
        #expect(c.limitItem == nil && c.count == n && c.items.last?.text.hasPrefix("Not compacted: ") == true)
    }
    // A turn after it counts whole, and its own limit is its own.
    for r in [record("user", "again"), limited] { c.apply(record: r) }
    #expect(c.count == c.items.count && c.limitItem == c.items.count - 1)
}

@Test func aNoticeOfTheCLIsOwnCompactionHasItsIdAndALimitBeforeOneHoldsNothing() {
    var c = Chat(id: "b", cwd: "/w")
    for r in [record("user", "go"), claude(#"{"type":"system","subtype":"compact_boundary"}"#), claude(#"{"type":"assistant","message":{"content":[{"type":"text","text":"Done."}]}}"#)] { c.apply(record: r) }
    #expect(c.items.map(\.id) == [0, 1, 2])
    c.apply(record: claude(#"{"type":"result","is_error":true,"result":"You've hit your session limit · resets 3:45pm"}"#))
    #expect(c.limitItem != nil && !c.full)
    c.apply(record: records("carried", ["moved", "9000", "204000", "", "172", "2", "1"]))
    #expect(c.limitItem == nil)
    c.apply(record: record("user", "again"))
    c.apply(record: claude(#"{"type":"result","is_error":true,"result":"Prompt is too long"}"#))
    #expect(c.full)
    c.apply(record: records("carried", ["full", "9000", "204000", "go", "172", "2", "1"]))
    #expect(!c.full && c.busy)
}

@Test func aFreshStartEmptiesTheSessionAndTheContext() {
    var c = Chat(id: "b", cwd: "/w")
    c.apply(record: record("user", "go"))
    c.session = "s-1"
    c.meter.context = 4000
    c.meter.tokens = 900
    c.apply(record: record("fresh", ""))
    #expect(c.session == "" && c.meter.context == 0 && c.meter.tokens == 900)
    #expect(c.items.last?.text == "Fresh start")
}

@Test func aCommandsTimeIsTheLogs() {
    let use = claude(#"{"type":"assistant","timestamp":"2026-12-24T20:27:26.314Z","message":{"content":[{"type":"tool_use","id":"t1","input":{"command":"sleep 5"}}]}}"#)
    let result = claude(#"{"type":"user","timestamp":"2026-12-24T20:27:31.578Z","message":{"content":[{"type":"tool_result","tool_use_id":"t1","content":""}]}}"#)
    for late in [0.0, 3600.0] {
        var c = Chat(id: "1", cwd: "/w")
        c.apply(record: records("user", ["go"]))
        c.apply(record: use)
        c.stamp(Date(timeIntervalSince1970: 1000))
        c.apply(record: result)
        c.stamp(Date(timeIntervalSince1970: 1000 + late))
        #expect(c.items[1].ms == 5264)
    }
}

@Test func aMessageLeftQueuedIsTakenBack() {
    var c = Chat(id: "1", cwd: "/w")
    c.apply(record: records("user", ["first"]))
    for text in ["same", "other", "same"] { c.apply(record: records("queued", [text])) }
    c.apply(record: records("fail", ["Claude Code stopped.", "boom"]))
    c.apply(record: records("unqueued", ["2", "same"]))
    #expect(c.queue.map(\.text) == ["same", "other"])
    c.apply(record: records("unqueued", ["7", "same"]))
    c.apply(record: records("unqueued", ["0", "never"]))
    #expect(c.queue.map(\.text) == ["other"] && !c.busy)
}

@Test func queuedMessagesWaitForTheirEcho() {
    var c = Chat(id: "1", cwd: "/w")
    c.apply(record: records("user", ["first"]))
    c.apply(record: records("queued", ["second"]))
    #expect(c.queue.count == 1)
    c.apply(record: "took\t1")
    #expect(c.queue.count == 1)
    c.apply(record: "took\t1")
    #expect(c.queue.isEmpty)
    #expect(c.items.filter { $0.kind == .user }.count == 2)
}

@Test func failuresStopAndSpecialRecords() {
    var c = Chat(id: "1", cwd: "/w")
    c.apply(record: records("user", ["go"]))
    c.apply(record: "stop\t")
    #expect(c.stopping)
    c.apply(record: "stopped\t")
    #expect(!c.busy && c.items.last?.text == "Stopped")
    c.apply(record: records("fail", ["Codex stopped.", "why"]))
    #expect(c.failed)
    c.apply(record: record("archive", "yes"))
    #expect(c.archived)
    c.apply(record: record("name", "Named by hand"))
    #expect(c.title == "Named by hand")
    c.apply(record: "at\t1700000000000000000")
    #expect(c.active == Date(timeIntervalSince1970: 1_700_000_000))
    c.apply(record: record("pick", "codex:gpt-6"))
    #expect(c.agent == .codex)
}

@Test func aWokenTurnSaysWhy() {
    var c = Chat(id: "1", cwd: "/w")
    c.apply(record: claude(#"{"type":"system","subtype":"task_notification","tool_use_id":"t","summary":"Background command failed"}"#))
    c.apply(record: claude(#"{"type":"system","subtype":"init","model":"m","session_id":"s"}"#))
    #expect(c.items.first?.kind == .wake)
    #expect(c.busy)
}

@Test func contextShares() {
    var c = Chat(id: "1", cwd: "/w")
    c.apply(record: records("user", [String(repeating: "a", count: 400)]))
    c.apply(record: claude(#"{"type":"assistant","message":{"usage":{"input_tokens":1100},"content":[{"type":"text","text":"ok"}]}}"#))
    let parts = c.contextShares
    #expect(parts.reduce(0) { $0 + $1.tokens } == 1100)
    #expect(parts.first?.label == "Built-in instructions" && parts.count <= 4)
    #expect(zip(parts, parts.dropFirst()).allSatisfy { $0.tokens >= $1.tokens })
}

@Test func meterSays() {
    func at(_ p: Int) -> String { var m = Meter(); m.context = p; m.window = 100; return m.says }
    #expect(at(0) == "Plenty of room" && at(49) == "Plenty of room" && at(50) == "Over half full" && at(79) == "Over half full")
    #expect(at(80) == "Getting full" && at(94) == "Getting full" && at(95) == "Nearly full" && at(99) == "Nearly full")
    #expect(at(100) == "Full" && at(120) == "Full")
    var none = Meter(); none.context = 53600
    #expect(none.says == "53.6K tokens so far" && none.percent == "")
}

@Test func roomNote() {
    func m(_ c: Int) -> Meter { var m = Meter(); m.context = c; m.window = 1_000_000; return m }
    #expect(m(53600).roomNote(who: "Claude") == "53.6K of the 1M tokens Claude can hold at once.")
    #expect(m(200000).roomNote(who: "Codex") == "200K of the 1M tokens Codex can hold at once.\nIt is compacted once a turn ends past 400K.")
    #expect(m(410000).roomNote(who: "Pip") == "410K of the 1M tokens Pip can hold at once.\nIt is compacted before its next turn.")
    #expect(m(1_200_000).percent == "100%" && m(50000).percent == "5%")
    var none = Meter(); none.context = 53600
    #expect(none.roomNote(who: "Grok") == "Grok does not say how much it can hold, so Final cannot tell how full this is.")
}

@Test func partWords() {
    #expect(shareWords(7, 100) == "very little" && shareWords(8, 100) == "about a tenth" && shareWords(18, 100) == "about a quarter")
    #expect(shareWords(30, 100) == "about a third" && shareWords(42, 100) == "about half" && shareWords(59, 100) == "about two thirds")
    #expect(shareWords(71, 100) == "about three quarters" && shareWords(84, 100) == "about three quarters" && shareWords(85, 100) == "nearly all")
    #expect(shareWords(0, 0) == "")
}

@Test func spentLines() {
    var own = Meter(); own.turns = 1; own.tokens = 1_200_000; own.cached = 1_104_000; own.cost = 1.21; own.priced = true; own.ms = 307_000
    #expect(spentLines(Meter(), kids: Meter(), name: "") == [])
    #expect(spentLines(own, kids: Meter(), name: "") == ["$1.21 for 5m 7s of work", "1.2M tokens in all, 92% of them cached"])
    own.priced = false
    #expect(spentLines(own, kids: Meter(), name: "").first == "5m 7s of work")
    var bot = Meter(); bot.turns = 1; bot.tokens = 2000; bot.cached = 1000; bot.ms = 3000
    var kid = Meter(); kid.turns = 1; kid.tokens = 1000; kid.ms = 1000
    #expect(spentLines(bot, kids: kid, name: "Pip") == ["4s of work, subagents included", "3K tokens in all, 33% of them cached", "Pip: 2K tokens (50% cached) · 3s", "Subagents: 1K tokens (0% cached) · 1s"])
    #expect(spentLines(Meter(), kids: kid, name: "Pip")[2] == "Pip: none yet")
    var m = Meter(); m.turns = 1; m.context = 53600; m.window = 1_000_000; m.tokens = 1_200_000; m.cached = 1_104_000; m.cost = 1.21; m.priced = true; m.ms = 307_000
    #expect(m.said(busy: false) == "Plenty of room, 5% full. 1.2M tokens (92% cached), $1.21, 5m 7s")
    #expect(m.said(busy: true) == "Plenty of room, 5% full.")
}

@Test func handoffNamesTheTranscript() {
    var c = Chat(id: "9-2", cwd: "ssh://m/home/u/p")
    c.apply(record: records("user", ["Fix it"]))
    #expect(c.handoff(pathThere: "/home/u/p").contains("~/.final/chats/-home-u-p/9-2.md"))
}

@Test func groupsByDay() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 10))!
    let back = { (d: Int) in cal.date(byAdding: .day, value: -d, to: now)! }
    #expect(dayGroup(back(0), now: now, calendar: cal) == "Today")
    #expect(dayGroup(back(1), now: now, calendar: cal) == "Yesterday")
    #expect(dayGroup(back(7), now: now, calendar: cal) == "Previous 7 days")
    #expect(dayGroup(back(30), now: now, calendar: cal) == "Previous 30 days")
    #expect(dayGroup(back(60), now: now, calendar: cal) == "October")
    #expect(dayGroup(cal.date(from: DateComponents(year: 2026, month: 1, day: 5))!, now: now, calendar: cal) == "January")
    #expect(dayGroup(cal.date(from: DateComponents(year: 2025, month: 12, day: 30))!, now: now, calendar: cal) == "2025")
    var c = Chat(id: "1", cwd: "/w")
    c.apply(record: "at\t1798128404664411218")
    c.apply(record: "at\t1798128504664411218")
    #expect(c.started! < c.active!)
}

@Test func forkOrigin() {
    var f = Chat(id: "f1", cwd: "/w")
    f.apply(record: records("origin", ["c1", "Fix the login", "transcript"]))
    f.apply(record: record("user", "Continue from our previous chat"))
    #expect(f.origin == "c1" && f.originTitle == "Fix the login" && f.originKind == "transcript" && f.title == "Fork of Fix the login")
    f.apply(record: record("name", "Login, again"))
    #expect(f.title == "Login, again")
}

@Test func botRecords() {
    var b = Chat(id: "b", cwd: "/w")
    b.apply(record: records("bot", ["Pip", "42"]))
    b.apply(record: record("user", "make two files"))
    #expect(b.bot == "Pip" && b.seed == 42 && b.title == "Pip" && b.isBot)
    var k = Chat(id: "k", cwd: "/w")
    k.apply(record: record("parent", "b"))
    #expect(k.parent == "b" && k.kidState == "new")
    k.apply(record: record("user", "one"))
    k.apply(record: "claude\t" + #"{"type":"assistant","message":{"content":[{"type":"text","text":"Made one.txt\nand checked it"}]}}"#)
    #expect(k.kidState == "working" && k.kidLast == "and checked it")
    k.apply(record: "claude\t" + #"{"type":"result","subtype":"success","duration_ms":1000}"#)
    #expect(k.kidState == "done" && k.kidLast == "Made one.txt")
    b.apply(record: "claude\t" + #"{"type":"result","subtype":"success","duration_ms":1000}"#)
    b.apply(record: record("wake", "One file ended"))
    #expect(b.busy && b.items.last?.kind == .wake && b.items.last?.text == "One file ended")
    #expect(botWords(.waiting, 2) == "Waiting on 2 subagents" && botWords(.working, 1) == "Working · 1 subagent")
}

/// A new bot is made with its first message, as the Mac's window makes it: the bot line with its
/// name and seed, then its model, then the message.
@MainActor @Test func newBotLines() {
    let p = Project(machine: Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), path: "/w")
    let id = p.newBot(42)
    #expect(p.chat(id)?.bot == "Miso" && p.plain(p.chat(id)!) == false)
    p.shuffle(id, 0)
    #expect(p.chat(id)?.bot == "Rumi" && p.chat(id)?.seed == 0)
    p.send(id, text: "make two files", pick: "claude-opus-4-5")
    #expect(p.outbox == [
        records("bot\t\(id)\t/w", ["Rumi", "0"]) + "\n",
        records("pick\t\(id)\t/w", ["claude-opus-4-5"]) + "\n",
        records("send\t\(id)\t/w", ["make two files"]) + "\n",
    ])
}

@Test func aBotsSchedulesReadAsTheServerWritesThem() {
    var c = Chat(id: "1-1", cwd: "/w")
    c.apply(record: records("bot", ["Ledger", "7"]))
    // A line as the server wrote it, six parts a schedule.
    c.apply(record: "schedules\t\"at 2026-12-25 14:52\"\t\"Look at the queue\"\t\"1798203120000000000\"\t\"1798201329472982000\"\t\"0\"\t\"2026-12-25 14:52\"\t\"0 9 * * 1-5\"\t\"Read the overnight CI failures\\nand file what is new\"\t\"1798441200000000000\"\t\"0\"\t\"2\"\t\"2026-12-28 09:00\"")
    #expect(c.schedules.count == 2)
    #expect(c.schedules[0].once && c.schedules[0].next == 1798203120000000000 && c.schedules[0].local == "2026-12-25 14:52")
    #expect(c.schedules[1].line == "Read the overnight CI failures" && c.schedules[1].missed == 2 && !c.schedules[1].once)
    // Said on the phone's clock (bots/bots_view_tests.blood's cases): the machine keeps UTC+2; 09:00 UTC.
    let noon: Int64 = 1798200000000000000
    let morning = noon - 3 * 3_600_000_000_000
    #expect(c.schedules[0].machineZone == 7200 && c.schedules[1].machineZone == 7200)
    #expect(c.schedules[0].words(now: morning, zone: 7200) == "Once · 14:52")
    #expect(c.schedules[1].words(now: morning, zone: 7200) == "Weekdays at 09:00 · next Dec 28 at 09:00")
    #expect(c.schedules[1].words(now: morning, zone: 0) == "Weekdays at 09:00 UTC+2 · next Dec 28 at 07:00")
    #expect(c.timersLabel(now: morning, zone: 0) == "2 · next 12:52")
    // Within the hour, the minutes left, never none.
    #expect(c.timersLabel(now: 1798203120000000000 - 120_000_000_000, zone: 0) == "2 · in 2 min")
    #expect(c.schedules[0].words(now: 1798203120000000000 - 1_000_000_000, zone: 0) == "Once · in 1 min")
    #expect(nextShort(noon + 3_600_000_000_000, now: noon, zone: 7200) == "15:00" && nextShort(0, now: noon, zone: 0) == "")
    #expect(zoneName(0) == "UTC" && zoneName(-12600) == "UTC-3:30" && zoneName(7200) == "UTC+2")
    // None is a record too; a missed run is a notice in the transcript.
    c.apply(record: "schedules\t")
    #expect(c.schedules.isEmpty && c.timersLabel(now: noon, zone: 0) == "")
    c.apply(record: records("missed", ["Check the deploy queue (2 runs)"]))
    #expect(c.items.last?.kind == .notice && c.items.last?.text == "Missed: Check the deploy queue (2 runs)")
    // A chat of an older server has none, and reads the same.
    var old = Chat(id: "1-2", cwd: "/w")
    old.apply(record: records("bot", ["Pip", "3"]))
    #expect(old.schedules.isEmpty)
}

@Test func aCronIsSaidInWordsWherePlain() {
    for (when, words) in [("* * * * *", "Every minute"), ("*/15 * * * *", "Every 15 minutes"), ("30 * * * *", "Hourly at :30"), ("0 9 * * *", "Daily at 09:00"), ("5 18 * * 1-5", "Weekdays at 18:05"), ("0 9 * * 1", "Mondays at 09:00"), ("0 9 * * 7", "Sundays at 09:00"), ("0 0 1 * *", "Monthly on day 1 at 00:00")] {
        #expect(cronWords(when) == words)
    }
    for when in ["0 9 * 1 *", "0,30 9 * * *", "0 9-17 * * *", "0 9 1 * 1", "*/0x * * * *", "every day"] { #expect(cronWords(when) == when) }
}

@Test func aBotsFoldersReadAsTheServerWritesThem() {
    var c = Chat(id: "1-1", cwd: "/w")
    c.apply(record: records("bot", ["Ledger", "7"]))
    #expect(c.places == ["/w"])
    // As the server writes them: the folders past the first, its place.
    c.apply(record: "folders\t\"/api\"\t\"/web\"")
    #expect(c.places == ["/w", "/api", "/web"])
    c.apply(record: records("place", ["/api"]))
    c.apply(record: "folders\t\"/w\"\t\"/web\"")
    #expect(c.cwd == "/api" && c.places == ["/api", "/w", "/web"])
    // Down to one, the record is empty; a chat of an older server has its one.
    c.apply(record: "folders\t")
    #expect(c.places == ["/api"])
    var old = Chat(id: "1-2", cwd: "/w")
    old.apply(record: records("bot", ["Pip", "3"]))
    #expect(old.folders.isEmpty && old.places == ["/w"])
    // What it keeps in its own folder, as its server counts it.
    c.apply(record: "kept\t\"3\"\t\"4300\"")
    #expect(c.keptFiles == 3 && c.keptBytes == 4300 && old.keptFiles == 0)
}

@Test func aCarriedFileReadsAsItsName() {
    #expect(asRead("read this\n\n~/.final/images/1798-2-spec.pdf") == "read this\n\nspec.pdf")
    #expect(asRead("~/.final/images/9-1-a-b.txt and ~/.final/images/odd") == "a-b.txt and ~/.final/images/odd")
    var c = Chat(id: "1-1", cwd: "/w")
    c.apply(record: records("user", ["~/.final/images/1798-2-spec.pdf"]))
    #expect(c.title == "spec.pdf")
}

/// The queue's records, as server/chats/chat_tests.blood and server/server_tests.blood have them.
@Test func theQueueIsWhatTheServerSaysOfIt() {
    var c = Chat(id: "1", cwd: "/w")
    for r in [record("user", "go"), "took\t1"] + ["one", "two", "three"].map({ record("queued", $0) }) { c.apply(record: r) }
    #expect((0..<3).map(c.standsAs) == ["Next", "Then", "Then"])
    // Asked for now, it goes first; a second one is behind it.
    c.apply(record: records("now", ["2", "three"]))
    c.apply(record: "stop\t")
    c.apply(record: records("now", ["2", "two"]))
    #expect(c.queue.map(\.text) == ["three", "two", "one"])
    c.apply(record: claude(#"{"type":"result","is_error":true,"result":"interrupted"}"#))
    #expect(c.busy && c.items.last?.text.hasPrefix("Stopped") == true)
    c.apply(record: "gave\t1")
    #expect(c.standsAs(0) == "Going in" && c.standsAs(1) == "Next")
    c.apply(record: "took\t1")
    #expect(c.items.last?.text == "three" && c.queue.map(\.text) == ["two", "one"] && c.queue.allSatisfy { !$0.now })
    // Given together; the CLI gives one back.
    c.apply(record: "gave\t2")
    c.apply(record: "back\t0")
    #expect(c.queue.map(\.lot) == [.given, .waits] && c.queue[1].text == "one")
    // It went before it said it read the other: only the person knows whether that goes again.
    c.apply(record: records("fail", ["Codex stopped.", ""]))
    #expect(!c.busy && c.standsAs(0) == "Maybe not read" && c.standsAs(1) == "Not sent")
}

@Test func aTurnThatFailsLeavesTheQueueAndOneThatEndsGoesOn() {
    for failed in [false, true] {
        var c = Chat(id: "1", cwd: "/w")
        for r in [record("user", "go"), "took\t1", record("queued", "one")] { c.apply(record: r) }
        c.apply(record: claude(#"{"type":"result","is_error":\#(failed),"result":"boom"}"#))
        #expect(c.busy == !failed && c.queue.count == 1)
    }
}

@Test func aMessagesPlaceIsItsOwnWhateverBecameOfTheQueue() {
    var c = Chat(id: "1", cwd: "/w")
    for r in [record("user", "go")] + ["one", "two", "two"].map({ record("queued", $0) }) { c.apply(record: r) }
    c.begins(at: 7)
    for r in [records("now", ["2", "two"]), records("unqueued", ["1", "one"]), "gave\t1", "took\t1"] { c.apply(record: r) }
    #expect(c.spots.map(\.text) == ["go", "one", "two", "two"] && c.spots.map(\.spot) == [Spot(turn: 8), Spot(turn: 8, n: 1), Spot(turn: 8, n: 2), Spot(turn: 8, n: 3)])
}

@Test func aTurnThatFailsBeforeItBeganLeavesItsMessageToSend() {
    var c = Chat(id: "1", cwd: "/w")
    let failed = claude(#"{"type":"result","is_error":true,"result":"no such session"}"#)
    for r in [record("user", "go"), "took\t1", record("queued", "one"), failed, "gave\t1", failed] { c.apply(record: r) }
    #expect(!c.busy && c.standsAs(0) == "Not sent")
}

@Test func aTurnThePersonStoppedCanGoOn() {
    let end = "claude\t{\"type\":\"result\",\"duration_ms\":134000}"
    func stopped(_ stop: String, then: [String] = []) -> Chat {
        var c = Chat(id: "1", cwd: "/w")
        for r in [records("user", ["build it"]), "took\t1", stop, end] + then { c.apply(record: r) }
        return c
    }
    let c = stopped("stop\t1700000000000000000")
    #expect(c.paused == 1700000000000000000 && c.pausedAt == c.items.count - 1 && c.items.last?.text == "Stopped after 2m 14s")
    // Not one its agent stopped, nor once something began or was said to be over.
    #expect(stopped("stop\t").paused == 0)
    #expect(stopped("stop\t17", then: [records("user", ["never mind"])]).paused == 0)
    #expect(stopped("stop\t17", then: [records("user", ["never mind"]), end]).paused == 0)
    #expect(stopped("stop\t17", then: [records("wake", ["Continued", "continued"])]).paused == 0)
    #expect(stopped("stop\t17", then: [records("archive", ["yes"])]).paused == 0)
    #expect(stopped("stop\t17", then: [records("origin", ["2", "Its title"])]).paused == 0)
    // What it did to others after is no turn.
    #expect(stopped("stop\t17", then: [records("noted", ["stop", "3", "Stop sent: One"])]).paused == 17)
    // A row says it, past what an older server's says.
    var row = Chat(id: "1", cwd: "/w")
    let parts = ["/w", "", "", "", "", "0", "", "", "0", "0", "", "", "yes", "2", "stopped", "Stopped", "1", "0", "0", "0", "0", "0", "0", "0", "0", ""]
    row.apply(record: records("list", parts + ["", "", "", "", "17"]))
    #expect(row.paused == 17)
    row.apply(record: records("list", parts))
    #expect(row.paused == 0)
}
