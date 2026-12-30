import Foundation
import Testing
@testable import FinalKit

// machines/machine_list_tests.blood's signed_out cases, and the titles the Mac's failure_title gives.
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
// models/models_tests.blood's "a new chat starts on what its machine can run" cases.
@Test func aNewChatStartsOnWhatItsMachineCanRun() {
    let codex = [Model(series: "codex:gpt-6", name: "GPT-6")]
    // Facts not in yet: the one picked last.
    #expect(defaultPick(chats: [], last: "opus", models: startingModels, states: []) == "opus")
    // That machine said Claude Code is not there and Codex listed its models.
    let said = ["missing", "listed", "missing", "missing"]
    #expect(cannotRun(.claude, chats: [], states: said) && !cannotRun(.codex, chats: [], states: said))
    #expect(defaultPick(chats: [], last: "opus", models: codex, states: said) == "codex:gpt-6")
    // Claude Code lists its models signed out: its last chat there failing on its sign-in says it.
    var f = Chat(id: "f1", cwd: "/p1")
    f.items = [Item(kind: .user, text: "build it"), Item(kind: .error, text: "Failed", detail: "Failed to authenticate. API Error: 401")]
    f.active = Date(timeIntervalSince1970: 5)
    let listed = ["listed", "listed", "missing", "missing"]
    #expect(cannotRun(.claude, chats: [f], states: listed))
    #expect(defaultPick(chats: [f], last: "opus", models: startingModels + codex, states: listed) == "codex:gpt-6")
    // The model the chat last active there ran on comes before the one picked last.
    var g = Chat(id: "g1", cwd: "/p1")
    g.pick = "codex:gpt-6"
    g.items = [Item(kind: .user, text: "hi")]
    g.active = Date(timeIntervalSince1970: 9)
    #expect(defaultPick(chats: [f, g], last: "opus", models: startingModels + codex, states: ["listed", "listed"]) == "codex:gpt-6")
}

// models/models_tests.blood's "going on with another agent after a message failed on its agent carries that message".
@Test func goingOnElsewhereCarriesAFailedMessage() {
    var c = Chat(id: "c", cwd: "/p1")
    c.items = [Item(kind: .user, text: "Build a todo app", images: ["/i/a.png"]), Item(kind: .error, text: "Failed", detail: "Failed to authenticate")]
    #expect(c.carried(Kept.Draft()) == Kept.Draft(text: "Build a todo app"))
    // What the person wrote since stays theirs.
    #expect(c.carried(Kept.Draft(text: "something else")).text == "something else")
    c.items.append(Item(kind: .assistant, text: "Done."))
    #expect(c.carried(Kept.Draft()).isEmpty)
}

// server/agents/api_keys.blood's key_trouble cases and server/agents/api_keys.blood's keys record.
@Test func whatAFailedTurnOnAnAPIKeySays() {
    let bad = Item(kind: .error, text: "Claude Code failed", detail: "Invalid API key · Fix external API key")
    #expect(failureTitle(bad, agent: .claude, machine: "mini", last4: "a1b2") == "Anthropic refused the API key ending a1b2. Replace it in Settings.")
    #expect(failureTitle(bad, agent: .claude, machine: "mini") == "Claude Code failed")
    #expect(keyTrouble(.codex, last4: "9f3c", text: "usageLimitExceeded") == "The API key's account is out of credit. Add funds at OpenAI, or remove the key to use your sign-in.")
    #expect(keyTrouble(.claude, last4: "a1b2", text: "Request rejected (429)") == "The API key is rate limited. Try again in a moment.")
    #expect(keyTrouble(.claude, last4: "a1b2", text: "This organization has been disabled.") == "The API key's organization is disabled.")
    #expect(keyTrouble(.claude, last4: "a1b2", text: "API Error: 529 overloaded").isEmpty)
    #expect(parseKeys("\"claude\"\t\"set\"\t\"a1b2\"\t\"codex\"\t\"locked\"\t\"\"") == ["claude": "a1b2"])
}
