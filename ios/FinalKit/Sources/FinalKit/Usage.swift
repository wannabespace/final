import Foundation

// Usage analytics (usage/usage.blood's twin on the phone; docs/ANALYTICS.md, Phones): which features are
// used and how much each turn used, as events of one fixed catalogue (`Usage.Name`) whose
// properties are typed (`Usage.Props`), sent in batches to the developer's PostHog project
// (usage/posthog.blood, through gen.swift) only once the person has agreed. What was said or where is
// never a property: no field of `Props` is a string but a `Token`, which only this file makes, from
// a word of a fixed shape that a list the app knows has, or else "other".

/// The one property type that holds text.
public struct Token: Encodable, Equatable, Sendable {
    public let text: String
    fileprivate init(_ word: String) { text = word }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(text)
    }

    /// The most a token's word can be.
    static let most = 64

    /// `word` when it is one of `known` and of a token's shape, else "other".
    static func of(_ word: String, _ known: [String]) -> Token { Token(known.contains(word) && shaped(word) ? word : "other") }

    /// Lowercase letters, digits and `. _ - : [ ]`, at most `most`.
    private static func shaped(_ word: String) -> Bool {
        !word.isEmpty && word.utf8.count <= most && word.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || "._-:[]".utf8.contains($0) }
    }

    /// A pick's model as the model list names it, "default" for an agent's own.
    static func model(_ pick: String, _ known: [String]) -> Token {
        let series = splitLevel(pick).0
        return series.isEmpty ? Token("default") : of(series, known)
    }

    /// A pick's reasoning level, "default" for none.
    static func level(_ pick: String, _ known: [String]) -> Token {
        pick.contains("@") ? of(splitLevel(pick).1, known) : Token("default")
    }

    /// The model an agent said it ran, kept when it starts as the agents' own ids do; "unknown"
    /// before any turn says.
    static func ran(_ id: String) -> Token {
        if id.isEmpty { return Token("unknown") }
        let families = ["claude-", "gpt-", "o1", "o3", "o4", "codex", "gemini-", "grok-"]
        return Token(shaped(id) && families.contains { id.hasPrefix($0) } ? id : "other")
    }

    /// The app's version ("0.1.0"), "dev" for none.
    static func version(_ v: String) -> Token {
        if v.isEmpty { return Token("dev") }
        return Token(v.utf8.count <= 16 && v.utf8.allSatisfy { (48...57).contains($0) || $0 == 46 } ? v : "other")
    }

    /// The device's language as its two or three letters, "und" when unknown.
    static func language(_ code: String) -> Token {
        Token((2...3).contains(code.utf8.count) && code.utf8.allSatisfy { (97...122).contains($0) } ? code : "und")
    }
}

/// The app's analytics: whether the person agreed, the events waiting (kept in a small file) and
/// their sending. Silent with no key or host, and until `share(true)`.
@MainActor
public final class Usage {
    public static let shared = Usage(defaults: .standard, file: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("usage"))

    /// The phone's catalogue: names the Mac's has (usage/catalogue.blood's `Name`), for the same acts.
    enum Name: String, Encodable, CaseIterable {
        case appLaunch = "app_launch", appActivate = "app_activate"
        case machineAdd = "machine_add", machineForget = "machine_forget", machineLink = "machine_link", projectOpen = "project_open", fileOpen = "file_open"
        case chatNew = "chat_new", chatOpen = "chat_open", chatArchive = "chat_archive", chatUnarchive = "chat_unarchive", chatRename = "chat_rename"
        case messageSend = "message_send", turnStop = "turn_stop", turnContinue = "turn_continue", turnEnd = "turn_end", modelPick = "model_pick", answerPick = "answer_pick"
        case queueInterrupt = "queue_interrupt", queueEdit = "queue_edit", queueRemove = "queue_remove"
        case botNew = "bot_new", botCreate = "bot_create"    }

    enum Outcome: String, Encodable { case ok, failed, stopped }
    enum Failure: String, Encodable {
        case signedOut = "signed_out", rateLimited = "rate_limited", overloaded, contextFull = "context_full", sessionLost = "session_lost"
        case agentMissing = "agent_missing", network, refused, timeout, other
    }
    enum Theme: String, Encodable { case light, dark }
    enum AgentKind: String, Encodable { case claude, codex, antigravity, grok }
    enum Place: String, Encodable { case ssh, tailscale }

    /// Every property an event can have; one sets those it has and the rest are left out. Only
    /// numbers, booleans, the enums above and `Token`: UsageTests reads this to prove it.
    struct Props: Encodable {
        var agent: AgentKind?
        var model: Token?
        var modelRan: Token?
        var level: Token?
        var place: Place?
        var bot: Bool?
        var kid: Bool?
        var outcome: Outcome?
        var failure: Failure?
        var tokens: Int?
        var cachedTokens: Int?
        var costUsd: Double?
        var contextTokens: Int?
        var contextWindow: Int?
        var durationMs: Int?
        var tools: Int?
        var asks: Bool?
        var first: Bool?
        var queued: Bool?
        var images: Int?
        var archived: Bool?
        var folders: Int?
        var machines: Int?
        var index: Int?
        var count: Int?
        var question: Int?
        var kind: ShownKind?
        var theme: Theme?
        var reduceMotion: Bool?
    }

    /// What every event carries, and `app_launch` sets on the install (`$set`).
    struct Common: Encodable {
        var appVersion = Token.version("")
        var appBuild = 0
        var osMajor = 0
        var osMinor = 0
        var language = Token.language("")
    }

    /// One event as PostHog's batch endpoint takes it.
    private struct Wire: Encodable {
        enum Key: String, CodingKey { case lib = "$lib", libVersion = "$lib_version", geoip = "$geoip_disable", set = "$set" }
        struct Properties: Encodable {
            var props: Props
            var common: Common
            var launch: Bool
            func encode(to encoder: Encoder) throws {
                try props.encode(to: encoder)
                try common.encode(to: encoder)
                var c = encoder.container(keyedBy: Key.self)
                try c.encode("final-ios", forKey: .lib)
                try c.encode(common.appVersion, forKey: .libVersion)
                try c.encode(true, forKey: .geoip)
                if launch { try c.encode(common, forKey: .set) }
            }
        }
        var event: Name
        var distinctId: String
        var uuid: String
        var timestamp: String
        var properties: Properties
    }

    /// What an answer means for the events sent: kept or refused for good, they go; else they are
    /// tried again, after the seconds the server asked for.
    enum Reply: Equatable { case gone, again(Double) }

    /// The most events kept waiting (the oldest go) and in one request; how long events wait to go
    /// together; a failed send's first wait and its longest (seconds).
    static let queueMost = 500, batchMost = 100
    static let flushEvery = 10.0, backoffFirst = 15.0, backoffMost = 1800.0

    private let defaults: UserDefaults
    private let file: URL
    private var key = "", host = ""
    var common = Common()
    /// Posts a body to an address: the answer's status and its Retry-After, nil for no answer.
    var post: (URL, Data) async -> (Int, Double)? = Usage.http
    private(set) var lines: [String] = []
    private var task: Task<Void, Never>?
    private var sending = false
    private var fails = 0
    /// Whether this launch was seen in front yet, and whether the app has been away since.
    private var launched = false, away = false

    init(defaults: UserDefaults, file: URL) { self.defaults = defaults; self.file = file }

    /// Whether this build can send at all: it has a project key and a host.
    public var available: Bool { !key.isEmpty && !host.isEmpty }
    /// What the person said: nil until asked.
    public var agreed: Bool? { defaults.object(forKey: "usage.agreed") as? Bool }
    /// Whether events are recorded.
    public var on: Bool { available && agreed == true }
    /// The random id of this install, made as the person agrees and gone as they stop.
    var id: String { defaults.string(forKey: "usage.id") ?? "" }

    /// Whether `host` is a listener on this device's own loopback: all a debug build may send to.
    public nonisolated static func local(_ host: String) -> Bool { host.hasPrefix("http://127.0.0.1:") || host.hasPrefix("http://localhost:") }

    /// Sets it up as the app starts: where events go (nowhere with either empty) and what each carries.
    public func begin(key: String, host: String, version: String, build: Int, os: (Int, Int), language: String) {
        self.key = key.trimmingCharacters(in: .whitespaces)
        self.host = host.trimmingCharacters(in: .whitespaces)
        common = Common(appVersion: .version(version), appBuild: build, osMajor: os.0, osMinor: os.1, language: .language(language))
        guard on else { return }
        lines = ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
        if !lines.isEmpty { schedule(Self.flushEvery) }
    }

    /// The person's answer, given or taken back at any time: no empties what waits and forgets the id.
    public func share(_ yes: Bool, dark: Bool, still: Bool) {
        guard available, yes != agreed else { return }
        task?.cancel()
        task = nil
        lines = []
        fails = 0
        try? FileManager.default.removeItem(at: file)
        defaults.set(yes, forKey: "usage.agreed")
        defaults.set(yes ? UUID().uuidString.lowercased() : nil, forKey: "usage.id")
        if yes { launch(first: true, dark: dark, still: still) }
    }

    // MARK: What the app says

    /// The app came in front: its launch the first time, a return after being away.
    public func front(dark: Bool, still: Bool) {
        if !launched { launched = true; launch(first: false, dark: dark, still: still) } else if away { record(.appActivate) }
        away = false
    }

    /// The app went away: what waits is kept, and sent now while iOS still lets it run.
    public func back() {
        away = true
        guard !lines.isEmpty else { return }
        save()
        if fails == 0, !sending { task?.cancel(); task = nil; schedule(0) }
    }

    private func launch(first: Bool, dark: Bool, still: Bool) {
        guard on else { return }
        record(.appLaunch, Props(first: first, machines: Kept.machines.count, theme: dark ? .dark : .light, reduceMotion: still))
    }

    public func machineAdd(_ p: Provider) { if on { record(.machineAdd, Props(place: Self.place(p), machines: Kept.machines.count)) } }
    public func machineForget(_ p: Provider) { record(.machineForget, Props(place: Self.place(p))) }
    public func projectOpen(_ p: Provider) { record(.projectOpen, Props(place: Self.place(p))) }

    /// A file a reply shows, or names, was asked for: whether this phone shows it, never its name.
    public func fileOpen(_ k: ShownKind, shown: Bool) { record(.fileOpen, Props(outcome: shown ? .ok : .failed, kind: k)) }

    static func place(_ p: Provider) -> Place { p == .tailscale ? .tailscale : .ssh }

    // MARK: Recording and sending

    func record(_ name: Name, _ props: Props = Props()) {
        guard on else { return }
        lines.append(line(name, props, at: Date()))
        if lines.count > Self.queueMost { lines.removeFirst(lines.count - Self.queueMost) }
        schedule(Self.flushEvery)
    }

    func line(_ name: Name, _ props: Props, at: Date) -> String {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let w = Wire(event: name, distinctId: id, uuid: UUID().uuidString.lowercased(), timestamp: at.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)),
                     properties: .init(props: props, common: common, launch: name == .appLaunch))
        return (try? e.encode(w)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    private func save() { try? Data(lines.joined(separator: "\n").utf8).write(to: file, options: .atomic) }

    /// Keeps what waits and sends it, in `seconds`; one at a time.
    private func schedule(_ seconds: Double) {
        guard task == nil else { return }
        task = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            self.save()
            let next = await self.send()
            guard !Task.isCancelled else { return }
            self.task = nil
            if !self.lines.isEmpty { self.schedule(next) }
        }
    }

    /// Sends what waits, a batch at a time, and gives how long to wait before the next send.
    func send() async -> Double {
        guard on, let url = URL(string: host + "/batch/") else { return Self.flushEvery }
        sending = true
        defer { sending = false }
        while !lines.isEmpty {
            let batch = Array(lines.prefix(Self.batchMost))
            let answer = await post(url, Self.body(key, batch))
            // Taken back meanwhile: nothing more goes, and what waits now is another install's.
            if Task.isCancelled { return Self.flushEvery }
            if case let .again(after) = Self.reply(answer?.0, after: answer?.1 ?? 0) {
                fails += 1
                return Self.backoff(fails, jitter: .random(in: 0..<5), after: after)
            }
            fails = 0
            let sent = Set(batch)
            lines.removeAll { sent.contains($0) }
            save()
        }
        return Self.flushEvery
    }

    static func body(_ key: String, _ lines: [String]) -> Data { Data("{\"api_key\":\(jsonString(key)),\"batch\":[\(lines.joined(separator: ","))]}".utf8) }

    /// 2xx is kept; no answer, 404, 408, 429 and 5xx are tried again; any other 4xx never will be kept.
    static func reply(_ status: Int?, after: Double) -> Reply {
        guard let s = status else { return .again(0) }
        if (200..<300).contains(s) { return .gone }
        return (400..<500).contains(s) && ![404, 408, 429].contains(s) ? .gone : .again(after)
    }

    /// The wait after the `fails`th failure in a row: doubling up to `backoffMost`, with `jitter`,
    /// and never less than the server asked for (a day at most).
    static func backoff(_ fails: Int, jitter: Double, after: Double) -> Double {
        max(min(backoffFirst * pow(2, Double(min(fails, 20) - 1)), backoffMost) + jitter, min(after, 86400))
    }

    private static func http(_ url: URL, _ body: Data) async -> (Int, Double)? {
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.httpMethod = "POST"
        r.httpBody = body
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue("Final", forHTTPHeaderField: "User-Agent")
        guard let (_, answer) = try? await session.data(for: r), let h = answer as? HTTPURLResponse else { return nil }
        return (h.statusCode, Double(h.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 0)
    }

    /// Keeps no cookie, cache or credential.
    private static let session = URLSession(configuration: .ephemeral)

    /// The kind of a failure from its words, which are never sent themselves (usage/usage.blood's `failure_of`).
    static func failure(_ words: String) -> Failure {
        let w = words.lowercased()
        func any(_ xs: String...) -> Bool { xs.contains { w.contains($0) } }
        if any("rate limit", "rate_limit", "429", "usage limit", "quota") { return .rateLimited }
        if any("overloaded", "529", "503", "capacity") { return .overloaded }
        if any("prompt is too long", "context window", "context length", "too many tokens", "maximum context") { return .contextFull }
        if any("log in", "login", "sign in", "signed out", "unauthorized", "401", "authentication", "api key", "credential") { return .signedOut }
        if any("command not found", "not installed", "no such file", "is missing") { return .agentMissing }
        if any("session", "resume") { return .sessionLost }
        if any("timed out", "timeout") { return .timeout }
        if any("network", "connection", "econn", "dns", "unreachable", "ssh") { return .network }
        if any("refus", "denied", "forbidden", "403", "policy") { return .refused }
        return .other
    }
}

/// A turn of a chat this phone sent to: whether one of its messages began it (else one of them
/// waits for the next), how many of its messages wait, and what the chat's meter and transcript
/// said as it began, for the install that was sharing then.
struct Turn {
    var mine: Bool
    /// The server echoed its message: until then what is heard of the chat (its log coming in) is of before.
    var heard = false
    var queued = 0
    var meter: Meter
    var at = Date()
    /// The transcript's last item then; nil once a new link replayed it, its ids with it.
    var after: Int?
    var install: String
}

// What a project records: the demo's, and one with no agreement, nothing.
extension Project {
    var tracks: Bool { usage.on && offline == nil && machine.canned == nil }

    /// What every event about a chat says of it (`App.chat_props`).
    func props(_ c: Chat) -> Usage.Props {
        let known = models + startingModels
        return Usage.Props(agent: Usage.AgentKind(rawValue: c.agent.rawValue), model: .model(c.pick, known.map(\.series)), modelRan: .ran(c.model),
                           level: .level(c.pick, known.flatMap(\.levels)), place: Usage.place(machine.provider), bot: c.isBot, kid: !c.parent.isEmpty)
    }

    func track(_ name: Usage.Name, _ props: Usage.Props = Usage.Props()) { if tracks { usage.record(name, props) } }

    /// Chat `id` came on screen: a new chat or bot the first time, else one opened.
    func opened(_ id: String) {
        let c = chat(id)
        if isNew(id), c?.blank ?? true {
            if begun.insert(id).inserted { track(c?.isBot == true ? .botNew : .chatNew) }
        } else { track(.chatOpen, Usage.Props(place: Usage.place(machine.provider), bot: c?.isBot ?? false, archived: c?.archived ?? false)) }
    }

    /// Chat `id` is one already said, moved to this folder before its first message.
    public func moved(_ id: String) { begun.insert(id) }

    /// A model picked for a chat not started yet, which only the app holds.
    public func picked(_ pick: String, for id: String) {
        var c = chat(id) ?? Chat(id: id, cwd: path)
        c.pick = pick
        track(.modelPick, props(c))
    }

    /// Choice `index` of `count` was taken, for question `question` of those a reply asked.
    public func answered(index: Int, of count: Int, question: Int) { track(.answerPick, Usage.Props(index: index, count: count, question: question)) }

    /// A message goes in chat `c`, as it was before.
    func sent(_ c: Chat, images: Int) {
        guard tracks else { return }
        var p = props(c)
        p.first = c.blank; p.queued = c.busy; p.images = images
        usage.record(.messageSend, p)
        if c.blank, c.isBot {
            var b = props(c)
            b.folders = c.places.count
            usage.record(.botCreate, b)
        }
        if c.busy {
            if turns[c.id] == nil { turns[c.id] = Turn(mine: false, heard: true, meter: c.meter, install: usage.id) }
            turns[c.id]?.queued += 1
        } else { begin(c, queued: 0) }
    }

    private func begin(_ c: Chat, queued: Int) { turns[c.id] = Turn(mine: true, queued: queued, meter: c.meter, after: c.items.last?.id ?? -1, install: usage.id) }

    /// Chat `c` changed: a turn this phone began in it that has ended is recorded, by the link it
    /// was sent on alone, so once; a message of its that waited begins the next.
    func ended(_ c: Chat) {
        guard let t = turns[c.id], t.heard, !c.busy || c.meter.turns > t.meter.turns else { return }
        turns[c.id] = nil
        if t.mine, tracks, t.install == usage.id { usage.record(.turnEnd, took(c, t)) }
        if c.busy, t.queued > 0 {
            begin(c, queued: t.queued - 1)
            turns[c.id]?.heard = true
        }
    }

    /// What a turn took, by the meter since it began.
    private func took(_ c: Chat, _ t: Turn) -> Usage.Props {
        var p = props(c)
        let end = c.endMark, m = c.meter, ms = m.ms - t.meter.ms
        p.outcome = end == "error" ? .failed : end == "stopped" ? .stopped : .ok
        if end == "error" { p.failure = Usage.failure(c.whole ? c.items.last.map { $0.text + " " + $0.detail } ?? "" : c.endedAs) }
        p.tokens = max(0, m.tokens - t.meter.tokens)
        p.cachedTokens = max(0, m.cached - t.meter.cached)
        if m.priced { p.costUsd = (max(0, m.cost - t.meter.cost) * 1e8).rounded() / 1e8 }
        p.contextTokens = m.context
        if m.window > 0 { p.contextWindow = m.window }
        p.durationMs = ms > 0 ? ms : max(0, Int(Date().timeIntervalSince(t.at) * 1000))
        if c.whole, let after = t.after { p.tools = c.items.filter { $0.kind == .tool && $0.id > after }.count }
        p.asks = end.isEmpty && !c.asksAs.isEmpty
        return p
    }

    /// After a replay: the turns that ended while the link was down, but for a message still on its way.
    func caughtUp() {
        for id in turns.keys where !unsure.contains(where: { $0.chat == id }) && !outbox.contains(where: { $0.hasPrefix("send\t\(id)\t") }) {
            turns[id]?.heard = true
            if let c = chat(id) { ended(c) } else { turns[id] = nil }
        }
    }
}
