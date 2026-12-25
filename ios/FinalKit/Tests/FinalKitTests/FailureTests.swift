import Testing
@testable import FinalKit

// app_tests.blood's signed_out cases, and the titles the Mac's failure_title gives.
@Test func whatAFailedTurnSays() {
    #expect(signedOut("Failed to authenticate: OAuth session expired") && signedOut("unexpected status 401 Unauthorized: Missing bearer or basic authentication in header") && !signedOut("API Error: 529 overloaded"))
    var it = Item(kind: .error, text: "Claude Code failed")
    it.detail = "Failed to authenticate. API Error: 401"
    #expect(failureTitle(it, agent: .claude, machine: "mini") == "Claude Code is signed out on mini.")
    let gone = Item(kind: .error, text: "Codex is not installed on this machine.")
    #expect(agentMissing(gone.text) && failureTitle(gone, agent: .codex, machine: "mini") == "Codex is not installed on mini.")
    #expect(failureTitle(Item(kind: .error, text: "Something broke"), agent: .claude, machine: "mini") == "Something broke")
    #expect(Agent.codex.install == "npm install -g @openai/codex" && Agent.grok.install.isEmpty)
}
