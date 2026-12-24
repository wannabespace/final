import Foundation

/// The agents a chat runs on. A pick's prefix names its agent ("codex:gpt-6.3"); none is Claude Code's.
public enum Agent: String, CaseIterable, Sendable {
    case claude, codex, antigravity, grok

    public static func of(_ pick: String) -> Agent {
        if pick.hasPrefix("codex:") { return .codex }
        if pick.hasPrefix("agy:") { return .antigravity }
        if pick.hasPrefix("grok:") { return .grok }
        return .claude
    }

    public var prefix: String {
        switch self { case .claude: ""; case .codex: "codex:"; case .antigravity: "agy:"; case .grok: "grok:" }
    }

    public var title: String {
        switch self { case .claude: "Claude Code"; case .codex: "Codex"; case .antigravity: "Antigravity"; case .grok: "Grok" }
    }

    /// Who the composer's hint names ("Ask Claude…").
    public var who: String {
        switch self { case .claude: "Claude"; case .codex: "Codex"; case .antigravity: "Antigravity"; case .grok: "Grok" }
    }

    public var command: String {
        switch self { case .claude: "claude"; case .codex: "codex"; case .antigravity: "agy"; case .grok: "grok" }
    }

    /// The SF Symbol name the Mac's `pixel_mark` draws as this agent's bitmap.
    /// The agent's own sign-in, run in a terminal on the machine (server/rpc.blood's `Agent.login`).
    public var login: String {
        switch self {
        case .claude: "claude auth login"
        case .codex: "codex login --device-auth"
        case .antigravity: "agy login"
        case .grok: "grok login"
        }
    }

    /// Who turns this chat's speech into text (voice.blood's `Agent.ears`). Each provider has a
    /// speech model, but none is offered under the sign-in its CLI keeps, and Final holds no key:
    /// so every agent's chats are heard by Apple's recognizer on the device.
    public var ears: String {
        switch self {
        case .claude, .codex, .antigravity, .grok: "On this iPhone"
        }
    }

    public var symbol: String {
        switch self { case .claude: "asterisk"; case .codex: "curlybraces"; case .antigravity: "atom"; case .grok: "bolt" }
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

/// A model the list offers (server/chat.blood's `Model`): its series (what a pick keeps), its name now,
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

/// The models in the server's `models` record: five fields a model.
public func parseModels(_ record: String) -> [Model] {
    let parts = decodeAll(record)
    var out: [Model] = []
    var i = 0
    while i + 5 <= parts.count {
        out.append(Model(series: parts[i], name: parts[i + 1], about: parts[i + 2], older: parts[i + 3] == "older",
                         levels: parts[i + 4].split(separator: ",").map(String.init)))
        i += 5
    }
    return out
}
