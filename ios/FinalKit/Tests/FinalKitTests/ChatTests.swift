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

@Test func aFreshStartEmptiesTheSessionAndTheContext() {
    var c = Chat(id: "b", cwd: "/w")
    c.apply(record: record("user", "go"))
    c.session = "s-1"
    c.meter.context = 4000
    c.meter.tokens = 900
    c.apply(record: record("fresh", ""))
    #expect(c.session == "" && c.meter.context == 0 && c.meter.tokens == 900)
    #expect(c.items.last?.text == "Fresh start")
    #expect(c.freshHandoff(pathThere: "/w") == "Go on from before this fresh start. Your earlier turns are saved at ~/.final/chats/-w/b.md, and your folder, with your notes and what else you kept, is ~/.final/bots/b: read what you need from them.")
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
    #expect(parts.first?.label == "System prompt")
}

@Test func foldedShares() {
    let parts = [Share(label: "System prompt", tokens: 940), Share(label: "Your messages", tokens: 10), Share(label: "Replies", tokens: 40), Share(label: "Reasoning", tokens: 10)]
    #expect(folded(parts, 1000) == [Share(label: "System prompt", tokens: 940), Share(label: "Other", tokens: 60)])
    let two = [Share(label: "System prompt", tokens: 960), Share(label: "Replies", tokens: 40)]
    #expect(folded(two, 1000) == two && folded([], 0).isEmpty)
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
    #expect(botWords(.waiting, 2) == "Waiting on 2 agents" && botWords(.working, 1) == "Working · 1 agent")
}

/// A new bot is made with its first message, as the Mac's window makes it: the bot line with its
/// name, seed and notes, then its model, then the message.
@MainActor @Test func newBotLines() {
    let p = Project(machine: Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), path: "/w")
    let id = p.newBot(42)
    #expect(p.chat(id)?.bot == "Miso" && p.plain(p.chat(id)!) == false)
    p.shuffle(id, 0)
    #expect(p.chat(id)?.bot == "Rumi" && p.chat(id)?.seed == 0)
    p.botNotes[id] = "Keep it short"
    p.send(id, text: "make two files", pick: "claude-opus-4-5")
    #expect(p.outbox == [
        records("bot\t\(id)\t/w", ["Rumi", "0", "Keep it short"]) + "\n",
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
    // Said on the phone's clock (view/view_tests.blood's cases): the machine keeps UTC+2; 09:00 UTC.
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
