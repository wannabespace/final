import Foundation

// What a failed turn or a missing folder says, as the Mac says it.

/// Whether what a turn failed with says the agent is not signed in (`signed_out` in app.blood).
public func signedOut(_ text: String) -> Bool {
    let l = text.lowercased()
    return ["failed to authenticate", "not logged in", "please run /login", "invalid authentication", "401 unauthorized"].contains { l.contains($0) }
}

/// Whether a failed turn says its agent's command is not on the machine (server/server.blood's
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
    /// Says `gone` when folder `$1` is not there (the Mac learns it from `TIDY_SCRIPT`'s scan,
    /// which the phone does not run).
    public static let gone = #"[ -d "$1" ] || echo gone"#

    /// Says `gone\t<folder>` for each of the folders given that is not there: the worktrees of
    /// the rows in view, all in one call, so a row says Removed with no check of its own.
    public static let goneAll = #"for d in "$@"; do [ -d "$d" ] || printf 'gone\t%s\n' "$d"; done; exit 0"#
}

/// The folders `Script.goneAll` said are gone, of those it was asked about.
public func goneOf(_ out: String, _ asked: [String]) -> Set<String> {
    var out2: Set<String> = []
    for l in out.components(separatedBy: "\n") where l.hasPrefix("gone\t") {
        let p = String(l.dropFirst(5))
        if asked.contains(p) { out2.insert(p) }
    }
    return out2
}

extension Chat {
    /// Whether it works in a worktree Final made (`<repo>.worktrees/<name>`), which can be
    /// removed under it.
    public var inWorktree: Bool { cwd.contains(worktrees) }
}
