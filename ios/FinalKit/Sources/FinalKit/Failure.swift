import Foundation

// What a failed turn or a missing folder says, as the Mac says it.

/// Whether what a turn failed with says the agent is not signed in (`signed_out` in chat/sending.blood).
public func signedOut(_ text: String) -> Bool {
    let l = text.lowercased()
    return ["failed to authenticate", "not logged in", "please run /login", "invalid authentication", "401 unauthorized"].contains { l.contains($0) }
}

/// Whether a failed turn says its agent's command is not on the machine (server/agents/agents.blood's
/// "<agent> is not installed on this machine." record).
public func agentMissing(_ text: String) -> Bool { text.hasSuffix(" is not installed on this machine.") }

/// An error item's title (`failure_title` in chat/sending.blood): what a sign-in that ran out says, a
/// missing agent by the machine's name, the item's own words else.
public func failureTitle(_ it: Item, agent: Agent, machine: String, last4: String = "") -> String {
    // Run on an API key whose maker refused it, the plain cause (`keyTrouble`).
    let keyed = it.kind == .error ? keyTrouble(agent, last4: last4, text: it.text + " " + it.detail) : ""
    if !keyed.isEmpty { return keyed }
    if it.kind == .error && signedOut(it.detail + " " + it.text) { return "\(agent.title) is signed out on \(machine)." }
    if agentMissing(it.text) { return "\(agent.title) is not installed on \(machine)." }
    return it.text
}

extension Agent {
    /// Its maker's page on installing it (`Agent.page` in machines/cli_versions.blood).
    public var page: URL {
        let at = switch self {
        case .claude: "https://code.claude.com/docs/en/setup"
        case .codex: "https://github.com/openai/codex"
        case .antigravity: "https://antigravity.google/docs/getting-started?tab=cli"
        case .grok: "https://docs.x.ai/build/overview"
        }
        return URL(string: at)!
    }
}

extension Script {
    /// Says `gone\t<folder>` for each of the folders given that is not there: the worktrees of
    /// the rows in view, all in one call, so a row says Removed with no check of its own.
    public static let goneAll = #"for d in "$@"; do [ -d "$d" ] || printf 'gone\t%s\n' "$d"; done; exit 0"#
}

/// The folders `Script.goneAll` said are gone, of those it was asked about.
public func goneOf(_ out: String, _ asked: [String]) -> Set<String> {
    Set(out.components(separatedBy: "\n").filter { $0.hasPrefix("gone\t") }.map { String($0.dropFirst(5)) }).intersection(asked)
}

extension Chat {
    /// The draft a new chat on another agent starts with (`App.continue_on`): `draft`, or when
    /// nothing is written and its last message failed on its agent, that message's words, as
    /// nothing was done with it (its pictures are the machine's files, not this phone's).
    public func carried(_ draft: Kept.Draft) -> Kept.Draft {
        guard draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, draft.images.isEmpty, draft.pastes.isEmpty, endMark == "error",
              let m = items.last(where: { $0.kind == .user }) else { return draft }
        return Kept.Draft(text: untagged(m.text, m.images.count))
    }

    /// Whether it works in a worktree Final made (`<repo>.worktrees/<name>`), which can be
    /// removed under it. One on another machine is not looked for here.
    public var inWorktree: Bool { !far && cwd.contains(worktrees) }
}

/// Why a turn run on an API key failed, from its words (`key_why` in server/agents/api_keys.blood).
public enum KeyWhy: Sendable { case invalid, credit, rate, disabled, other }

public func keyWhy(_ text: String) -> KeyWhy {
    let l = text.lowercased()
    if ["invalid api key", "invalid x-api-key", "incorrect api key", "fix external api key", "invalid_api_key"].contains(where: { l.contains($0) }) { return .invalid }
    if ["credit balance is too low", "insufficient_quota", "exceeded your current quota", "usagelimitexceeded"].contains(where: { l.contains($0) }) { return .credit }
    if ["organization has been disabled", "organization is disabled"].contains(where: { l.contains($0) }) { return .disabled }
    if ["rate limit", "rate_limit", "request rejected (429)", "too many requests"].contains(where: { l.contains($0) }) { return .rate }
    return .other
}

/// A failed turn's plain cause when its CLI ran on an API key ending `last4` ("" for none) and its
/// words say the key was the trouble; "" otherwise (`key_trouble` in server/agents/api_keys.blood).
public func keyTrouble(_ a: Agent, last4: String, text: String) -> String {
    if last4.isEmpty { return "" }
    switch keyWhy(text) {
    case .invalid: return "\(a.maker) refused the API key ending \(last4). Replace it in Settings."
    case .credit: return "The API key's account is out of credit. Add funds at \(a.maker), or remove the key to use your sign-in."
    case .rate: return "The API key is rate limited. Try again in a moment."
    case .disabled: return "The API key's organization is disabled."
    case .other: return ""
    }
}

/// The last four of each CLI's API key a `keys` record says is set (`read_keys` in
/// server/agents/api_keys.blood), by its command: never a key, only how it stands.
public func parseKeys(_ rest: String) -> [String: String] {
    let p = decodeAll(rest)
    var out: [String: String] = [:]
    var i = 0
    while i + 2 < p.count {
        if p[i + 1] == "set" { out[p[i]] = p[i + 2] }
        i += 3
    }
    return out
}
