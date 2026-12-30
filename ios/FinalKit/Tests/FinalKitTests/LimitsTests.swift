import Testing
import Foundation
@testable import FinalKit

// The twins of server/agents/limits_tests.blood and models/limits_tests.blood, on the same lines.

private func claude(_ json: String) -> String { "claude\t" + json }

@Test func limitsAreToldApart() {
    let cases: [(Agent, String, Int, String, Stop)] = [
        (.claude, "You've hit your session limit · resets 3:45pm", 429, "rate_limit", .limit),
        (.claude, "anything", 0, "rejected", .limit),
        (.claude, "API Error: Server is temporarily limiting requests (not your usage limit)", 429, "rate_limit", .throttle),
        (.claude, "Request rejected (429)", 429, "", .throttle),
        (.claude, "Credit balance is too low", 400, "billing_error", .credit),
        (.claude, "You've hit your monthly spend limit", 0, "", .spend),
        (.claude, "Repeated 529 Overloaded errors", 529, "overloaded", .overload),
        (.claude, "Failed to authenticate. API Error: 401", 401, "authentication_failed", .auth),
        (.claude, "Something else broke", 500, "", .other),
        (.codex, "You've hit your usage limit. Try again at 3:45 PM.", 0, "usageLimitExceeded", .limit),
        (.codex, "Quota exceeded. Check your plan and billing details.", 0, "usageLimitExceeded", .credit),
        (.codex, "exceeded retry limit, last status: 429", 429, "responseTooManyFailedAttempts", .throttle),
        (.codex, "spend", 0, "apiKeySpendLimitExceeded", .spend),
        (.antigravity, "RESOURCE_EXHAUSTED: Individual quota reached. Resets in 143h57m55s", 0, "", .limit),
        (.grok, "Quota exceeded", 0, "-32003", .limit),
        (.claude, "Prompt is too long", 400, "", .full),
        (.codex, "Codex ran out of room in the model's context window.", 0, "contextWindowExceeded", .full),
    ]
    for (a, words, status, code, want) in cases { #expect(stopOf(a, words, status, code) == want) }
    #expect(stopHead(.claude, .limit, limitKind("five_hour", "")) == "Claude Code's session limit is reached.")
    #expect(stopHead(.codex, .throttle, "") == "OpenAI is limiting requests for now.")
}

@Test func aTurnTheServersEndCutGoesOnOrSaysWhyNot() {
    var c = Chat(id: "c", cwd: "/w")
    for r in [records("user", ["hi"]), records("queued", ["and the docs"]), "gave\t1"] { c.apply(record: r) }
    // It goes on: the turn it was is over, what was handed over is in doubt, and a turn runs.
    c.apply(record: records("wake", ["Went on after a restart", "restart", "", ""]))
    #expect(c.busy && c.items.last?.kind == .wake && c.items.last?.text == "Went on after a restart" && c.queue.first?.lot == .doubt)
    // It does not: why, and Continue.
    c.apply(record: records("fail", ["This turn was cut off 3 times.", "", "cut", "5", "0"]))
    #expect(!c.busy && c.items.last?.stop == Stop.cut.rawValue && c.items.last?.text == "This turn was cut off 3 times.")
}

@Test func aTurnAtItsLimitSaysSoAndIsHeld() {
    var c = Chat(id: "c", cwd: "/w")
    c.apply(record: records("user", ["hi"]))
    c.apply(record: claude(#"{"type":"rate_limit_event","rate_limit_info":{"status":"rejected","resets_at":1800000000,"rate_limit_type":"five_hour"}}"#))
    c.apply(record: claude(#"{"type":"result","is_error":true,"api_error_status":429,"result":"You've hit your session limit · resets 3:45pm"}"#))
    #expect(c.items.last?.text == "Claude Code's session limit is reached.")
    #expect(c.items.last?.stop == "limit" && c.items.last?.until == 1_800_000_000_000_000_000)
    c.apply(record: records("held", ["1800000060000000000", "session", "", "0", "0", "1799990000000000000", "yes"]))
    #expect(c.hold == Hold(until: 1_800_000_060_000_000_000, kind: "session", known: true, since: 1_799_990_000_000_000_000))
    let now = Date(timeIntervalSince1970: 1_800_000_060 - 600)
    #expect(c.heldWords(now: now) == "Waiting for the limit · back in 10 min")
    c.apply(record: records("held", ["0", "resumed", "1800000060000000000"]))
    #expect(c.hold == nil && c.items[c.limitItem ?? 0].waited == "resumed")
    // Try Now ends it as tried, before the reset.
    c.apply(record: records("held", ["1800000060000000000", "session", "", "0", "0", "1799990000000000000", "yes"]))
    c.apply(record: records("held", ["0", "tried", "1799995000000000000"]))
    #expect(c.hold == nil && c.items[c.limitItem ?? 0].waited == "tried")
    // Out of credit keeps no wait, in plain words.
    c.apply(record: records("user", ["again"]))
    c.apply(record: claude(#"{"type":"result","is_error":true,"result":"Credit balance is too low"}"#))
    #expect(c.items.last?.text == "The API key's account is out of credit." && c.limitItem == nil)
}

@Test func aRowCarriesItsHoldAndAnOlderOneNone() {
    var p = Array(repeating: "", count: listFields + 2)
    p[0] = "/w"
    p[listFields + 1] = "1800000060000000000 session yes"
    var c = Chat(id: "c", cwd: "")
    c.takeList(p)
    #expect(c.hold == Hold(until: 1_800_000_060_000_000_000, kind: "session", known: true))
    c.takeList(Array(p.prefix(listFields + 1)))
    #expect(c.hold == nil)
}

@Test func aBotsPickOfAnotherAgentIsShownUntilItsNextTurnMovesIt() {
    var p = Array(repeating: "", count: listFields + 4)
    p[2] = "opus"
    p[listFields + 3] = "codex:gpt-6"
    var c = Chat(id: "c", cwd: "")
    c.takeList(p)
    #expect(c.chosen == "codex:gpt-6" && c.agent == .claude)
    // The pick there is the move itself; one of its own agent again takes it back.
    c.apply(record: record("pick", "codex:gpt-6"))
    #expect(c.next == "" && c.agent == .codex)
    c.apply(record: record("next", "opus"))
    c.apply(record: record("next", ""))
    #expect(c.chosen == "codex:gpt-6")
}

@Test func whatIsLeftReadsAsTheMacSaysIt() {
    let parts = decodeAll(records("limits", ["codex", "", "near", "100", "", "", "five_hour", "91", "9000", "", "seven_day", "40", "99000", ""]).dropFirst(7))
    let l = Limits(parts: parts)
    #expect(l?.agent == .codex && l?.windows.count == 2)
    #expect(headLeft(l, now: 200) == "9% left")
    #expect(headLeft(nil, now: 200) == "")
    #expect(unknownLeft(.claude, "") == "Left: not read yet.")
    #expect(unknownLeft(.grok, "plan") == "Left: unknown. Grok tells it only for a subscription's sign-in.")
    #expect(windowName("seven_day_fable") == "Fable week")
}
