import Foundation

/// A message an agent sent the chat (server/bots/subagents.blood's `from_agent`), read back as
/// `said_from` does: the agent's name and id, and the words.
public func saidFrom(_ text: String) -> (name: String, id: String, text: String)? {
    let head = "[final] From "
    guard text.hasPrefix(head), let end = text.range(of: ":\n\n") else { return nil }
    let said = text[text.index(text.startIndex, offsetBy: head.count)..<end.lowerBound]
    guard let at = said.range(of: "; ", options: .backwards), Int(said[at.upperBound...].prefix { $0 != " " }) != nil else { return nil }
    let who = said[..<at.lowerBound]
    guard let open = who.range(of: " (", options: .backwards), let close = who.range(of: "), ", options: .backwards),
          open.lowerBound > who.startIndex, open.upperBound < close.lowerBound else { return nil }
    return (String(who[..<open.lowerBound]), String(who[open.upperBound..<close.lowerBound]), String(text[end.upperBound...]))
}

/// A queued message on its row: an agent's by its name (`queued_words`).
public func queuedWords(_ text: String) -> String { saidFrom(text).map { "\($0.name): \($0.text)" } ?? text }

/// How a subagent's question stands (server/bots/asks.blood's `AskedOf`).
public enum AskedOf: String, Sendable { case waits, person, agent, gone }

/// A question a subagent ended asking, as its agent's chat is told of it (the `asks` line).
public struct KidAsk: Equatable, Sendable, Identifiable {
    /// `<chat>:<place>`, as the wake that tells of it names it.
    public var key: String
    public var state: AskedOf
    public var said: String
    public var picks: [Int]
    public var qs: [Asked]
    public var id: String { key }
    public var kid: String { askedKid(key) }

    init?(_ p: [String]) {
        guard p.count >= 7, (p.count - 4) % 3 == 0 else { return nil }
        key = p[0]; state = AskedOf(rawValue: p[1]) ?? .gone; said = p[2]
        picks = askKeys(p[3]).map { Int($0) ?? 0 }
        qs = stride(from: 4, to: p.count, by: 3).map { Asked(lead: p[$0], question: p[$0 + 1], choices: p[$0 + 2].split(separator: "\n").map(String.init)) }
    }

    /// Its card: `live` while the subagent takes an answer.
    public func card(live: Bool) -> Asking {
        let settled = state != .waits
        return Asking(prose: "", pages: qs.enumerated().map { i, q in AskPage(question: q.lead, choices: q.choices, picked: settled && i < picks.count ? picks[i] : nil) },
                      several: qs.count > 1 ? qs : [], state: settled ? .settled : live ? .live : .kept)
    }

    /// Who answered, as the person reads it (`answered_line`); the words when no choice says them.
    public func answered(by agent: String) -> String {
        let who: String
        switch state {
        case .waits: return ""
        case .gone: return "Not answered"
        case .person: who = "You answered"
        case .agent: who = "\(agent.isEmpty ? "The chat that started it" : agent) answered"
        }
        return picks.isEmpty && !said.isEmpty ? "\(who): \(said)" : who
    }
}

/// The chat a question's key names (`asked_kid`), and the keys written in `text` (`ask_keys`).
public func askedKid(_ key: String) -> String { String(key.prefix { $0 != ":" }) }
public func askKeys(_ text: String) -> [String] { text.split(separator: " ").map(String.init) }

extension Project {
    /// Whether subagent question `a` takes an answer now: it waits, and nothing is on its way there.
    public func takes(_ a: KidAsk) -> Bool {
        guard a.state == .waits, let k = chat(a.kid) else { return false }
        return !k.busy && k.unsent.isEmpty && k.hold == nil
    }

    /// The subagent of `c` whose question its agent was told of and left (`App.kid_waiting`).
    public func kidWaiting(_ c: Chat) -> Chat? {
        for key in c.kidAsks { if let k = chat(askedKid(key)), !k.archived, !k.busy, k.unsent.isEmpty, k.hold == nil, !k.asksAs.isEmpty { return k } }
        return nil
    }

    /// What a banner says chat `c` asks: its own question, else its waiting subagent's.
    public func asksNow(_ c: Chat) -> String {
        if !c.asksAs.isEmpty { return c.asksAs }
        return kidWaiting(c).map { "\($0.title) asks: \($0.asksAs)" } ?? ""
    }
}
