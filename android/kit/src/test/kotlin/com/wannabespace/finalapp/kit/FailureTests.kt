package com.wannabespace.finalapp.kit

import kotlin.test.Test

class FailureTests {
    // app_tests.blood's signed_out cases, and the titles the Mac's failure_title gives.
    @Test fun whatAFailedTurnSays() {
        expect(signedOut("Failed to authenticate: OAuth session expired") && signedOut("unexpected status 401 Unauthorized: Missing bearer or basic authentication in header") && !signedOut("API Error: 529 overloaded"))
        val it = Item(Kind.Error, "Claude Code failed", detail = "Failed to authenticate. API Error: 401")
        expect(failureTitle(it, agent = Agent.Claude, machine = "mini") == "Claude Code is signed out on mini.")
        val gone = Item(Kind.Error, "Codex is not installed on this machine.")
        expect(agentMissing(gone.text) && failureTitle(gone, agent = Agent.Codex, machine = "mini") == "Codex is not installed on mini.")
        expect(failureTitle(Item(Kind.Error, "Something broke"), agent = Agent.Claude, machine = "mini") == "Something broke")
        expect(Agent.Codex.install == "npm install -g @openai/codex" && Agent.Grok.install.isEmpty())
    }
}
