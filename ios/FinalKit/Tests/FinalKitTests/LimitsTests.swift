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
        (.claude, "You've hit your Fable limit · resets Dec 30 at 3pm", 429, "rate_limit", .limit),
        (.claude, "Your group's usage limit is set to $0", 429, "", .spend),
        (.codex, "You've hit your usage limit. Upgrade to Pro (https://chatgpt.com/explore/pro), visit https://chatgpt.com/codex/settings/usage to purchase more credits or try again at 3:45 PM.", 0, "usageLimitExceeded", .limit),
        (.codex, "Your workspace is out of credits. Add credits to continue.", 0, "usageLimitExceeded", .credit),
        (.codex, "Selected model is at capacity. Please try a different model.", 0, "", .overload),
        (.antigravity, "MODEL_CAPACITY_EXHAUSTED: no capacity available", 503, "", .overload),
        (.grok, "You hit your weekly limit.", 0, "", .limit),
        (.grok, "You've hit the credit limit for your plan.", 0, "-32003", .spend),
        (.grok, "The moon is full", 0, "", .other),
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

@Test func aRowCarriesItsHold() {
    var p = Array(repeating: "", count: listFields)
    p[0] = "/w"
    p[27] = "1800000060000000000 session yes"
    var c = Chat(id: "c", cwd: "")
    c.takeList(p)
    #expect(c.hold == Hold(until: 1_800_000_060_000_000_000, kind: "session", known: true))
    p[27] = ""
    c.takeList(p)
    #expect(c.hold == nil)
}

@Test func aBotsPickOfAnotherAgentIsShownUntilItsNextTurnMovesIt() {
    var p = Array(repeating: "", count: listFields)
    p[2] = "opus"
    p[29] = "codex:gpt-6"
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
    #expect(headLeft(l, now: 200) == "9% left · in 1 min")
    #expect(limitLines(.codex, l, now: 200).map(\.name) == ["Session", "Week"] && limitLines(.codex, l, now: 200).first?.words == "9% left · resets in 1 min")
    #expect(limitLines(.claude, nil, now: 200).map(\.words) == ["Left: not read yet."])
    #expect(headLeft(nil, now: 200) == "")
    #expect(unknownLeft(.claude, "") == "Left: not read yet.")
    #expect(unknownLeft(.grok, "plan") == "Left: unknown. Grok tells it only for a subscription's sign-in.")
    #expect(windowName("seven_day_fable") == "Fable week")
}

@MainActor private func stopped(_ picks: [String] = ["opus"], parent: String = "") -> Project {
    let p = Project(machine: Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), path: "/w")
    p.models = [Model(series: "opus", name: "Opus"), Model(series: "sonnet", name: "Sonnet"), Model(series: "codex:gpt-5.5", name: "GPT-5.5"), Model(series: "grok:grok-4.7", name: "Grok 4.7")]
    p.agentStates = Array(repeating: "listed", count: 4)
    for (i, pick) in picks.enumerated() {
        var c = Chat(id: "k\(i)", cwd: "/w")
        c.pick = pick
        c.parent = parent
        c.hold = Hold(until: 1_800_003_600_000_000_000, kind: "session", known: true)
        p.chats.append(c)
    }
    p.state = .joined
    return p
}

private let noon = Date(timeIntervalSince1970: 1_800_000_000)

@MainActor @Test func aChatAtItsLimitHasTheMacsWays() {
    let p = stopped()
    #expect(p.waysOn(p.chats[0], now: noon).map(\.label) == ["Continue on Codex", "Continue on Grok"])
    p.receive(records("accounts", ["claude", "", "me", "claude", "2", "work", "codex", "", "me", "codex", "2", "work"]))
    p.receive(records("limits", ["codex", "", "out", "1", "", "", "five_hour", "100", "1800007200000000000", "out"]))
    // Codex's other sign-in has room: its next chat takes that one.
    #expect(p.waysOn(p.chats[0], now: noon).map(\.label) == ["Continue as work", "Continue on Codex", "Continue on Grok"])
    p.receive(records("limits", ["codex", "2", "out", "1", "", "", "five_hour", "100", "1800009000000000000", "out"]))
    let ways = p.waysOn(p.chats[0], now: noon)
    #expect(ways.map(\.label) == ["Continue as work", "Continue on Grok"] && ways[0].how == .account && ways[0].what == "2")
    #expect(p.opensNew(p.chats[0], ways[1]) && !p.opensNew(p.chats[0], ways[0]))
    p.go([p.chats[0]], ways[0].how, ways[0].what)
    #expect(p.outbox.last == "ways\tk0\tas\tk0\t2\n")
    // One family's limit: another family first.
    p.chats[0].hold?.kind = "Opus"
    #expect(p.waysOn(p.chats[0], now: noon).map(\.label).contains("Continue on Sonnet"))
    // None: why.
    p.accounts = []
    p.chats[0].hold?.kind = "session"
    p.agentStates = ["listed", "listed", "missing", "signedout"]
    #expect(p.waysOn(p.chats[0], now: noon).isEmpty)
    let why = p.noWays(p.chats[0], now: noon)
    #expect(why.hasPrefix("Codex is at its limit until ") && why.hasSuffix("Antigravity is not installed, Grok is signed out."))
    p.models = []
    p.agentStates = ["listed", "listed", "missing", "listed"]
    #expect(p.noWays(p.chats[0], now: noon).hasSuffix("Antigravity is not installed, Grok has not told its models."))
}

@MainActor @Test func subagentsAtOneLimitAreOneLineAndOneSetOfWays() {
    let p = stopped(["codex:gpt-5.5", "codex:gpt-5.5", "opus"], parent: "b")
    var b = Chat(id: "b", cwd: "/w")
    b.bot = "Ada"
    p.chats.append(b)
    let g = p.kidsWaiting("b", now: noon)
    #expect(g.count == 2 && g[0].kids.map(\.id) == ["k0", "k1"] && g[0].words.hasPrefix("2 wait for Codex's limit · back at "))
    p.go(g[0].kids, .on, "grok:grok-4.7")
    p.go(g[0].kids, .stop)
    #expect(p.outbox.suffix(2) == ["ways\tk0\ton\tk0 k1\tgrok:grok-4.7\n", "ways\tk0\tstop\tk0 k1\t\n"])
    #expect(!p.opensNew(p.chats[0], GoOn(how: .on, what: "opus", label: "", agent: .claude)))
    // One on another machine waits for that one's limit, and is offered no sign-in of this one's and no other CLI.
    p.chats[1].cwd = "ssh://studio/w"
    #expect(p.kidsWaiting("b", now: noon).map { $0.kids.map(\.id) } == [["k0"], ["k1"], ["k2"]])
    #expect(!p.waysOn(p.chats[1], now: noon).contains { $0.how == .account || $0.agent != .codex } && p.noWays(p.chats[1], now: noon).isEmpty)
}

@Test func givenUpItKeepsItsWays() {
    var c = Chat(id: "c", cwd: "/w")
    c.apply(record: records("user", ["hi"]))
    c.apply(record: records("fail", ["Still limited after 6 hours. Retry, or continue on another model.", "x", "limit", "1", "0"]))
    #expect(c.limitItem == c.items.count - 1 && c.stuck != nil)
    c.apply(record: records("user", ["again"]))
    c.apply(record: claude(#"{"type":"result","is_error":true,"result":"The moon is full"}"#))
    #expect(c.limitItem == nil && c.stuck != nil && c.movedOn(Kept.Draft()).text == "again")
    // What was done goes along by its place.
    c.apply(record: records("user", ["more"]))
    c.apply(record: claude(#"{"type":"assistant","message":{"content":[{"type":"text","text":"half"}]}}"#))
    c.apply(record: claude(#"{"type":"result","is_error":true,"result":"The moon is full"}"#))
    #expect(c.movedOn(Kept.Draft()).text.hasPrefix("more\n\nThe work so far is in ~/.final/chats/"))
}

@MainActor @Test func aWayOnIsNoKeyNorASpentSignIn() {
    let p = stopped()
    p.chats[0].account = "2"
    p.receive(records("accounts", ["claude", "", "a@x.com", "claude", "2", "b@x.com", "claude", "3", "c@x.com", "claude", "4", "B@x.com"]))
    p.receive(records("limits", ["claude", "", "near", "1", "", "", "five_hour", "90", "1800007200000000000", ""]))
    p.receive(records("limits", ["claude", "3", "ok", "1", "", "", "five_hour", "20", "1800007200000000000", "", "seven_day_sonnet", "100", "1800007200000000000", "out"]))
    #expect(p.waysOn(p.chats[0], now: noon).first?.what == "3")
    p.receive(records("limits", ["claude", "3", "out", "1", "", "", "five_hour", "100", "1800007200000000000", "out"]))
    #expect(p.waysOn(p.chats[0], now: noon).first?.what == "")
    p.keys = ["claude": "abcd", "codex": "abcd"]
    #expect(p.waysOn(p.chats[0], now: noon).map(\.label) == ["Continue on Codex with its API key", "Continue on Grok"])
}

@Test func aLimitsFewWordsNameOneFamilysAndAnOldReading() {
    let hour: Int64 = 3_600_000_000_000, now: Int64 = 1_800_000_000_000_000_000
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    var l = Limits(agent: .claude)
    l.asOf = now
    l.windows = [LimitWindow(name: "five_hour", used: 62, resets: now + 24 * hour), LimitWindow(name: "seven_day_opus", used: 100, resets: now + 24 * hour, out: true)]
    #expect(headLeft(l, now: now, calendar: utc) == "Opus limit reached · Jan 16 at 08:00")
    l.windows.removeLast()
    l.asOf = now - 2 * hour
    #expect(headLeft(l, now: now, calendar: utc) == "38% left as of 06:00")
    #expect(["43200m", "1440m", "120m", "45m"].map(windowName) == ["30 days", "Day", "2 hours", "45 minutes"])
}
