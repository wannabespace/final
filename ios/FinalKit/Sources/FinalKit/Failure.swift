import Foundation

// What a failed turn or a missing folder says, as the Mac says it.

/// Whether what a turn failed with says the agent is not signed in (`signed_out` in app.blood).
public func signedOut(_ text: String) -> Bool {
    let l = text.lowercased()
    return ["failed to authenticate", "not logged in", "please run /login", "invalid authentication", "401 unauthorized"].contains { l.contains($0) }
}

/// Whether a failed turn says its agent's command is not on the machine (server/agents.blood's
/// "<agent> is not installed on this machine." record).
public func agentMissing(_ text: String) -> Bool { text.hasSuffix(" is not installed on this machine.") }

/// An error item's title (`failure_title` in app.blood): what a sign-in that ran out says, a
/// missing agent by the machine's name, the item's own words else.
public func failureTitle(_ it: Item, agent: Agent, machine: String) -> String {
    if it.kind == .error && signedOut(it.detail + " " + it.text) { return "\(agent.title) is signed out on \(machine)." }
    if agentMissing(it.text) { return "\(agent.title) is not installed on \(machine)." }
    return it.text
}

extension Agent {
    /// The line its maker gives to install it, for the person to run there (`Agent.install` in
    /// versions.blood); "" where Final knows none.
    public var install: String {
        switch self {
        case .claude: "curl -fsSL https://claude.ai/install.sh | bash"
        case .codex: "npm install -g @openai/codex"
        case .antigravity: "curl -fsSL https://antigravity.google/cli/install.sh | bash"
        case .grok: ""
        }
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
        return Kept.Draft(text: m.text)
    }

    /// Whether it works in a worktree Final made (`<repo>.worktrees/<name>`), which can be
    /// removed under it.
    public var inWorktree: Bool { cwd.contains(worktrees) }
}
