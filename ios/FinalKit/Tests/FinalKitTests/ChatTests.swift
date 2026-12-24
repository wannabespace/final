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
    #expect(c.meter.line == "context 0 / 1.0K · 15 tokens (0% cached) · 3s" || c.meter.line == "15 tokens (0% cached) · 3s")
    #expect(c.items.map(\.id) == [0, 1, 2, 3, 4])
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
    #expect(parts.first?.label == "System prompt and tool")
    #expect(c.heaviest(5).first?.note == "Message")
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
