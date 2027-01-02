package com.wannabespace.finalapp.kit

import java.time.Instant
import kotlin.test.Test

// The twins of FinalKit's LimitsTests.swift (and server/agents/limits_tests.blood), on the same lines.
class LimitsTests {
    private fun claude(json: String): String = "claude\t" + json

    @Test fun limitsAreToldApart() {
        val cases = listOf(
            listOf(Agent.Claude, "You've hit your session limit · resets 3:45pm", 429, "rate_limit", Stop.Limit),
            listOf(Agent.Claude, "anything", 0, "rejected", Stop.Limit),
            listOf(Agent.Claude, "API Error: Server is temporarily limiting requests (not your usage limit)", 429, "rate_limit", Stop.Throttle),
            listOf(Agent.Claude, "Request rejected (429)", 429, "", Stop.Throttle),
            listOf(Agent.Claude, "Credit balance is too low", 400, "billing_error", Stop.Credit),
            listOf(Agent.Claude, "You've hit your monthly spend limit", 0, "", Stop.Spend),
            listOf(Agent.Claude, "Repeated 529 Overloaded errors", 529, "overloaded", Stop.Overload),
            listOf(Agent.Claude, "Failed to authenticate. API Error: 401", 401, "authentication_failed", Stop.Auth),
            listOf(Agent.Claude, "Something else broke", 500, "", Stop.Other),
            listOf(Agent.Codex, "You've hit your usage limit. Try again at 3:45 PM.", 0, "usageLimitExceeded", Stop.Limit),
            listOf(Agent.Codex, "Quota exceeded. Check your plan and billing details.", 0, "usageLimitExceeded", Stop.Credit),
            listOf(Agent.Codex, "exceeded retry limit, last status: 429", 429, "responseTooManyFailedAttempts", Stop.Throttle),
            listOf(Agent.Codex, "spend", 0, "apiKeySpendLimitExceeded", Stop.Spend),
            listOf(Agent.Antigravity, "RESOURCE_EXHAUSTED: Individual quota reached. Resets in 143h57m55s", 0, "", Stop.Limit),
            listOf(Agent.Grok, "Quota exceeded", 0, "-32003", Stop.Limit),
            listOf(Agent.Claude, "You've hit your Fable limit · resets Dec 30 at 3pm", 429, "rate_limit", Stop.Limit),
            listOf(Agent.Claude, "Your group's usage limit is set to \$0", 429, "", Stop.Spend),
            listOf(Agent.Codex, "You've hit your usage limit. Upgrade to Pro (https://chatgpt.com/explore/pro), visit https://chatgpt.com/codex/settings/usage to purchase more credits or try again at 3:45 PM.", 0, "usageLimitExceeded", Stop.Limit),
            listOf(Agent.Codex, "Your workspace is out of credits. Add credits to continue.", 0, "usageLimitExceeded", Stop.Credit),
            listOf(Agent.Codex, "Selected model is at capacity. Please try a different model.", 0, "", Stop.Overload),
            listOf(Agent.Antigravity, "MODEL_CAPACITY_EXHAUSTED: no capacity available", 503, "", Stop.Overload),
            listOf(Agent.Grok, "You hit your weekly limit.", 0, "", Stop.Limit),
            listOf(Agent.Grok, "You've hit the credit limit for your plan.", 0, "-32003", Stop.Spend),
            listOf(Agent.Grok, "The moon is full", 0, "", Stop.Other),
            listOf(Agent.Claude, "Prompt is too long", 400, "", Stop.Full),
            listOf(Agent.Codex, "Codex ran out of room in the model's context window.", 0, "contextWindowExceeded", Stop.Full),
        )
        for (c in cases) expect(stopOf(c[0] as Agent, c[1] as String, c[2] as Int, c[3] as String) == c[4], c.toString())
        expect(stopHead(Agent.Claude, Stop.Limit, limitKind("five_hour", "")) == "Claude Code's session limit is reached.")
        expect(stopHead(Agent.Codex, Stop.Throttle, "") == "OpenAI is limiting requests for now.")
    }

    @Test fun aTurnTheServersEndCutGoesOnOrSaysWhyNot() {
        val c = Chat("c", "/w")
        for (r in listOf(records("user", listOf("hi")), records("queued", listOf("and the docs")), "gave\t1")) c.applyRecord(r)
        // It goes on: the turn it was is over, what was handed over is in doubt, and a turn runs.
        c.applyRecord(records("wake", listOf("Went on after a restart", "restart", "", "")))
        expect(c.busy && c.items.last().kind == Kind.Wake && c.items.last().text == "Went on after a restart" && c.queue.first().lot == Lot.Doubt)
        // It does not: why, and Continue.
        c.applyRecord(records("fail", listOf("This turn was cut off 3 times.", "", "cut", "5", "0")))
        expect(!c.busy && c.items.last().stop == Stop.Cut.word && c.items.last().text == "This turn was cut off 3 times.")
    }

    @Test fun aTurnAtItsLimitSaysSoAndIsHeld() {
        val c = Chat("c", "/w")
        c.applyRecord(records("user", listOf("hi")))
        c.applyRecord(claude($$"""{"type":"rate_limit_event","rate_limit_info":{"status":"rejected","resets_at":1800000000,"rate_limit_type":"five_hour"}}"""))
        c.applyRecord(claude($$"""{"type":"result","is_error":true,"api_error_status":429,"result":"You've hit your session limit · resets 3:45pm"}"""))
        expect(c.items.last().text == "Claude Code's session limit is reached.")
        expect(c.items.last().stop == "limit" && c.items.last().until == 1_800_000_000_000_000_000)
        c.applyRecord(records("held", listOf("1800000060000000000", "session", "", "0", "0", "1799990000000000000", "yes")))
        expect(c.hold == Hold(1_800_000_060_000_000_000, "session", true, 1_799_990_000_000_000_000))
        expect(c.heldWords(Instant.ofEpochSecond(1_800_000_060 - 600)) == "Waiting for the limit · back in 10 min")
        c.applyRecord(records("held", listOf("0", "resumed", "1800000060000000000")))
        expect(c.hold == null && c.items[c.limitItem ?: 0].waited == "resumed")
        // Try Now ends it as tried, before the reset.
        c.applyRecord(records("held", listOf("1800000060000000000", "session", "", "0", "0", "1799990000000000000", "yes")))
        c.applyRecord(records("held", listOf("0", "tried", "1799995000000000000")))
        expect(c.hold == null && c.items[c.limitItem ?: 0].waited == "tried")
        // Out of credit keeps no wait, in plain words.
        c.applyRecord(records("user", listOf("again")))
        c.applyRecord(claude($$"""{"type":"result","is_error":true,"result":"Credit balance is too low"}"""))
        expect(c.items.last().text == "The API key's account is out of credit." && c.limitItem == null)
    }

    @Test fun aRowCarriesItsHold() {
        val p = MutableList(LIST_FIELDS) { "" }
        p[0] = "/w"
        p[27] = "1800000060000000000 session yes"
        val c = Chat("c", "")
        c.applyRecord(records("list", p))
        expect(c.hold == Hold(1_800_000_060_000_000_000, "session", true))
        p[27] = ""
        c.applyRecord(records("list", p))
        expect(c.hold == null)
    }

    @Test fun aBotsPickOfAnotherAgentIsShownUntilItsNextTurnMovesIt() {
        val p = MutableList(LIST_FIELDS) { "" }
        p[2] = "opus"
        p[29] = "codex:gpt-6"
        val c = Chat("c", "")
        c.applyRecord(records("list", p))
        expect(c.chosen == "codex:gpt-6" && c.agent == Agent.Claude)
        // The pick there is the move itself; one of its own agent again takes it back.
        c.applyRecord(record("pick", "codex:gpt-6"))
        expect(c.next == "" && c.agent == Agent.Codex)
        c.applyRecord(record("next", "opus"))
        c.applyRecord(record("next", ""))
        expect(c.chosen == "codex:gpt-6")
    }

    @Test fun whatIsLeftReadsAsTheMacSaysIt() {
        val l = Limits.of(listOf("codex", "", "near", "100", "", "", "five_hour", "91", "9000", "", "seven_day", "40", "99000", ""))
        expect(l?.agent == Agent.Codex && l.windows.size == 2)
        expect(headLeft(l, 200) == "9% left · in 1 min")
        expect(limitLines(Agent.Codex, l, 200) == listOf("Session" to "9% left · resets in 1 min", "Week" to "60% left · resets in 1 min"))
        expect(limitLines(Agent.Claude, null, 200) == listOf("" to "Left: not read yet."))
        expect(headLeft(null, 200) == "")
        expect(windowName("seven_day_fable") == "Fable week")
        expect(unknownLeft(Agent.Grok, "plan") == "Left: unknown. Grok tells it only for a subscription's sign-in.")
    }

    private val noon: Instant = Instant.ofEpochSecond(1_800_000_000)

    private fun stopped(picks: List<String>, parent: String = ""): Project {
        val p = Project(Machine(Remote.of("ssh://u@h")!!, Provider.Ssh), "/w")
        p.models = listOf(Model("opus", "Opus"), Model("sonnet", "Sonnet"), Model("codex:gpt-5.5", "GPT-5.5"), Model("grok:grok-4.7", "Grok 4.7"))
        p.chats = picks.mapIndexed { i, pick -> Chat("k$i", "/w").also { it.pick = pick; it.parent = parent; it.hold = Hold(1_800_003_600_000_000_000, "session", true) } }
        p.state = LinkState.Joined
        return p
    }

    @Test fun aChatAtItsLimitHasTheMacsWays() {
        val p = stopped(listOf("opus"))
        val c = p.chats[0]
        expect(p.waysOn(c, noon).map { it.label } == listOf("Continue on Codex", "Continue on Grok"))
        p.receive(records("accounts", listOf("claude", "", "me", "claude", "2", "work", "codex", "", "me", "codex", "2", "work")))
        p.receive(records("limits", listOf("codex", "", "out", "1", "", "", "five_hour", "100", "1800007200000000000", "out")))
        // Codex's other sign-in has room: its next chat takes that one.
        expect(p.waysOn(c, noon).map { it.label } == listOf("Continue as work", "Continue on Codex", "Continue on Grok"))
        p.receive(records("limits", listOf("codex", "2", "out", "1", "", "", "five_hour", "100", "1800009000000000000", "out")))
        val ways = p.waysOn(c, noon)
        expect(ways.map { it.label } == listOf("Continue as work", "Continue on Grok"))
        expect(p.opensNew(c, ways[1]) && !p.opensNew(c, ways[0]))
        p.go(listOf(c), ways[0].how, ways[0].what)
        expect(p.outbox.last() == "ways\tk0\tas\tk0\t2\n")
        // One family's limit: another family first.
        c.hold = c.hold?.copy(kind = "Opus")
        expect("Continue on Sonnet" in p.waysOn(c, noon).map { it.label })
        // None: why.
        p.receive(records("accounts", listOf("claude", "", "me")))
        p.receive(records("models", listOf("opus", "Opus", "", "", "", "listed listed missing signedout")))
        c.hold = c.hold?.copy(kind = "session")
        expect(p.waysOn(c, noon).isEmpty())
        val why = p.noWays(c, noon)
        expect(why.startsWith("Codex is at its limit until ") && why.endsWith("Antigravity is not installed, Grok is signed out."))
        p.receive(records("models", listOf("opus", "Opus", "", "", "", "listed listed missing listed")))
        expect(p.noWays(c, noon).endsWith("Antigravity is not installed, Grok has not told its models."))
    }

    @Test fun subagentsAtOneLimitAreOneLineAndOneSetOfWays() {
        val p = stopped(listOf("codex:gpt-5.5", "codex:gpt-5.5", "opus"), "b")
        p.chats = p.chats + Chat("b", "/w", bot = "Ada")
        val g = p.kidsWaiting("b", noon)
        expect(g.size == 2 && g[0].kids.map { it.id } == listOf("k0", "k1") && g[0].words.startsWith("2 wait for Codex's limit · back at "))
        p.go(g[0].kids, How.On, "grok:grok-4.7")
        p.go(g[0].kids, How.Stop)
        expect(p.outbox.takeLast(2) == listOf("ways\tk0\ton\tk0 k1\tgrok:grok-4.7\n", "ways\tk0\tstop\tk0 k1\t\n"))
        expect(!p.opensNew(p.chats[0], GoOn(How.On, "opus", "", Agent.Claude)))
        // One on another machine waits for that one's limit, and is offered no sign-in of this one's and no other CLI.
        p.chats[1].cwd = "ssh://studio/w"
        expect(p.kidsWaiting("b", noon).map { k -> k.kids.map { it.id } } == listOf(listOf("k0"), listOf("k1"), listOf("k2")))
        expect(p.waysOn(p.chats[1], noon).none { it.how == How.As || it.agent != Agent.Codex } && p.noWays(p.chats[1], noon).isEmpty())
    }

    @Test fun givenUpItKeepsItsWaysAndWhatWasDoneGoesAlong() {
        val c = Chat("c", "/w")
        c.applyRecord(records("user", listOf("hi")))
        c.applyRecord(records("fail", listOf("Still limited after 6 hours. Retry, or continue on another model.", "x", "limit", "1", "0")))
        expect(c.limitItem == c.items.size - 1 && c.stuck != null && c.movedOn("") == "hi")
        c.applyRecord(records("user", listOf("again")))
        c.applyRecord(claude("""{"type":"assistant","message":{"content":[{"type":"text","text":"half"}]}}"""))
        c.applyRecord(claude("""{"type":"result","is_error":true,"result":"The moon is full"}"""))
        expect(c.limitItem == null && c.stuck != null)
        expect(c.movedOn("").startsWith("again\n\nThe work so far is in ~/.final/chats/") && c.movedOn("").endsWith("/c.md."))
    }

    @Test fun aWayOnIsNoKeyNorASpentSignIn() {
        val p = stopped(listOf("opus"))
        val c = p.chats[0]
        c.account = "2"
        p.receive(records("accounts", listOf("claude", "", "a@x.com", "claude", "2", "b@x.com", "claude", "3", "c@x.com", "claude", "4", "B@x.com")))
        p.receive(records("limits", listOf("claude", "", "near", "1", "", "", "five_hour", "90", "1800007200000000000", "")))
        p.receive(records("limits", listOf("claude", "3", "ok", "1", "", "", "five_hour", "20", "1800007200000000000", "", "seven_day_sonnet", "100", "1800007200000000000", "out")))
        expect(p.waysOn(c, noon).first().what == "3")
        p.receive(records("limits", listOf("claude", "3", "out", "1", "", "", "five_hour", "100", "1800007200000000000", "out")))
        expect(p.waysOn(c, noon).first().what == "")
        p.receive(records("keys", listOf("claude", "set", "abcd", "codex", "set", "abcd")))
        expect(p.waysOn(c, noon).map { it.label } == listOf("Continue on Codex with its API key", "Continue on Grok"))
    }

    @Test fun aLimitsFewWordsNameOneFamilysAndAnOldReading() {
        val hour = 3_600_000_000_000
        val now = 1_800_000_000_000_000_000
        val utc = java.time.ZoneId.of("UTC")
        val week = LimitWindow("five_hour", 62, now + 24 * hour)
        expect(headLeft(Limits(Agent.Claude, "", listOf(week, LimitWindow("seven_day_opus", 100, now + 24 * hour, true)), now), now, utc) == "Opus limit reached · Jan 16 at 08:00")
        expect(headLeft(Limits(Agent.Claude, "", listOf(week), now - 2 * hour), now, utc) == "38% left as of 06:00")
        expect(listOf("43200m", "1440m", "120m", "45m").map { windowName(it) } == listOf("30 days", "Day", "2 hours", "45 minutes"))
    }
}
