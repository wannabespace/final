import Foundation

/// The agents a chat runs on. A pick's prefix names its agent ("codex:gpt-6.3"); none is Claude Code's.
public enum Agent: String, CaseIterable, Sendable {
    case claude, codex, antigravity, grok

    public static func of(_ pick: String) -> Agent {
        allCases.first { !$0.prefix.isEmpty && pick.hasPrefix($0.prefix) } ?? .claude
    }

    public var prefix: String {
        switch self { case .claude: ""; case .codex: "codex:"; case .antigravity: "agy:"; case .grok: "grok:" }
    }

    public var title: String {
        switch self { case .claude: "Claude Code"; case .codex: "Codex"; case .antigravity: "Antigravity"; case .grok: "Grok" }
    }

    /// Who the composer's hint names ("Ask Claude…").
    public var who: String { self == .claude ? "Claude" : title }

    /// The agent's own sign-in, run in a terminal on the machine (server/agents/codex_antigravity_grok.blood's `Agent.login`).
    public var login: String {
        switch self {
        case .claude: "claude auth login"
        case .codex: "codex login --device-auth"
        case .antigravity: "agy login"
        case .grok: "grok login"
        }
    }

    /// The SF Symbol name the Mac's `pixel_mark` draws as this agent's bitmap.
    public var symbol: String {
        switch self { case .claude: "logo.claude"; case .codex: "logo.openai"; case .antigravity: "logo.antigravity"; case .grok: "logo.grok" }
    }
}

/// A pick's model without its agent's prefix; "" is the agent's default.
public func modelOf(_ pick: String) -> String { String(pick.dropFirst(Agent.of(pick).prefix.count)) }

/// A pick's series and its reasoning level: "opus@high" is ("opus", "high").
public func splitLevel(_ pick: String) -> (String, String) {
    guard let at = pick.firstIndex(of: "@") else { return (pick, "") }
    return (String(pick[..<at]), String(pick[pick.index(after: at)...]))
}

/// A reasoning level as the list names it: "xhigh" is "Extra High".
public func levelLabel(_ level: String) -> String {
    if level.isEmpty { return "Default" }
    if level == "xhigh" { return "Extra High" }
    return level.prefix(1).uppercased() + level.dropFirst()
}

/// A model's name as the composer shows it: claude-opus-5-5 is Opus 5.5, opus is Opus.
public func modelLabel(_ pick: String) -> String {
    let (m, level) = splitLevel(pick)
    let name = seriesLabel(m)
    return level.isEmpty ? name : "\(name) · \(levelLabel(level))"
}

private func seriesLabel(_ m: String) -> String {
    if m.isEmpty { return "Default model" }
    if Agent.of(m) != .claude { return modelOf(m) }
    if !m.hasPrefix("claude-") { return m.prefix(1).uppercased() + m.dropFirst() }
    let parts = m.dropFirst(7).split(separator: "-", omittingEmptySubsequences: false).map(String.init)
    guard let first = parts.first, !first.isEmpty else { return m }
    var out = first.prefix(1).uppercased() + first.dropFirst()
    let version = parts.dropFirst().filter { $0.count <= 2 }
    if !version.isEmpty { out += " " + version.joined(separator: ".") }
    return out
}

/// A model the list offers (server/chats/chat.blood's `Model`): its series (what a pick keeps), its name now,
/// what it is for, whether it waits under "Older models", and its reasoning levels.
public struct Model: Equatable, Sendable, Identifiable {
    public var series: String
    public var name: String
    public var about: String
    public var older: Bool
    public var levels: [String]
    public var id: String { series }
    public var agent: Agent { Agent.of(series) }

    public init(series: String, name: String, about: String = "", older: Bool = false, levels: [String] = []) {
        self.series = series; self.name = name; self.about = about; self.older = older; self.levels = levels
    }
}

/// The list before any agent has told the server its own (models/models.blood's `models`): Claude
/// Code's default and its three series, as the Mac's window starts with, so a new chat on a
/// server that has not said (an agent slow to answer, or none answering) still picks one.
public let startingModels: [Model] = [
    Model(series: "", name: "Default", about: "What Claude Code is set to use"),
    Model(series: "opus", name: "Opus", about: "Most capable, for hard problems"),
    Model(series: "sonnet", name: "Sonnet", about: "Fast and capable, for everyday work"),
    Model(series: "haiku", name: "Haiku", about: "Fastest, for quick tasks"),
]

/// How each agent's list stands, in `Agent.allCases`' order, from the part the server's
/// `models` record ends with (server/chats/chat.blood's `read_listing`): "listed", "missing", "asking",
/// "signedout", "failed" or "silent"; none from a server that does not say.
public func parseAgentStates(_ record: String) -> [String] {
    let parts = decodeAll(record)
    guard parts.count % 5 == 1, let last = parts.last else { return [] }
    return last.split(separator: " ").map(String.init)
}

/// The models in the server's `models` record: five fields a model.
public func parseModels(_ record: String) -> [Model] {
    let parts = decodeAll(record)
    return stride(from: 0, to: parts.count - 4, by: 5).map { i in
        Model(series: parts[i], name: parts[i + 1], about: parts[i + 2], older: parts[i + 3] == "older", levels: parts[i + 4].split(separator: ",").map(String.init))
    }
}

/// The chat last active of `chats` (one machine's) that has started, of agent `a` when one is
/// given (`App.latest_on`).
func latest(_ chats: [Chat], _ a: Agent?) -> Chat? {
    chats.filter { $0.count > 0 && (a == nil || $0.agent == a) }.max { ($0.active ?? .distantPast) < ($1.active ?? .distantPast) }
}

/// Whether agent `a` is known not to run on the machine of `chats` (`App.cannot_run`): not
/// installed or signed out there as its server says (`states`, `parseAgentStates`), or its
/// latest chat there failed on its sign-in (Claude Code lists its models signed out too).
public func cannotRun(_ a: Agent, chats: [Chat], states: [String]) -> Bool {
    let i = Agent.allCases.firstIndex(of: a) ?? 0
    if i < states.count && (states[i] == "missing" || states[i] == "signedout") { return true }
    guard let last = latest(chats, a)?.items.last else { return false }
    return last.kind == .error && signedOut(last.detail + " " + last.text)
}

/// The model a new chat or bot on a machine starts with (`App.default_pick`): the one its chat
/// last active there ran on, else the one picked last (`last`), while its agent is not known not
/// to run there and the machine lists it; else the first model of the first agent listed there
/// that can; else the one picked last.
public func defaultPick(chats: [Chat], last: String, models: [Model], states: [String]) -> String {
    let tries = (latest(chats, nil).map { [$0.pick] } ?? []) + [last]
    for p in tries where !cannotRun(Agent.of(p), chats: chats, states: states) && models.contains(where: { $0.series == splitLevel(p).0 }) { return p }
    for (i, a) in Agent.allCases.enumerated() where i < states.count && states[i] == "listed" && !cannotRun(a, chats: chats, states: states) {
        if let m = models.first(where: { $0.agent == a && !$0.older }) { return m.series }
    }
    return last
}
