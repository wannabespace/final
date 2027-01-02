import Foundation

/// What an item of the transcript is (server/chats/chat.blood's `Kind`). `wake` begins a turn the agent
/// started on its own; its text is why. `carry` is where Final compacted the chat (Carry.swift).
public enum Kind: Sendable, Equatable { case user, thinking, assistant, tool, notice, error, wake, carry }

/// One entry of the transcript. A tool keeps its description in `text`, its command in `detail`,
/// its output in `output` and, until the call is whole, its streamed input in `input`; an error
/// keeps its title in `text` and raw cause in `detail`.
public struct Item: Equatable, Sendable, Identifiable {
    public var kind: Kind
    public var text = ""
    public var detail = ""
    public var callID = ""
    public var output = ""
    /// The runs of `output` a terminal draws in colour or marks (`termTinted`).
    public var tints: [Tint] = []
    public var done = false
    public var failed = false
    public var input = ""
    public var ms = 0
    public var exit = 0
    /// Window side: when a running tool call was first seen, for its live timer.
    public var started: Date?
    /// When the call was whole by the agent's clock (ms), from its line in the log: with its
    /// result's, how long it ran, the same every time the log is read.
    public var at = 0
    public var images: [String] = []
    /// An error's stop (`Stop`'s word, "" before the server read one) and the reset it said (ns);
    /// how its wait ended ("resumed", "tried", "stopped", "message", "switched") and when.
    public var stop = ""
    public var until: Int64 = 0
    public var waited = ""
    public var went: Int64 = 0
    /// A stopped turn's notice: when the person stopped it (ns), 0 when they did not (`Chat.pausedAt`).
    public var when: Int64 = 0
    /// A message sent while a turn ran or others waited (`queued`), which begins no turn of its log's.
    public var mid = false
    /// Where a message stands in its chat's log, and in the queue how it stands and whether it was asked for now.
    var spot = Spot()
    /// That place as a number of its own in its chat: what a list of the queue knows it by.
    public var place: Int { spot.turn << 20 | spot.n }
    public var lot = Lot.waits
    public var now = false
    /// Position in its chat, stable for the life of the chat (items are only appended).
    public var id = 0

    public init(kind: Kind, text: String = "", detail: String = "", callID: String = "", done: Bool = false, images: [String] = [], mid: Bool = false) {
        self.kind = kind; self.text = text; self.detail = detail; self.callID = callID; self.done = done; self.images = images; self.mid = mid
    }
}

/// How a message in the queue stands (`Lot` in server/chats/chat.blood): it waits, Final's own; its CLI was given it and
/// has not said it took it in; or the CLI went before it said so.
public enum Lot: Sendable { case waits, given, doubt }

/// Freehand's meter: context, tokens with the cached share, cost and working time.
public struct Meter: Equatable, Sendable {
    public var turns = 0
    public var context = 0
    public var window = 0
    public var tokens = 0
    public var cached = 0
    public var cost = 0.0
    public var priced = false
    public var ms = 0
    public var base = 0
    public var baseAt = 0

    public init() {}

    /// The meter as one line: only the context before the first turn ends, "" before that is known.
    public var line: String {
        if turns == 0 || tokens == 0 { return context > 0 ? "context \(count(context))" : "" }
        if context == 0 { return totals }
        return (window > 0 ? "context \(count(context)) / \(count(window))" : "context \(count(context))") + " · " + totals
    }

    /// Adds another meter's totals (a bot's agents, all together).
    public mutating func add(_ m: Meter) {
        turns += m.turns; tokens += m.tokens; cached += m.cached; cost += m.cost; priced = priced || m.priced; ms += m.ms
    }

    /// This meter's totals with another's added: a bot's own turns and its agents', the total.
    public func plus(_ m: Meter) -> Meter { var out = self; out.add(m); return out }

    /// The totals alone, as a bot's board and meter say what its agents used.
    public var totals: String {
        guard tokens > 0 else { return "" }
        let share = cached * 100 / tokens
        return (["\(count(tokens)) tokens (\(share)% cached)"] + (priced ? [money(cost)] : []) + [duration(ms)]).joined(separator: " · ")
    }

    /// How full the context is: 0 under 80%, 1 from 80%, 2 from 95%.
    public var fill: Int {
        guard window > 0 else { return 0 }
        let p = context * 100 / window
        return p >= 95 ? 2 : p >= 80 ? 1 : 0
    }

    public var share: Double { window > 0 ? min(1, Double(context) / Double(window)) : 0 }
}

/// 999, 1.2K, 12.3K, 475K, 1M, 2.5M: a tenth only under a hundred and only when it is not 0.
public func count(_ n: Int) -> String {
    func short(_ whole: Int, _ tenth: Int, _ unit: String) -> String { whole >= 100 || tenth == 0 ? "\(whole)\(unit)" : "\(whole).\(tenth)\(unit)" }
    if n >= 1_000_000 { return short(n / 1_000_000, n % 1_000_000 / 100_000, "M") }
    if n >= 1000 { return short(n / 1000, n % 1000 / 100, "K") }
    return "\(n)"
}

/// `part` of `whole` in whole percent, "<1%" for a sliver (chat/meter_view.blood's `share`).
public func share(_ part: Int, _ whole: Int) -> String {
    guard whole > 0 else { return "" }
    let p = part * 100 / whole
    return p == 0 && part > 0 ? "<1%" : "\(p)%"
}

/// $0.41, <$0.01 for a sliver.
public func money(_ cost: Double) -> String {
    let cents = Int(cost * 100 + 0.5)
    if cents == 0 && cost > 0 { return "<$0.01" }
    return "$\(cents / 100)." + (cents % 100 < 10 ? "0" : "") + "\(cents % 100)"
}

/// 9s, 2m 13s, 1h 5m.
public func duration(_ ms: Int) -> String {
    let s = ms / 1000
    if s >= 3600 { return "\(s / 3600)h \(s % 3600 / 60)m" }
    if s >= 60 { return "\(s / 60)m \(s % 60)s" }
    return "\(s)s"
}

/// How long ago, as the chat list says it: "now", "5m", "3h", "2d", "3w", "4mo", "1y".
public func ago(_ then: Date, now: Date = Date()) -> String {
    let s = max(0, Int(now.timeIntervalSince(then)))
    if s < 60 { return "now" }
    if s < 3600 { return "\(s / 60)m" }
    if s < 86400 { return "\(s / 3600)h" }
    if s < 7 * 86400 { return "\(s / 86400)d" }
    if s < 30 * 86400 { return "\(s / (7 * 86400))w" }
    if s < 365 * 86400 { return "\(s / (30 * 86400))mo" }
    return "\(s / (365 * 86400))y"
}

/// Bytes of a title shown in the chat list.
public let titleMax = 120

/// `line` cut to fit the chat list.
/// Where a file attached for a chat on another machine is there (`CARRIED` in server/chats/titles.blood).
public let carried = "~/.final/images/"

/// `text` as the person reads it: each carried file (`<seed>-<n>-<name>`) by its own name (`as_read`).
public func asRead(_ text: String) -> String {
    guard text.contains(carried) else { return text }
    var out = ""
    var rest = Substring(text)
    while let r = rest.range(of: carried) {
        out += rest[..<r.lowerBound]
        rest = rest[r.upperBound...]
        let end = rest.firstIndex(where: { $0 == " " || $0 == "\n" || $0 == "\t" }) ?? rest.endIndex
        let word = String(rest[..<end])
        let parts = word.components(separatedBy: "-")
        if parts.count >= 3, UInt64(parts[1]) != nil { out += parts[2...].joined(separator: "-") } else { out += carried + word }
        rest = rest[end...]
    }
    return out + rest
}

public func fitTitle(_ line: String) -> String {
    if line.utf8.count <= titleMax { return line }
    var cut = ""
    for ch in line { if cut.utf8.count + ch.utf8.count > titleMax { break }; cut.append(ch) }
    return cut.trimmingCharacters(in: .whitespaces) + "…"
}

/// `line` up to its first ": " or ". " when what comes before reads as a title on its own.
public func firstClause(_ line: String) -> String {
    var cut = line.endIndex
    for mark in [": ", ". "] {
        if let r = line.range(of: mark), line.distance(from: line.startIndex, to: r.lowerBound) >= 12, r.lowerBound < cut { cut = r.lowerBound }
    }
    return String(line[..<cut]).trimmingCharacters(in: .whitespaces)
}

/// A command's exit code and its output, without the notes Claude Code adds.
public func toolOutput(_ raw: String) -> (Int, String) {
    var text = raw
    var exit = 0
    if text.hasPrefix("Exit code ") {
        let end = text.firstIndex(of: "\n") ?? text.endIndex
        exit = Int(text[text.index(text.startIndex, offsetBy: 10)..<end].trimmingCharacters(in: .whitespaces)) ?? 0
        text = end < text.endIndex ? String(text[text.index(after: end)...]) : ""
    }
    var trimmed = Substring(text)
    while let c = trimmed.last, c.isWhitespace { trimmed = trimmed.dropLast() }
    let lines = trimmed.components(separatedBy: "\n")
    if let last = lines.last, last.hasPrefix("Shell cwd was reset to ") {
        text = lines.dropLast().joined(separator: "\n")
    }
    return (exit, text)
}

/// A command as its line shows it: its first line with its `cd …&&` / `export …;` set-up cut.
public func commandLabel(_ command: String) -> String {
    let lines = command.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n")
    guard var line = lines.first?.trimmingCharacters(in: .whitespaces), !line.isEmpty else { return "" }
    func assigns(_ l: String) -> Bool {
        var i = l.startIndex
        while i < l.endIndex, l[i] == "_" || l[i].isLetter || (i > l.startIndex && l[i].isNumber) { i = l.index(after: i) }
        return i > l.startIndex && i < l.endIndex && l[i] == "="
    }
    while line.hasPrefix("cd ") || line.hasPrefix("export ") || assigns(line) {
        let amp = line.range(of: "&&")?.lowerBound ?? line.endIndex
        let semi = line.firstIndex(of: ";") ?? line.endIndex
        let at = min(amp, semi)
        if at >= line.endIndex { break }
        let rest = line[line.index(at, offsetBy: at == amp ? 2 : 1)...].trimmingCharacters(in: .whitespaces)
        if rest.isEmpty { break }
        line = rest
    }
    if line.contains("<<"), lines.count > 2 {
        var head = line[..<(line.range(of: "<<")?.lowerBound ?? line.endIndex)].trimmingCharacters(in: .whitespaces)
        if head.hasSuffix(" -") { head = String(head.dropLast(2)).trimmingCharacters(in: .whitespaces) }
        return "\(head) script · \(lines.count - 2) lines"
    }
    return line
}

/// What follows a project's folder in the folder holding the worktrees Final makes.
public let worktrees = ".worktrees/"

/// One chat as the window sees it: the server's log replayed (server/chats/chat.blood's `Chat`, window side).
public struct Chat: Equatable, Sendable, Identifiable {
    public var id: String
    public var cwd: String
    /// The main folder of the repository its folder is a worktree of, where the path does not say it (`Chat.repo`).
    public var repo = ""
    public var items: [Item] = []
    public var name = ""
    public var model = ""
    public var session = ""
    public var meter = Meter()
    /// The messages waiting, those given to the CLI first, then those asked for now (`Chat.queue`).
    public var queue: [Item] = []
    /// This device's: its messages that have not gone to the server yet (Unsent.swift).
    public var unsent: [Item] = []
    /// Those taken back out of it, which did arrive, and where the log's last message stands.
    var gone: [Item] = []
    var spot = Spot()
    /// Whether no turn runs: busy too while one that waits is about to start the next.
    var rest = true
    public var pick = ""
    /// The model of another agent picked for a bot, which its next turn moves to (`next` record), "" for none.
    public var next = ""
    public var archived = false
    /// When it was last active, by the server's clock.
    public var active: Date?
    /// When its first message went: the first `at` record, or for a chat started here, its first echo.
    public var started: Date?
    public var busy = false
    public var waiting = false
    /// A message has just gone and the server has not begun its turn: nothing of it is in the log yet, so the
    /// working line waits with it, as on the Mac, and both come in together.
    public var setsOut: Bool { busy && waiting && rest }
    public var stopping = false
    /// When the person asked to stop the running turn (`stop` record, ns), 0 while none did.
    var halted: Int64 = 0
    /// And when its `list` record says they stopped the last one, for a chat not opened.
    var pausedAs: Int64 = 0
    /// This device's: when a turn of it was last seen to end.
    var rested: Date?
    public var worked = false
    public var woke = ""
    public var echo = false
    /// Window side: when the running turn was first seen.
    public var since: Date?
    /// A turn ended (a record took `busy` from true to false) and no window has read it since
    /// (`read`): the server's, so the phone and the Mac agree.
    public var unread = false
    /// A bot's name and the seed of its avatar (`bot` record), and for a chat a bot (or another
    /// chat) started, that chat's id (`parent` record).
    public var bot = ""
    public var seed: UInt64 = 0
    public var parent = ""
    /// The chat this one was forked from, its title then and how it goes on from it (`origin`
    /// record: "transcript" or "session"), the twin of `Chat.origin` in server/chats/chat.blood.
    public var origin = ""
    public var originTitle = ""
    public var originKind = ""
    /// A bot's schedules, as the server keeps them (`schedules` record).
    public var schedules: [Schedule] = []
    /// A bot's folders past its first, its `cwd`, where its turns run (`folders` record).
    public var folders: [String] = []
    /// What each of its agent sessions began with, oldest first (`started` records).
    public var starts: [Started] = []
    /// What a bot keeps in its folder: how many files and their bytes (`kept` record).
    public var keptFiles = 0
    public var keptBytes = 0
    /// The machine it is on, as an address with no path (`ssh://mini`), "" until its link says:
    /// with `cwd`, where it is from (`address`), as the Mac's rows carry it.
    public var machine = ""
    /// Whether `items` holds the whole transcript (server/chats/chat.blood's `Chat.whole`): a chat
    /// listed by its `list` record keeps only what its row needs until it is opened and its
    /// server sends its log, between `open` and `shown`.
    public var whole = true
    /// How many turns of its log come before those it holds (`earlier`, then `paged`).
    public var earlier = 0
    /// What its `list` record says of the transcript it does not hold: whether the person sent a
    /// message, how many items there are, how the last one ends and how the last turn ended.
    public var asked = false
    public var size = 0
    public var ends = ""
    public var endedAs = ""
    /// The questions of its subagents it was told of since the person last wrote to it (`Chat.kid_asks`),
    /// and what those its transcript names ask and how each stands (`asks` lines).
    public var kidAsks: [String] = []
    public var asks: [KidAsk] = []
    /// The question its last turn ended asking the person, or "" (`Chat.question`, read by the
    /// server as the turn ends).
    public var asksAs = ""
    /// What a subagent does now, as its `list` record has it, and what it last wrote to another agent this turn.
    public var nowAs = ""
    public var wrote = ""
    /// Held at its limit until it goes on by itself (`held` records, a `list` record's part after
    /// the question), and what the running turn heard of its limits (`Chat.refused`).
    public var hold: Hold?
    /// The sign-in of Claude Code it runs on (`Chat.account`), "" its own.
    public var account = ""
    /// Where Final's own compaction of the chat stands (`Chat.carry`, server/chats/compaction.blood).
    var carry = Carry.none
    /// How long the running turn worked before Final cut it, in ms (`Chat.before_ms`).
    var beforeMs = 0
    var refused = ""
    var refusedUntil: Int64 = 0
    var cause = ""
    var stoppedStatus = 0
    var stoppedStop = ""
    var stoppedUntil: Int64 = 0

    public init(id: String, cwd: String) { self.id = id; self.cwd = cwd }

    /// Where it is from: its folder as an address on its machine, or the folder alone before the
    /// machine is known.
    public var address: String { Remote(address: machine).map { $0.at(cwd) } ?? cwd }

    /// Whether the person sent it a message (`Chat.has_asked`).
    public var hasAsked: Bool { whole ? items.contains { $0.kind == .user } : asked }

    /// How many items the whole transcript has (`Chat.count`).
    public var count: Int { whole ? toldTo : size }

    /// Where the last turn's own items end, a compaction after it apart (`Chat.told_to`).
    private var toldTo: Int {
        var n = items.count
        if let k = items.lastIndex(where: { $0.opens || $0.kind == .carry }), items[k].kind == .carry { n = k }
        while n > 0, items[n - 1].compacts { n -= 1 }
        return n
    }

    /// How the transcript's last item ends it: "error", "stopped", or "" (`Chat.end_mark`).
    public var endMark: String {
        guard whole else { return ends }
        guard let last = items.last(where: { $0.kind != .notice || $0.detail != "set" }) else { return "" }
        if last.kind == .error { return "error" }
        if last.kind == .notice && last.text.hasPrefix("Stopped") { return "stopped" }
        return ""
    }

    /// Whether its messages or replies say `q` (`Chat.says`).
    public func says(_ q: Wanted) -> Bool { items.contains { ($0.kind == .user || $0.kind == .assistant) && q.within($0.text) != nil } }

    /// The line of its newest message or reply that says `q` (`Chat.said`), "" when none does.
    public func said(_ q: Wanted) -> String {
        items.last { ($0.kind == .user || $0.kind == .assistant) && q.within($0.text) != nil }.map { foundLine($0.text, q) } ?? ""
    }

    /// Takes a `list` record's parts (`Chat.take_list`): the chat as its row shows it, its
    /// transcript not here.
    public mutating func takeList(_ p: [String]) {
        guard p.count >= listFields else { return }
        func at(_ s: String) -> Date? { let ns = Double(s) ?? 0; return ns > 0 ? Date(timeIntervalSince1970: ns / 1e9) : nil }
        func n(_ s: String) -> Int { Int(s) ?? 0 }
        cwd = p[0]; name = p[1]; pick = p[2]; model = p[3]; bot = p[4]
        seed = UInt64(p[5]) ?? 0
        parent = p[6]
        archived = p[7] == "yes"
        active = at(p[8]); started = at(p[9])
        busy = p[10] == "yes"; stopping = stopping && busy; unread = p[11] == "yes"; asked = p[12] == "yes"
        size = n(p[13]); ends = p[14]; endedAs = p[15]
        var m = Meter()
        m.turns = n(p[16]); m.context = n(p[17]); m.window = n(p[18]); m.tokens = n(p[19]); m.cached = n(p[20])
        m.ms = n(p[21]); m.base = n(p[22]); m.baseAt = n(p[23])
        m.cost = Double(p[24]) ?? 0
        m.priced = p[25] == "yes"
        meter = m
        asksAs = p[26]
        // "<until> <kind> <yes|>", or "" while it is not held.
        let h = p[27].split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        hold = Int64(h[0]).flatMap { $0 > 0 ? Hold(until: $0, kind: h.count > 1 ? h[1] : "", known: h.count > 2 && h[2] == "yes") : nil }
        account = p[28]
        next = p[29]
        pausedAs = Int64(p[30]) ?? 0
        kidAsks = askKeys(p[31])
        nowAs = p[32]; wrote = p[33]; repo = p[34]
        items = []
        queue = []
        whole = false
    }

    /// The chat begun again for the log its server sends as it opens (`Chat.restart`): what only
    /// this device holds stays, and it is whole only at `shown`, keeping what its row said.
    public func restart() -> Chat {
        var c = Chat(id: id, cwd: cwd)
        c.repo = repo
        c.machine = machine
        c.since = since
        c.whole = false
        c.size = size
        c.asked = asked
        c.unsent = unsent
        return c
    }

    /// Puts the earlier turns a page brought (`App.prepend`) before those it holds; `first` of
    /// its turns are still before them. Those it held keep their ids, so the screen keeps them.
    public mutating func prepend(_ before: [Item], first: Int) {
        earlier = first
        guard !before.isEmpty else { return }
        let base = (items.first?.id ?? 0) - before.count
        var out = before
        for j in out.indices { out[j].id = base + j; out[j].spot.turn += first }
        items = out + items
    }

    /// A bot's folders, the first where its turns run (`Chat.places` in server/chats/chat.blood).
    public var places: [String] {
        var out = [cwd]
        for p in folders where !out.contains(p) { out.append(p) }
        return out
    }

    public var agent: Agent { Agent.of(pick) }

    /// The model the chat shows as its own (`Chat.chosen`): the one picked, though a turn has yet to move it there.
    public var chosen: String { !next.isEmpty ? next : pick.isEmpty ? model : pick }

    /// Whether it has nothing yet: a new chat (`Chat.blank`).
    public var blank: Bool { count == 0 && queue.isEmpty && unsent.isEmpty && !busy }

    /// The name, else its first message's first clause, cut to fit the chat list.
    public var title: String {
        if !bot.isEmpty { return fitTitle(bot) }
        if !name.isEmpty { return fitTitle(name) }
        if !origin.isEmpty { return fitTitle("Fork of " + originTitle) }
        if let first = items.first(where: { $0.kind == .user }) ?? unsent.first {
            let text = untagged(asRead(first.text), first.images.count).trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { return "Image" }
            return fitTitle(firstClause(text.components(separatedBy: "\n")[0].trimmingCharacters(in: .whitespaces)))
        }
        return "New chat"
    }

    /// Whether the last thing in it is an error: a failed chat.
    public var failed: Bool { !busy && endMark == "error" }

    /// Whether its last turn was stopped, by the person (who can go on with it) or, unseen yet, by its agent (`Chat.status`).
    public var stoppedShort: Bool { !busy && (paused > 0 || unread && endMark == "stopped") }

    /// How its last turn ended, as a banner says it (`Chat.ended` in server/chats/chat.blood): the reply's first
    /// line, cut at 120 characters; "Failed: " and the failure's title; "Stopped"; else "Finished".
    public var ended: String {
        guard whole else { return endedAs }
        for it in items.prefix(toldTo).reversed() {
            if it.kind == .error { return "Failed: \(it.text)" }
            if it.kind == .notice && it.text.hasPrefix("Stopped") { return "Stopped" }
            if it.opens { break }
            guard it.kind == .assistant else { continue }
            for l in it.text.split(separator: "\n") {
                let t = l.trimmingCharacters(in: .whitespaces)
                if t.isEmpty { continue }
                return t.count <= 120 ? t : String(t.prefix(120)).trimmingCharacters(in: .whitespaces) + "…"
            }
        }
        return "Finished"
    }

    /// Its messages, sent, waiting or taken back, each with where it stands (`Chat.spot_of`).
    var spots: [(spot: Spot, text: String)] {
        (items.filter { $0.kind == .user } + queue + gone).map { ($0.spot, $0.text) }.sorted { $0.0 < $1.0 }
    }

    /// The log held begins after `n` turns it does not hold: every place in it moves with that (`Chat.begins_at`).
    mutating func begins(at n: Int) {
        let by = n - earlier
        earlier = n
        spot.turn += by
        for i in items.indices where items[i].kind == .user { items[i].spot.turn += by }
        for i in queue.indices { queue[i].spot.turn += by }
        for i in gone.indices { gone[i].spot.turn += by }
    }

    /// A turn starts, with a message or a wake (`Chat.begin_turn`).
    private mutating func beginTurn() {
        refused = ""; refusedUntil = 0; cause = ""; stoppedStatus = 0; stoppedStop = ""; stoppedUntil = 0
        busy = true; waiting = true; rest = false; woke = ""
        for i in queue.indices { queue[i].now = false }
    }

    /// The queued message `<place> <text>` names: the one there, else the first of those words not given.
    private func queued(at p: [String]) -> Int? {
        guard p.count > 1 else { return nil }
        let n = Int(p[0]) ?? queue.count
        return queue.indices.contains(n) && queue[n].text == p[1] ? n : queue.firstIndex { $0.text == p[1] && $0.lot != .given }
    }

    /// Those given first, then those asked for now, each as they stood.
    private mutating func orderQueue() {
        func rank(_ q: Item) -> Int { q.lot == .given ? 0 : q.now ? 1 : 2 }
        queue = (0..<3).flatMap { r in queue.filter { rank($0) == r } }
    }

    /// The CLI is gone with what it had not said it took in.
    mutating func doubtGiven() { for i in queue.indices where queue[i].lot == .given { queue[i].lot = .doubt } }

    /// How queued message `k` stands, in a word, as the Mac's row says it.
    public func standsAs(_ k: Int) -> String {
        switch queue[k].lot {
        case .given: "Going in"
        case .doubt: "Maybe not read"
        case .waits: !busy && hold == nil ? "Not sent" : queue.firstIndex { $0.lot == .waits } == k ? "Next" : "Then"
        }
    }

    /// The folder of its project: the repository's whose worktree it works in, else its own (`Chat.home`).
    public var home: String { !repo.isEmpty ? repo : cwd.range(of: worktrees).map { String(cwd[..<$0.lowerBound]) } ?? cwd }


    /// The worktree branch it runs in, or "" for the folder itself.
    public var branch: String {
        if !repo.isEmpty {
            let parts = cwd.split(separator: "/")
            return parts.suffix(parts.last == repo.split(separator: "/").last ? 2 : 1).joined(separator: "/")
        }
        guard let r = cwd.range(of: worktrees) else { return "" }
        return String(cwd[r.upperBound...])
    }

    mutating func push(_ item: Item) {
        var it = item
        it.id = (items.last?.id ?? -1) + 1
        items.append(it)
    }

    /// Applies one entry of the chat's log (server/chats/records.blood's `apply_record`): a turn's end is
    /// unseen until a `read` record.
    public mutating func apply(record line: String) {
        let was = busy
        applyOne(line)
        if was && !busy { rested = Date() }
        if was && !busy && !line.hasPrefix("list\t"), !line.hasPrefix("carried\t"), !line.hasPrefix("uncut\t") { unread = true }
    }

    private mutating func applyOne(_ line: String) {
        let f = fields(line, 2)
        guard f.count >= 2 else { return }
        switch f[0] {
        case "claude":
            for e in parseEvents(f[1]) { apply(e) }
            return
        case "stop": stopping = true; halted = Int64(f[1]) ?? 0; return
        case "cut": carry = handing ? .closing : busy ? .cutting : carry; return
        case "gave":
            var n = Int(f[1]) ?? 1
            for i in queue.indices where n > 0 && queue[i].lot == .waits { queue[i].lot = .given; n -= 1 }
            orderQueue()
            busy = true
            return
        case "back":
            let last = queue.filter { $0.lot == .given }.count, k = Int(f[1]) ?? 0
            guard k < last else { return }
            queue[last - 1 - k].lot = .waits
            orderQueue()
            if rest && stopping {
                halt()
                busy = queue.contains { $0.lot == .given || $0.now }
            }
            return
        case "stopped":
            doubtGiven()
            if carryEnded("", gone: true) { return }
            stopped("Stopped")
            if !woken { asksAs = "" }
            halt()
            return
        case "took": take(Int(f[1]) ?? 0); return
        case "read": unread = false; return
        case "schedules":
            schedules = parseSchedules(decodeAll(f[1]))
            return
        case "folders":
            folders = decodeAll(f[1])
            return
        case "list":
            takeList(decodeAll(f[1]))
            return
        case "kept":
            let p = decodeAll(f[1])
            if p.count == 2 { keptFiles = Int(p[0]) ?? 0; keptBytes = Int(p[1]) ?? 0 }
            return
        case "at":
            if let ns = Double(f[1]) {
                active = Date(timeIntervalSince1970: ns / 1e9)
                if started == nil { started = active }
            }
            return
        default: break
        }
        let parts = decodeAll(f[1])
        guard let first = parts.first else { return }
        switch f[0] {
        case "pick":
            // An account is its CLI's: on another the chat takes that one's own, or the one a record after this says.
            if Agent.of(first) != agent { account = "" }
            pick = first
            if next == pick { next = "" }
        case "account": account = first
        case "next": next = first == pick ? "" : first
        case "place": cwd = first; repo = parts.count > 1 ? parts[1] : ""
        case "archive":
            archived = first != "no"
            if archived { unread = false }
        case "name", "title": name = fitTitle(first)
        case "bot" where parts.count >= 2:
            bot = first
            seed = UInt64(parts[1]) ?? seed
        case "parent": parent = first
        case "origin" where parts.count >= 3:
            origin = first
            originTitle = parts[1]
            originKind = parts[2]
            // A copy begins an agent session of its own, and what the origin used is not its use.
            if !items.isEmpty {
                // Nor is the origin's stopped turn its to go on with.
                for i in items.indices { items[i].when = 0 }
                kidAsks = []
                session = ""
                name = ""
                var m = Meter()
                m.context = originKind == "session" ? meter.context : 0
                m.window = meter.window
                meter = m
            }
        case "missed": push(Item(kind: .notice, text: "Missed: " + first))
        // What an agent did to a chat it started, or was done to this one by it (server/bots/subagents.blood's
        // `noted`): what, the chat it is about, the words.
        case "noted" where parts.count >= 3 && parts[0] == "spawn": spawned(parts[1], parts[2])
        case "noted" where parts.count >= 3:
            if parts.count > 3 && parts[0] != "stop" { wrote = parts[3] }
            push(Item(kind: .notice, text: parts[2], detail: parts[0], callID: parts[1]))
        case "started": if let st = Started.from(first) { starts.append(st) }
        case "wake" where parts.count > 1 && parts[1] == "handover":
            var it = Item(kind: .carry, callID: parts.count > 2 ? parts[2] : "line", mid: true)
            it.at = meter.context
            it.input = parts.count > 3 ? parts[3] : ""
            push(it)
            carry = .handing
            echo = true
            beginTurn()
        case "carried": takeCarried(parts)
        case "asks": if let a = KidAsk(parts) { asks.removeAll { $0.key == a.key }; asks.append(a) }
        case "uncut": takeUncut(parts.first ?? "")
        case "wake", "user":
            wrote = ""
            // A wake is a turn the server started for a bot: chats it started ended.
            if f[0] == "user" { spot = spot.next(false) }
            // A turn the server's end cut goes on: what was cut is over.
            if f[0] == "wake", parts.count > 1, parts[1] == "restart" { doubtGiven(); halt() }
            let keys = f[0] == "wake" && parts.count > 4 ? parts[4] : ""
            for k in askKeys(keys) { kidAsks.removeAll { askedKid($0) == askedKid(k) }; kidAsks.append(k) }
            push(f[0] == "wake" ? Item(kind: .wake, text: first, detail: parts.count > 1 ? parts[1] : "", callID: keys) : Item(kind: .user, text: first, images: Array(parts.dropFirst())))
            // The person's message answers what the chat asked; a turn the server starts does not. It hands
            // back what its subagents ask too, unless it answers the chat's own question.
            if f[0] == "user" { if asksAs.isEmpty { kidAsks = [] }; asksAs = ""; items[items.count - 1].spot = spot }
            if f[0] == "user" || parts.count < 2 || parts[1] != "carried" { beforeMs = 0 }
            echo = true
            beginTurn()
        case "queued":
            spot = spot.next(true)
            var it = Item(kind: .user, text: first, images: Array(parts.dropFirst()), mid: true)
            it.spot = spot
            queue.append(it)
            busy = true
        case "unqueued":
            if let k = queued(at: parts) { gone.append(queue.remove(at: k)) }
        case "now":
            guard let k = queued(at: parts) else { break }
            var q = queue.remove(at: k)
            q.now = true
            if q.lot == .doubt { q.lot = .waits }
            // Behind those asked for before it.
            queue.append(q)
            orderQueue()
        case "fail":
            fail(first, parts.count > 1 ? parts[1] : "")
            // Why, where the server knows: its end cut it, or its limit is still there.
            if parts.count > 4, let n = items.indices.last, items[n].kind == .error { items[n].stop = parts[2] }
        case "held": takeHeld(parts)
        default: break
        }
    }

    public mutating func fail(_ title: String, _ detail: String) {
        doubtGiven()
        if handing, carryEnded(title, gone: true) { return }
        push(Item(kind: .error, text: title, detail: detail))
        if !woken { asksAs = "" }
        halt()
    }

    mutating func halt() {
        busy = false; rest = true; waiting = false; stopping = false; halted = 0; worked = false; echo = false; carry = .none
    }

    private mutating func stopped(_ text: String) {
        var it = Item(kind: .notice, text: text)
        it.when = halted
        push(it)
    }

    /// The notice of the turn the person stopped, while nothing began after it: that turn can go on
    /// (`Chat.paused_at`).
    public var pausedAt: Int? {
        if busy || archived || hold != nil { return nil }
        for (i, it) in items.enumerated().reversed() where it.kind != .carry {
            if it.kind != .notice { return nil }
            if it.when > 0 { return i }
            if it.detail.isEmpty && it.text.hasPrefix("Stopped") { return nil }
        }
        return nil
    }

    /// When the person stopped its last turn (ns), 0 when there is none to go on with (`Chat.paused`).
    public var paused: Int64 {
        guard whole else { return busy || archived || hold != nil ? 0 : pausedAs }
        return pausedAt.map { items[$0].when } ?? 0
    }

    private mutating func stream(_ kind: Kind, _ text: String) {
        waiting = false
        if let last = items.indices.last, items[last].kind == kind, !items[last].done { items[last].text += text } else { push(Item(kind: kind, text: text)) }
    }

    private mutating func close(_ kind: Kind, _ text: String) {
        waiting = false
        if let last = items.indices.last, items[last].kind == kind, !items[last].done {
            items[last].text = text
            items[last].done = true
        } else { push(Item(kind: kind, text: text, done: true)) }
    }

    private func findTool(_ id: String) -> Int? { items.lastIndex { $0.kind == .tool && $0.callID == id } }

    public mutating func apply(_ e: Event) {
        switch e {
        case let .initialized(model, session):
            self.model = model
            self.session = session
            if !busy && !woke.isEmpty {
                push(Item(kind: .wake, text: woke))
                beginTurn()
            }
        case .thinkStart:
            waiting = false
            push(Item(kind: .thinking))
        case let .thinkDelta(t): stream(.thinking, t)
        case let .thought(t): close(.thinking, t)
        case .textStart:
            waiting = false
            push(Item(kind: .assistant))
        case let .textDelta(t): stream(.assistant, t)
        case let .text(t): close(.assistant, t)
        case let .toolStart(id):
            waiting = false
            push(Item(kind: .tool, callID: id))
        case let .toolInput(json):
            if let last = items.indices.last, items[last].kind == .tool, items[last].detail.isEmpty { items[last].input += json }
        case let .toolUse(id, description, command, at):
            waiting = false
            worked = true
            if let i = findTool(id) {
                items[i].text = description
                items[i].detail = command
                items[i].input = ""
                items[i].at = at
            } else {
                var it = Item(kind: .tool, text: description, detail: command, callID: id)
                it.at = at
                push(it)
            }
        case let .toolTime(id, ms):
            if let i = findTool(id) { items[i].ms = ms }
        case let .ended(summary):
            if !busy { woke = summary }
        case let .toolResult(id, output, failed, at):
            let (exit, text) = toolOutput(output)
            // The first result is the call's: a later one changes nothing of a turn already told.
            if let i = findTool(id), !items[i].done {
                (items[i].output, items[i].tints) = termTinted(text)
                items[i].done = true
                items[i].exit = exit
                items[i].failed = failed && exit == 0 && !stopping
                // How long it ran is the log's to say, never the window's clock.
                if items[i].ms == 0 && items[i].at > 0 && at >= items[i].at { items[i].ms = at - items[i].at }
            }
        case let .context(tokens, window):
            // A failed request tells no size.
            if tokens == 0 { return }
            if window > 0 { meter.window = window }
            if meter.base == 0 {
                meter.base = tokens
                meter.baseAt = items.count
            }
            meter.context = tokens
        case let .compacted(tokens):
            push(Item(kind: .notice, text: "Context compacted by \(agent.title)"))
            if tokens > 0 { meter.context = tokens }
        case let .done(cost, ms, tokens, cached, window, failed, detail, whole):
            // A hand-over is no turn of the chat's (`Chat.apply`).
            if !handing { meter.turns += 1 }
            if cost >= 0 { meter.cost += cost; meter.priced = true }
            meter.ms += ms
            meter.tokens += tokens
            meter.cached += cached
            if window > 0 { meter.window = window }
            if carryEnded(!failed ? "" : failure(detail), whole: whole) {
                if !handing { beforeMs += ms }
                return
            }
            let ms = ms + beforeMs
            beforeMs = 0
            if stopping {
                stopped(ms < 1000 ? "Stopped" : "Stopped after \(duration(ms))")
            } else if failed {
                if let last = items.last, last.kind == .assistant, last.text.trimmingCharacters(in: .whitespacesAndNewlines) == detail.trimmingCharacters(in: .whitespacesAndNewlines) { items.removeLast() }
                // Why it stopped, said plainly, as the server reads it (`Chat.apply`).
                let why = whyStopped(detail)
                var it = Item(kind: .error, text: failure(detail), detail: detail)
                it.stop = why.rawValue
                it.until = stoppedUntil > 0 ? stoppedUntil : refusedUntil
                push(it)
            } else if worked {
                push(Item(kind: .notice, text: "Worked for \(duration(ms))"))
            }
            // A turn the server started keeps the question the person has not answered, unless it asks another.
            let q = endsAsking()
            if !q.isEmpty || !woken { asksAs = q }
            // What waits goes on, but not after a turn that failed: that is the person's to send.
            // One it failed before it began on was not taken in. An agent's alone wakes no chat the person stopped (`goes_past`).
            let unread = failed && rest && queue.contains { $0.lot == .given }
            if unread { for i in queue.indices where queue[i].lot == .given { queue[i].lot = .waits } }
            let goes = !unread && (queue.contains { $0.lot == .given } || ((stopping || !failed) && queue.contains { $0.lot == .waits && (!stopping || halted == 0 || $0.now || saidFrom($0.text) == nil) }))
            halt()
            busy = goes
        case let .limit(status, kind, until, _):
            if status == "rejected" { refused = kind.isEmpty ? "five_hour" : kind; refusedUntil = until }
        case let .cause(code): cause = code
        case let .stopped(status, stop, until): stoppedStatus = status; stoppedStop = stop; stoppedUntil = until
        case .lost:
            session = ""
            if handing, let k = items.lastIndex(where: { $0.kind == .carry }) { items[k].stop = "lost" }
        case let .taken(count): take(count)
        }
    }

    /// Why a failed turn stopped, and the head its alert says it with (`Chat.failure`).
    private func whyStopped(_ detail: String) -> Stop {
        !stoppedStop.isEmpty ? (Stop(rawValue: stoppedStop) ?? .other) : stopOf(agent, detail, stoppedStatus, !refused.isEmpty ? "rejected" : cause)
    }
    private func failure(_ detail: String) -> String {
        let head = stopHead(agent, whyStopped(detail), limitKind(refused, detail))
        return head.isEmpty ? "The turn ended with an error." : head
    }

    /// Moves the `count` oldest messages given into the transcript once the agent took them in (in a log from
    /// before `gave`, the oldest queued).
    public mutating func take(_ count: Int) {
        var n = count
        if echo && n > 0 { echo = false; n -= 1 }
        for _ in 0..<n {
            guard !queue.isEmpty else { return }
            var it = queue.remove(at: queue.firstIndex { $0.lot == .given } ?? 0)
            it.lot = .waits
            it.now = false
            push(it)
            if rest {
                asksAs = ""
                beforeMs = 0
                beginTurn()
            }
            busy = true
            waiting = true
        }
    }

    /// Window side: notes when the newest item, a running tool call, was first seen, for its live
    /// timer. Once it ends, how long it ran is the log's (`Item.ms`).
    public mutating func stamp(_ now: Date) {
        if let last = items.indices.last, items[last].kind == .tool, !items[last].done, items[last].started == nil, !items[last].detail.isEmpty { items[last].started = now }
        if busy { if since == nil { since = now } } else { since = nil }
    }

    /// The last message sent, which Retry sends again, its pictures alone too (`App.retry`).
    public var lastSent: Item? { items.last { $0.kind == .user }.flatMap { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.images.isEmpty ? nil : $0 } }

    /// The `k`-th message from the end the person sent (from 1).
    public func sentBack(_ k: Int) -> String? {
        guard k > 0 else { return nil }
        // Its pictures do not come back with it, so neither do their tags.
        let sent = items.reversed().filter { $0.kind == .user }.map { untagged($0.text, $0.images.count) }.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return k <= sent.count ? sent[k - 1] : nil
    }

    /// The draft that starts a chat where this one left off: it names the Markdown file the server
    /// keeps the chat in, for the model to read what it needs.
    public func handoff(pathThere: String) -> String {
        "Continue from our previous chat, \"\(title)\". Its transcript is saved at \(chatsDir("~", pathThere))/\(id).md: read what you need from it, then go on with the work."
    }
}

/// Where a working directory's chats are kept as Markdown (server/store/memory.blood's `chats_dir`).
public func chatsDir(_ home: String, _ cwd: String) -> String {
    var slug: [UInt8] = []
    for c in cwd.utf8 {
        if (c >= 0x30 && c <= 0x39) || (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) { slug.append(c) } else if c < 0x80 || c >= 0xC0 { slug.append(0x2D) }
    }
    return "\(home)/.final/chats/" + String(decoding: slug, as: UTF8.self)
}
