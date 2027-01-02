import Foundation

// The ways on from a limit (models/limits.blood's `ways_among` and server/bots/limited_subagents.blood): another sign-in,
// another model or another CLI, none of them taken but by the person's press; and subagents that wait together.

/// A sign-in of CLI `agent` on a machine (`Account`): "" is the CLI's own.
public struct Account: Equatable, Sendable {
    public var agent: Agent
    public var id: String
    public var name: String
    public init(agent: Agent = .claude, id: String, name: String) { self.agent = agent; self.id = id; self.name = name }
    public var title: String { !name.isEmpty ? name : id.isEmpty ? "\(agent.title)'s own" : "Account \(id)" }

    /// The sign-ins an `accounts` line's parts say (`read_accounts`).
    static func list(_ p: [String]) -> [Account] { stride(from: 0, to: p.count - 2, by: 3).compactMap { i in
        Agent.allCases.first { $0.command == p[i] }.map { Account(agent: $0, id: p[i + 1], name: p[i + 2]) }
    } }
}

/// A way on (`GoOn`): `how` and `what` as a `ways` line has them, and what its button says.
public struct GoOn: Equatable, Sendable, Identifiable {
    public enum How: String, Sendable { case go = "try", stop, account = "as", on }
    public var how: How
    public var what = ""
    public var label: String
    public var agent: Agent
    public var id: String { how.rawValue + what }
}

/// Subagents that wait for one limit, and their words (`KidsWait`).
public struct KidsWait: Identifiable {
    public var kids: [Chat]
    public var words: String
    public var id: String { kids[0].id }
}

/// Claude's families that have a limit of their own (`FAMILIES`).
let families = ["Opus", "Sonnet", "Haiku", "Fable"]

/// Another model of CLI `a` in `list`, when the limit named `kind` is one model's or family's alone (`other_of`).
public func otherOf(_ list: [Model], _ a: Agent, _ kind: String) -> Model? {
    let k = kind.lowercased()
    guard a == .claude ? families.contains(where: { $0.lowercased() == k }) : a == .codex && list.contains(where: { $0.series == "codex:\(k)" || $0.name.lowercased() == k }) else { return nil }
    let first = k == "opus" ? "sonnet" : "opus"
    let mine = list.filter { $0.agent == a && !$0.older && !$0.series.isEmpty && !"\($0.series) \($0.name)".lowercased().contains(k) }
    return mine.first { $0.series.contains(first) } ?? mine.first
}

extension Limits {
    /// Whether it refuses turns at `now` (`Limits.state` "out").
    func out(_ now: Int64) -> Bool { tightest(now).map { $0.out || $0.used >= 100 } ?? false }
}

extension Chat {
    /// Whether it is a subagent on another machine than this server's (`Chat.far`): the sign-ins here are none of its,
    /// and it moves to no other CLI.
    public var far: Bool { cwd.contains("://") }

    /// The error it ended on that another model, CLI or sign-in may go past (`Chat.stuck`).
    public var stuck: Int? {
        if let k = limitItem { return k }
        guard let last = items.last, last.kind == .error, ["credit", "spend", "overload", "other"].contains(last.stop) else { return nil }
        return items.count - 1
    }
}

extension Project {
    private func ns(_ d: Date) -> Int64 { Int64(d.timeIntervalSince1970 * 1e9) }

    /// The ways chat `c`, stopped at a limit or for a cause another CLI may not have, can go on now (`ways_among`).
    public func waysOn(_ c: Chat, now: Date = Date()) -> [GoOn] {
        let at = ns(now), own = c.agent, kind: String
        if let k = c.stuck { let said = limitKind("", c.items[k].text); kind = said == "usage" ? limitKind("", c.items[k].detail) : said } else if let h = c.hold { kind = h.kind } else { return [] }
        var out: [GoOn] = []
        // A CLI's own with no address is signed out, or an API key's, which is no sign-in to go on as.
        let open = accountsFor(own).filter { $0.id != c.account && !($0.id.isEmpty && ($0.name.isEmpty || keys[own.command] != nil)) }
            .map { ($0, limitsOf(own, $0.id)?.left(for: "\(c.pick) \(c.model)", at) ?? -1) }.filter { $0.1 != 0 }
        if !c.far, let most = open.map(\.1).max(), let x = open.first(where: { $0.1 == most })?.0 {
            out.append(GoOn(how: .account, what: x.id, label: "Continue as \(x.title)", agent: own))
        }
        if let m = otherOf(models, own, kind) { out.append(GoOn(how: .on, what: m.series, label: "Continue on \(m.name)", agent: own)) }
        if c.far { return out }
        let others = Agent.allCases.compactMap { a -> GoOn? in
            guard a != own, !cannotRun(a), spentUntil(a, at) == nil,
                  let m = models.first(where: { $0.agent == a && !$0.older }) else { return nil }
            return GoOn(how: .on, what: m.series, label: "Continue on \(a.title)" + (keys[a.command] != nil && accountsFor(a).isEmpty ? " with its API key" : ""), agent: a)
        }
        return out + others.prefix(2)
    }

    /// Until when every sign-in of CLI `a` is at its limit (0 not known), nil while one is not (`spent_until`).
    private func spentUntil(_ a: Agent, _ at: Int64) -> Int64? {
        var vias = accounts.filter { $0.agent == a && !($0.id.isEmpty && $0.name.isEmpty) }.map(\.id)
        if vias.isEmpty { vias = [""] }
        let out = vias.compactMap { via in limitsOf(a, via).flatMap { $0.out(at) ? $0.tightest(at)?.resets ?? 0 : nil } }
        return out.count < vias.count ? nil : out.filter { $0 > 0 }.min() ?? 0
    }

    /// The sign-ins of CLI `a` to choose from, one an address; none where there is only one (`App.accounts_for`).
    public func accountsFor(_ a: Agent) -> [Account] {
        var seen: Set<String> = []
        let list = accounts.filter { $0.agent == a }.filter { x in
            let at = x.name.trimmingCharacters(in: .whitespaces).lowercased()
            return at.isEmpty || seen.insert(at).inserted
        }
        return list.count < 2 ? [] : list
    }

    /// The sign-in the next chat of CLI `a` takes (`App.account_next`): the one picked here last, else that of its chat
    /// last active; while that one is at its limit, the one of the others with most left, never the API key's.
    public func nextAccount(_ a: Agent, now: Date = Date()) -> String {
        let list = accountsFor(a), at = ns(now)
        let last = chats.filter { $0.agent == a && !$0.blank && !$0.far }.max { ($0.active ?? .distantPast) < ($1.active ?? .distantPast) }
        let id = picked[a] ?? last?.account ?? "", mine = list.contains { $0.id == id } ? id : ""
        func left(_ id: String) -> Int { limitsOf(a, id)?.tightest(at).map { $0.out ? 0 : max(100 - $0.used, 0) } ?? -1 }
        guard left(mine) == 0 else { return mine }
        return list.filter { !$0.name.isEmpty && left($0.id) != 0 && !($0.id.isEmpty && keys[a.command] != nil) }.max { left($0.id) < left($1.id) }?.id ?? mine
    }

    /// The sign-in chat `id` runs on for CLI `a` (`App.via_here`): a started one's own, else the one its next chat takes.
    public func accountOf(_ id: String, _ a: Agent) -> String {
        guard let c = chat(id), !c.blank, c.agent == a else { return nextAccount(a) }
        return accountsFor(a).contains { $0.id == c.account } ? c.account : ""
    }

    /// Puts new chats of CLI `a` on its sign-in `who`, and chat `id` when it is a started one of that CLI, from its
    /// next message, its session going on (`App.use_account`).
    public func useAccount(_ id: String, _ a: Agent, _ who: String) {
        picked[a] = who
        guard let i = chats.firstIndex(where: { $0.id == id }), !chats[i].blank, chats[i].agent == a, chats[i].account != who else { return }
        chats[i].account = who
        say(records("account\t\(id)\t\(chats[i].cwd)", [who]))
    }

    /// What the machine knows of sign-in `via` of CLI `a`'s limits (`App.limits_of`).
    public func limitsOf(_ a: Agent, _ via: String) -> Limits? { limits.first { $0.agent == a && $0.via == via } }

    /// Why no other CLI is among them (`App.no_ways`): "Codex is at its limit until 16:00, Grok is signed out."
    public func noWays(_ c: Chat, now: Date = Date(), calendar: Calendar = .current) -> String {
        if c.far { return "" }
        let at = ns(now)
        let said = Agent.allCases.enumerated().compactMap { i, a -> String? in
            guard a != c.agent else { return nil }
            if i < agentStates.count, agentStates[i] == "missing" { return "\(a.title) is not installed" }
            if cannotRun(a) { return "\(a.title) is signed out" }
            guard let until = spentUntil(a, at) else {
                return models.contains { $0.agent == a && !$0.older } ? nil : "\(a.title) has not told its models"
            }
            guard until > 0 else { return "\(a.title) is at its limit" }
            let when = atShort(Date(timeIntervalSince1970: Double(until) / 1e9), now: now, calendar: calendar)
            return "\(a.title) is at its limit \(when.hasPrefix("in ") ? "for \(when.dropFirst(3)) more" : "until \(when)")"
        }
        return said.isEmpty ? "" : said.joined(separator: ", ") + "."
    }

    /// The subagents of chat `id` that wait for a limit, those of one CLI's sign-in together (`App.kids_waiting`).
    public func kidsWaiting(_ id: String, now: Date = Date(), calendar: Calendar = .current) -> [KidsWait] {
        var groups: [(key: String, kids: [Chat])] = []
        for k in chats where k.parent == id && !k.archived && k.hold != nil {
            let key = k.agent.rawValue + "|" + k.account + "|" + (Remote(address: k.cwd)?.at("") ?? "")
            if let i = groups.firstIndex(where: { $0.key == key }) { groups[i].kids.append(k) } else { groups.append((key, [k])) }
        }
        return groups.map { g in
            // The first to go on says when.
            let first = g.kids.min { ($0.hold?.until ?? 0) < ($1.hold?.until ?? 0) } ?? g.kids[0]
            let when = (first.heldWords(now: now, calendar: calendar) ?? "").components(separatedBy: " · ").last ?? ""
            return KidsWait(kids: g.kids, words: "\(g.kids.count) \(g.kids.count == 1 ? "waits" : "wait") for \(groups.count == 1 ? "the" : "\(first.agent.title)'s") limit · \(when)")
        }
    }

    /// The waiting subagents that notice `it` of chat `id` shows the line of: each limit's in the newest notice that has one.
    public func kidsWaiting(_ id: String, at it: Item) -> [KidsWait] {
        guard let c = chat(id), let i = c.index(of: it) else { return [] }
        let mine = Set(kidsFrom(it).map(\.id)), later = Set(c.items[(i + 1)...].filter { $0.kind == .notice && $0.detail == "spawn" }.flatMap { $0.callID.split(separator: " ").map(String.init) })
        return kidsWaiting(id).filter { g in g.kids.contains { mine.contains($0.id) } && !g.kids.contains { later.contains($0.id) } }
    }

    /// Whether way `w` of chat `c` is a new chat on another CLI, which the person's draft goes to: not for an agent,
    /// which moves itself, nor for a subagent, which its server moves.
    public func opensNew(_ c: Chat, _ w: GoOn) -> Bool { w.how == .on && w.agent != c.agent && !c.isBot && chat(c.parent) == nil }

    /// Takes way `w` for `chats`, stopped at one limit, all at once: one line (`ways`).
    public func go(_ chats: [Chat], _ how: GoOn.How, _ what: String = "") {
        guard state == .joined, let first = chats.first else { return }
        say("ways\t\(first.id)\t\(how.rawValue)\t\(chats.map(\.id).joined(separator: " "))\t\(what)")
    }

    /// The person goes on from chat `id` in another one: it waits no more.
    public func leftLimit(_ id: String) { if chat(id)?.hold != nil { say("unhold\t\(id)\tswitched") } }
}

extension Chat {
    /// The draft a new chat on another CLI starts with after this one stopped at a limit (`App.limit_on`): `draft`, or
    /// its last message, and where the work so far is when some was done.
    public func movedOn(_ draft: Kept.Draft) -> Kept.Draft {
        var d = draft
        if d.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, d.images.isEmpty, d.pastes.isEmpty { d.text = sentBack(1) ?? "" }
        let turn = items.reversed().prefix { !$0.opens && !$0.compacts }
        guard turn.contains(where: { $0.kind == .tool || $0.kind == .thinking || ($0.kind == .assistant && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }) else { return d }
        d.text += (d.text.isEmpty ? "" : "\n\n") + "The work so far is in \(chatsDir("~", cwd))/\(id).md."
        return d
    }
}

/// What a limit's alert says is happening now (`App.limit_now`): while chat `c` waits, when it goes on by itself; once
/// it went on, how.
public func limitNow(_ c: Chat, _ it: Item, held: Bool, now: Date = Date(), calendar: Calendar = .current) -> String {
    func past(_ ns: Int64) -> String { pastShort(ns, calendar) }
    if held, let h = c.hold {
        let when = atShort(h.date, now: now, calendar: calendar)
        return "\(h.known ? "Continues" : "Tries again") by itself \(when.hasPrefix("in ") ? when : "at \(when)")."
    }
    switch it.waited {
    case "resumed": return "Continued by itself at \(past(it.went))."
    case "tried": return "Tried again at \(past(it.went))."
    case "stopped": return "Stopped waiting at \(past(it.went))."
    case "message": return "Your message went on at \(past(it.went))."
    case "switched": return "Continued on another model at \(past(it.went))."
    default: return ""
    }
}
