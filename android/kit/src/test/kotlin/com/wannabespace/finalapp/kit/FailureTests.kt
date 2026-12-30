package com.wannabespace.finalapp.kit

import kotlin.test.Test

class FailureTests {
    // machines/machine_list_tests.blood's signed_out cases, and the titles the Mac's failure_title gives.
    @Test fun whatAFailedTurnSays() {
        expect(signedOut("Failed to authenticate: OAuth session expired") && signedOut("unexpected status 401 Unauthorized: Missing bearer or basic authentication in header") && !signedOut("API Error: 529 overloaded"))
        val it = Item(Kind.Error, "Claude Code failed", detail = "Failed to authenticate. API Error: 401")
        expect(failureTitle(it, agent = Agent.Claude, machine = "mini") == "Claude Code is signed out on mini.")
        val gone = Item(Kind.Error, "Codex is not installed on this machine.")
        expect(agentMissing(gone.text) && failureTitle(gone, agent = Agent.Codex, machine = "mini") == "Codex is not installed on mini.")
        expect(failureTitle(Item(Kind.Error, "Something broke"), agent = Agent.Claude, machine = "mini") == "Something broke")
        expect(Agent.Codex.install == "npm install -g @openai/codex" && Agent.Grok.install.isEmpty())
    }

    // server/agents/api_keys.blood's key_trouble cases and server/agents/api_keys.blood's keys record.
    @Test fun whatAFailedTurnOnAnAPIKeySays() {
        val bad = Item(Kind.Error, "Claude Code failed", detail = "Invalid API key · Fix external API key")
        expect(failureTitle(bad, agent = Agent.Claude, machine = "mini", last4 = "a1b2") == "Anthropic refused the API key ending a1b2. Replace it in Settings.")
        expect(failureTitle(bad, agent = Agent.Claude, machine = "mini") == "Claude Code failed")
        expect(keyTrouble(Agent.Codex, "9f3c", "usageLimitExceeded") == "The API key's account is out of credit. Add funds at OpenAI, or remove the key to use your sign-in.")
        expect(keyTrouble(Agent.Claude, "a1b2", "Request rejected (429)") == "The API key is rate limited. Try again in a moment.")
        expect(keyTrouble(Agent.Claude, "a1b2", "This organization has been disabled.") == "The API key's organization is disabled.")
        expect(keyTrouble(Agent.Claude, "a1b2", "API Error: 529 overloaded").isEmpty())
        expect(parseKeys("\"claude\"\t\"set\"\t\"a1b2\"\t\"codex\"\t\"locked\"\t\"\"") == mapOf("claude" to "a1b2"))
    }
}
