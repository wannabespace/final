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

    @Test fun aRowCarriesItsHoldAndAnOlderOneNone() {
        val p = MutableList(LIST_FIELDS + 2) { "" }
        p[0] = "/w"
        p[LIST_FIELDS + 1] = "1800000060000000000 session yes"
        val c = Chat("c", "")
        c.applyRecord(records("list", p))
        expect(c.hold == Hold(1_800_000_060_000_000_000, "session", true))
        c.applyRecord(records("list", p.take(LIST_FIELDS + 1)))
        expect(c.hold == null)
    }

    @Test fun aBotsPickOfAnotherAgentIsShownUntilItsNextTurnMovesIt() {
        val p = MutableList(LIST_FIELDS + 4) { "" }
        p[2] = "opus"
        p[LIST_FIELDS + 3] = "codex:gpt-6"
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
        expect(headLeft(l, 200) == "9% left")
        expect(headLeft(null, 200) == "")
        expect(windowName("seven_day_fable") == "Fable week")
        expect(unknownLeft(Agent.Grok, "plan") == "Left: unknown. Grok tells it only for a subscription's sign-in.")
    }
}
