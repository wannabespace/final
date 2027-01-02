import Foundation

// Limits (server/agents/limits.blood and the Mac's models/limits.blood): why a turn stopped, read from the CLI's
// own words and codes; a chat held at its limit until it resets, which its server resumes by its
// clock; and what each CLI says is left of its limits on a machine (`limits` lines).

/// Why a turn stopped (`Stop`): a usage limit, a throttle, no credit, a spend cap, an overload, a
/// sign-out, a full context, or anything else. Only a limit and a throttle wait and go on by themselves.
public enum Stop: String, Sendable, CaseIterable {
    case none = "", limit, throttle, credit, spend, overload, auth, full, foreign, cut, other
    public var waits: Bool { self == .limit || self == .throttle }
}

extension Agent {
    /// The command it runs as (`Agent.command`).
    public var command: String { self == .antigravity ? "agy" : rawValue }
    /// Who makes its models, as a throttle or an overload names them (`Agent.maker`).
    public var maker: String {
        switch self { case .claude: "Anthropic"; case .codex: "OpenAI"; case .antigravity: "Google"; case .grok: "xAI" }
    }
}

/// What the makers' APIs say of a request larger than their model's window (`FULL_WORDS`).
private let fullWords = ["prompt is too long", "input is too long", "exceeds the context window", "exceed context limit", "maximum context length", "context_length_exceeded", "maximum prompt length", "exceeds the maximum number of tokens", "ran out of room in the model's context window"]

/// What says that a session made under another sign-in is not taken up (`FOREIGN_WORDS`).
private let foreignWords = ["encrypted content", "encrypted_content", "history is incompatible with the current model", "signed in to a different account"]

private func holdsAny(_ w: String, _ parts: [String]) -> Bool { parts.contains { w.contains($0) } }

/// Why a turn of agent `a` failed (`stop_of`): from what it said, its HTTP status (0 for none) and its
/// own code (Claude Code's assistant `error`, "rejected" for a rate limit event that refused the
/// turn, Codex's `codexErrorInfo`, an ACP error's number).
public func stopOf(_ a: Agent, _ detail: String, _ status: Int, _ code: String) -> Stop {
    let w = detail.lowercased()
    if code == "contextWindowExceeded" || holdsAny(w, fullWords) { return .full }
    if holdsAny(w, foreignWords) { return .foreign }
    if a == .codex && !code.isEmpty {
        if code == "usageLimitExceeded" { return w.contains("spend cap") ? .spend : !w.contains("hit your usage limit") && holdsAny(w, ["quota exceeded", "billing", "credit"]) ? .credit : .limit }
        if code == "rateLimitExceeded" { return .throttle }
        if code == "responseTooManyFailedAttempts" { return status == 429 ? .throttle : status >= 500 ? .overload : .other }
        if code.hasSuffix("SpendLimitExceeded") || code == "sessionBudgetExceeded" { return .spend }
        if code == "serverOverloaded" || code == "internalServerError" { return .overload }
        if code == "unauthorized" { return .auth }
    }
    if holdsAny(w, ["temporarily limiting requests", "not your usage limit"]) { return .throttle }
    if holdsAny(w, ["capacity_exhausted", "capacity exhausted", "at capacity"]) { return .overload }
    if holdsAny(w, ["credit limit", "spend cap", "limit is set to $0"]) { return .spend }
    if code == "rejected" || code == "-32003" || (w.contains("hit your") && w.contains("limit")) || holdsAny(w, ["usage limit reached", "resource_exhausted", "quota reached", "out of extra usage"]) {
        return holdsAny(w, ["spend limit", "usage credits"]) ? .spend : .limit
    }
    if code == "billing_error" || holdsAny(w, ["credit balance is too low", "quota exceeded", "insufficient_quota", "out of credit"]) { return .credit }
    if holdsAny(w, ["spend limit", "usage credits", "budget"]) { return .spend }
    if status == 529 || code == "overloaded" || holdsAny(w, ["overloaded", "high load"]) { return .overload }
    if code == "authentication_failed" || status == 401 || holdsAny(w, ["failed to authenticate", "not logged in", "please run /login", "invalid authentication"]) { return .auth }
    if status == 429 || code == "rate_limit" || holdsAny(w, ["rate limit", "too many requests", "429"]) { return .throttle }
    if holdsAny(w, ["usage limit", "quota"]) { return .limit }
    return .other
}

/// Which limit a turn hit, as its head names it (`limit_kind`).
public func limitKind(_ kind: String, _ detail: String) -> String {
    let k = kind.lowercased()
    if k == "five_hour" || k == "session" { return "session" }
    if k == "seven_day" || k == "weekly" { return "weekly" }
    for f in families where k == f.lowercased() || k == "seven_day_\(f.lowercased())" { return f }
    let w = detail.lowercased()
    if w.contains("session limit") { return "session" }
    if w.contains("weekly limit") { return "weekly" }
    for f in families where w.contains("\(f.lowercased()) limit") { return f }
    // "You've hit your usage limit for <model>. Switch to another model now, …"
    if let r = detail.range(of: "usage limit for "), let end = detail[r.upperBound...].range(of: ". ") {
        let model = detail[r.upperBound..<end.lowerBound].trimmingCharacters(in: .whitespaces)
        if !model.isEmpty, model.utf8.count <= 40 { return model }
    }
    if !kind.isEmpty && k != "overage" && !k.contains("_") { return kind }
    return "usage"
}

/// What a turn that failed with `stop` says first (`stop_head`); "" keeps its own words.
public func stopHead(_ a: Agent, _ stop: Stop, _ kind: String) -> String {
    switch stop {
    case .limit: "\(a.title)'s \(kind) limit is reached."
    case .throttle: "\(a.maker) is limiting requests for now."
    case .credit: "The API key's account is out of credit."
    case .spend: "A spend limit on the account is reached."
    case .overload: "\(a.maker)'s servers are overloaded right now."
    case .full: "The context is full."
    case .foreign: "\(a.title) cannot go on with this session."
    default: ""
    }
}

/// A chat held at its limit (`Hold`): when it goes on (ns since 1970), which limit, whether its
/// reset is known (else it tries again after a wait), and since when it waits.
public struct Hold: Equatable, Sendable {
    public var until: Int64
    public var kind = ""
    public var known = false
    public var since: Int64 = 0
    public init(until: Int64, kind: String = "", known: Bool = false, since: Int64 = 0) { self.until = until; self.kind = kind; self.known = known; self.since = since }
    public var date: Date { Date(timeIntervalSince1970: Double(until) / 1e9) }
}

/// One window of a CLI's limits as it reported it (`Window`): its name, how much is used (0 to
/// 100, -1 unknown), when it resets (ns, 0 unknown), and whether it refuses turns now.
public struct LimitWindow: Equatable, Sendable {
    public var name: String
    public var used = -1
    public var resets: Int64 = 0
    public var out = false
    public init(name: String, used: Int = -1, resets: Int64 = 0, out: Bool = false) { self.name = name; self.used = used; self.resets = resets; self.out = out }

    /// Its name as people say it (`window_name`).
    public var title: String { windowName(name) }
}

/// A window's name as people say it (`window_name`): "Session", "Week", "Opus week".
public func windowName(_ name: String) -> String {
    switch name {
    case "five_hour": return "Session"
    case "seven_day": return "Week"
    case "seven_day_opus": return "Opus week"
    case "seven_day_sonnet": return "Sonnet week"
    case "": return "Limit"
    default:
        if name.hasPrefix("seven_day_") { return "\(windowName(String(name.dropFirst("seven_day_".count)))) week" }
        // Codex's of any other length, in minutes: "43200m" is its plans' of a month.
        if name.hasSuffix("m"), let n = Int(name.dropLast()), n > 0 {
            let (k, unit) = n % 1440 == 0 ? (n / 1440, "day") : n % 60 == 0 ? (n / 60, "hour") : (n, "minute")
            return k == 1 ? unit.capitalized : "\(k) \(unit)s"
        }
        let s = name.replacingOccurrences(of: "_", with: " ")
        return s.prefix(1).uppercased() + s.dropFirst()
    }
}

/// What a machine knows of one CLI's limits (`Limits`), as a `limits` line says it.
public struct Limits: Equatable, Sendable {
    public var agent: Agent
    public var via = ""
    public var windows: [LimitWindow] = []
    public var asOf: Int64 = 0
    public var why = ""
    public init(agent: Agent) { self.agent = agent }

    /// The parts of a `limits` line (`read_limits`), or none for one that does not read.
    public init?(parts p: [String]) {
        guard p.count >= 6, let a = Agent.allCases.first(where: { $0.command == p[0] }) else { return nil }
        agent = a; via = p[1]; asOf = Int64(p[3]) ?? 0; why = p[4]
        var i = 6
        while i + 4 <= p.count {
            windows.append(LimitWindow(name: p[i], used: Int(p[i + 1]) ?? -1, resets: Int64(p[i + 2]) ?? 0, out: p[i + 3] == "out"))
            i += 4
        }
    }

    /// Its tightest window still applying at `now` (ns): one refusing turns first, then the most used.
    public func tightest(_ now: Int64) -> LimitWindow? {
        windows.filter { ($0.used >= 0 || $0.out) && ($0.resets == 0 || $0.resets > now) }.max { ($0.out ? 1000 : $0.used) < ($1.out ? 1000 : $1.used) }
    }

    /// How much is left for a model (`Limits.left_for`), 0 to 100, -1 not known: another family's limit does not count.
    func left(for model: String, _ now: Int64) -> Int {
        let m = model.lowercased()
        let used = windows.filter { w in
            guard w.used >= 0 || w.out, w.resets == 0 || w.resets > now else { return false }
            guard let f = families.first(where: { w.name.lowercased().contains($0.lowercased()) }) else { return true }
            return m.isEmpty || m.contains(f.lowercased())
        }.map { $0.out ? 100 : $0.used }.max()
        return used.map { max(100 - $0, 0) } ?? -1
    }
}

/// Why nothing is known of agent `a`'s limits, as the Mac says it (`unknown_left`).
public func unknownLeft(_ a: Agent, _ why: String) -> String {
    if why == "key" { return "Left: unknown. \(a.maker) does not tell an API key's balance or limits." }
    if why == "signedout" { return "Left: unknown while \(a.title) is signed out." }
    // What its usage command said (server/agents/limits_probes.blood).
    if why == "plan" { return "Left: unknown. \(a.title) tells it only for a subscription's sign-in." }
    if why == "unread" { return "Left: unknown. \(a.title) could not read it just now." }
    if why == "failed" { return "Left: unknown. \(a.title)'s usage command did not answer." }
    return a == .codex ? "Left: not heard yet. Codex says it after each turn." : "Left: not read yet."
}

/// When a limit resets, short (`atShort`), "" when that is not known.
private func resetShort(_ ns: Int64, _ now: Int64, _ calendar: Calendar) -> String {
    ns <= 0 ? "" : atShort(Date(timeIntervalSince1970: Double(ns) / 1e9), now: Date(timeIntervalSince1970: Double(now) / 1e9), calendar: calendar)
}

/// What a model sheet's section says of agent `a`'s limits (`App.head_left`): "38% left · 15:45", "Limit
/// reached · 15:45"; one family's alone by its name; a reading over an hour old by its time; "" when nothing is known.
public func headLeft(_ l: Limits?, now: Int64, calendar: Calendar = .current) -> String {
    guard let l, let w = l.tightest(now) else { return "" }
    let when = resetShort(w.resets, now, calendar), tail = when.isEmpty ? "" : " · \(when)"
    if w.out || w.used >= 100 { return (w.name.hasPrefix("seven_day_") ? windowName(String(w.name.dropFirst("seven_day_".count))) + " limit" : "Limit") + " reached" + tail }
    return "\(100 - w.used)% left" + (l.asOf > 0 && now - l.asOf > 3_600_000_000_000 ? " as of \(pastShort(l.asOf, calendar))" : tail)
}

/// What the context sheet says of agent `a`'s limits (`App.limit_lines`): each window known, the tightest
/// first, three at most, and when they were read once that is ten minutes ago; or one sentence, with no name,
/// of why nothing is known.
public func limitLines(_ a: Agent, _ l: Limits?, now: Int64, calendar: Calendar = .current) -> [(name: String, words: String)] {
    let live = (l?.windows ?? []).filter { ($0.used >= 0 || $0.out) && ($0.resets == 0 || $0.resets > now) }.sorted { ($0.out ? 1000 : $0.used) > ($1.out ? 1000 : $1.used) }
    guard let l, !live.isEmpty else { return [("", unknownLeft(a, l?.why ?? ""))] }
    let out = live.prefix(3).map { w -> (name: String, words: String) in
        let when = resetShort(w.resets, now, calendar)
        if w.out || w.used >= 100 { return (w.title, "Limit reached" + (when.isEmpty ? "" : " · back \(when.hasPrefix("in ") ? "" : "at ")\(when)")) }
        return (w.title, "\(100 - w.used)% left" + (when.isEmpty ? "" : " · resets \(when)"))
    }
    return l.asOf > 0 && now - l.asOf > 600_000_000_000 ? out + [("", "As of \(pastShort(l.asOf, calendar)).")] : out
}

/// A moment past, short: "14:02".
func pastShort(_ ns: Int64, _ calendar: Calendar) -> String { let at = Date(timeIntervalSince1970: Double(ns) / 1e9); return atShort(at, now: at.addingTimeInterval(-7200), calendar: calendar) }

extension Chat {
    /// The alert of the limit it last stopped at (`Chat.limit_item`): its last error since its last
    /// message, wake or compaction, when that waits.
    public var limitItem: Int? {
        for i in items.indices.reversed() {
            if items[i].kind == .error { return (Stop(rawValue: items[i].stop) ?? .other).waits ? i : nil }
            if items[i].opens || items[i].compacts { return nil }
        }
        return nil
    }

    /// Takes a `held` record's parts (`Chat.take_held`): a hold, or its end, which the limit's
    /// alert keeps as its record.
    public mutating func takeHeld(_ p: [String]) {
        let until = Int64(p.first ?? "") ?? 0
        let k = limitItem
        if until > 0 && p.count >= 6 {
            let h = Hold(until: until, kind: p[1], known: p.count > 6 && p[6] == "yes", since: Int64(p[5]) ?? 0)
            if let i = k { items[i].waited = "" }
            unread = false
            hold = h
            return
        }
        let was = hold != nil
        hold = nil
        guard was, let i = k else { return }
        items[i].waited = p.count > 1 ? p[1] : "stopped"
        items[i].went = p.count > 2 ? Int64(p[2]) ?? 0 : 0
    }
}

/// When a held chat goes on, short (`App.at_short`): "in 12 min" within the hour, else "15:45" today,
/// else "Dec 28 at 09:00", on the phone's clock.
public func atShort(_ at: Date, now: Date, calendar: Calendar = .current) -> String {
    let left = at.timeIntervalSince(now)
    if left < 3600 { return "in \(max(Int((left / 60).rounded(.up)), 1)) min" }
    let f = DateFormatter()
    f.calendar = calendar
    f.timeZone = calendar.timeZone
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "HH:mm"
    if calendar.isDate(at, inSameDayAs: now) { return f.string(from: at) }
    f.dateFormat = "MMM d 'at' HH:mm"
    return f.string(from: at)
}

extension Chat {
    /// What a held chat's row says (`App.held_words`): "Waiting for the limit · back at 15:45", or
    /// with no reset known "… · trying again at 14:20"; nil while it is not held.
    public func heldWords(now: Date, calendar: Calendar = .current) -> String? {
        guard let h = hold else { return nil }
        let when = atShort(h.date, now: now, calendar: calendar)
        let at = when.hasPrefix("in ") ? when : "at \(when)"
        return "Waiting for the limit · \(h.known ? "back" : "trying again") \(at)"
    }
}
