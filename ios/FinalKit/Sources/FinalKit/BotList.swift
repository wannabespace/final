import Foundation

// What the window's bots/bots.blood and bots/bots_view.blood say of a bot and the chats it started, for
// the phone's bot screens.

/// A folder's last name (worktrees/folder_scripts.blood's `folder_name`).
public func folderName(_ path: String) -> String { path.split(separator: "/").last.map(String.init) ?? path }

/// What a new bot says first, before any task (bots/bots_view.blood's `opening`): who it is, where it
/// works, what it does with a task and that it keeps notes in its own folder. The app writes it;
/// no turn starts and nothing is sent.
public func botOpening(_ bot: Chat, machine: String) -> String {
    let typed = bot.bot.trimmingCharacters(in: .whitespaces)
    let name = typed.isEmpty ? spriteName(bot.seed) : typed
    return "I'm \(name), working in \(folderName(bot.cwd)) on \(machine). Give me a task; when it calls for it, I can start subagents and run things on a schedule. I keep notes in my own folder."
}

// MARK: Bots (bots/bots.blood's `bot_state`, cli/commands.blood's `kid_state` and `kid_last`)

/// A bot's state at a glance.
public enum BotState: Sendable, Equatable { case new, idle, working, waiting, needsYou, failed }

public extension Chat {
    var isBot: Bool { !bot.isEmpty }

    /// A started chat's state: working, waiting for a limit, asking, done, failed, stopped, or new.
    var kidState: String {
        if busy { return "working" }
        if hold != nil { return "waiting for a limit" }
        if count == 0 { return "new" }
        switch endMark {
        case "error": return "failed"
        case "stopped": return "stopped"
        default: return asksAs.isEmpty ? "done" : "asking"
        }
    }

    /// What a row of a subagent says it does (`kid_now`).
    var kidNow: String {
        switch kidState {
        case "asking": return "Asks: " + (asksAs.split(separator: "\n").first.map(String.init) ?? "")
        case "waiting for a limit": return "Waiting for a limit"
        default: return kidLast
        }
    }

    /// Subagent `id`, titled `title`, started now: one notice holds every one started since the turn began (`Chat.spawned`).
    internal mutating func spawned(_ id: String, _ title: String) {
        for i in items.indices.reversed() {
            if items[i].opens { break }
            guard items[i].kind == .notice, items[i].detail == "spawn" else { continue }
            items[i].callID += " " + id
            items[i].text += ", " + title
            return
        }
        push(Item(kind: .notice, text: "Started: " + title, detail: "spawn", callID: id))
    }

    /// What it does now (its running command, else the end of what it says) or, once its turn
    /// is over, the start of its last reply or its error; one line.
    var kidLast: String {
        // A row not opened here says how its last turn ended, as its `list` record has it.
        guard whole else { return !nowAs.isEmpty ? nowAs : busy || endedAs == "Finished" ? "" : endedAs }
        for it in items.reversed() {
            if it.opens { break }
            let text = it.kind == .tool ? (it.text.isEmpty ? commandLabel(it.detail) : it.text) : it.kind == .assistant || it.kind == .error ? it.text.trimmingCharacters(in: .whitespacesAndNewlines) : ""
            if text.isEmpty { continue }
            let lines = text.components(separatedBy: "\n")
            let line = (busy ? lines.last! : lines.first!).trimmingCharacters(in: .whitespaces)
            return line.count <= 200 ? line : String(line.prefix(200)) + "…"
        }
        return ""
    }
}

extension Chat {
    /// Whether a subagent needs the person though it asks nothing (`App.stuck_kid`).
    var stuckKid: Bool { !archived && hold != nil || unread && endMark == "error" }
}

/// Which bots' subagents are open in the lists, by the bots' ids, as the Mac keeps them after `open=`: none until
/// the person opens them.
public func unfolded(_ text: String, _ bot: String) -> Bool { text.split(separator: ",").contains { $0 == bot } }

/// `text` with bot `bot` opened, or shut if it was open.
public func folding(_ text: String, _ bot: String) -> String {
    let ids = text.split(separator: ",").map(String.init)
    return (ids.contains(bot) ? ids.filter { $0 != bot } : ids + [bot]).joined(separator: ",")
}

/// A bot's state in words, as its row and header say it.
public func botWords(_ st: BotState, _ working: Int) -> String {
    let agents = working == 1 ? "subagent" : "subagents"
    switch st {
    case .new: return "New"
    case .working: return working > 0 ? "Working · \(working) \(agents)" : "Working"
    case .waiting: return "Waiting on \(working) \(agents)"
    case .needsYou: return "Needs you"
    case .failed: return "Failed"
    case .idle: return "Idle"
    }
}

public extension Project {
    /// What bot `id` started, as its agents list has it (`App.kids_now`): the chats at work in the
    /// order they started, then those that ended unseen, then the rest, each run newest first.
    func kidsNow(_ id: String) -> [Chat] {
        ranked(kids(id))
    }

    /// The subagents notice `it` says were started there that this device has, in the same order (`App.kids_from`).
    func kidsFrom(_ it: Item) -> [Chat] { ranked(it.callID.split(separator: " ").compactMap { chat(String($0)) }) }

    /// How `kids` stand together, whether all ended, and then how long they took (`kids_sum`, `kids_block`).
    func kidsSum(_ kids: [Chat]) -> (words: String, ended: Bool) {
        let states = kids.map(\.kidState)
        var out = ["working", "waiting for a limit", "asking", "done", "failed", "stopped", "new"].compactMap { w in
            let n = states.filter { $0 == w }.count
            return n > 0 ? "\(n) \(w)" : nil
        }
        let ended = !states.contains { ["working", "waiting for a limit", "asking"].contains($0) }
        if ended, let a = kids.compactMap(\.started).min(), let b = kids.compactMap(\.active).max(), b.timeIntervalSince(a) >= 1 { out.append(duration(Int(b.timeIntervalSince(a) * 1000))) }
        return (out.joined(separator: ", "), ended)
    }

    private func ranked(_ all: [Chat]) -> [Chat] {
        var out = all.filter(\.busy)
        for unseen in [true, false] { out += all.reversed().filter { !$0.busy && $0.unread == unseen } }
        return out
    }

    /// The chats a bot's row has under it in the list once it is open (`App.under`): what works, what waits for
    /// its limit or an answer the bot left to the person, what failed unseen, or what is on screen. One that
    /// ended well is the bot's news, held by its agents list.
    func under(_ bot: String) -> [Chat] {
        let asks = chat(bot).flatMap(kidWaiting)?.id
        return kids(bot).filter { $0.busy || $0.stuckKid || $0.id == asks || $0.id == watching }
    }

    /// What a bot's row says for the subagents shut under it that need the person (`App.shut_news`):
    /// "1 waiting for a limit, 2 failed", "" for none; and whether one failed.
    func carried(_ bot: String) -> (words: String, failed: Bool) {
        let stuck = kids(bot).filter(\.stuckKid)
        let held = stuck.filter { $0.hold != nil }.count, failed = stuck.count - held
        return ([held > 0 ? "\(held) waiting for a limit" : "", failed > 0 ? "\(failed) failed" : ""].filter { !$0.isEmpty }.joined(separator: ", "), failed > 0)
    }

    /// The agents button's words (`kids_label`): how many work, else how many it has; "" before its first.
    func kidsLabel(_ bot: String) -> String {
        let all = kids(bot)
        let n = all.filter(\.busy).count
        if n > 0 { return "\(n) working" }
        return all.isEmpty ? "" : all.count == 1 ? "1 subagent" : "\(all.count) subagents"
    }

    /// Whether what bot `id` started is in more than one project (`App.kids_spread`).
    func kidsSpread(_ id: String) -> Bool { Set(kids(id).map(\.home)).count > 1 }

    /// The machine chat `c` runs on, as it is called (`far_name`).
    func machineName(_ c: Chat) -> String { c.far ? Remote(address: c.cwd)?.name ?? machine.name : machine.name }

    /// The machine that holds chat `c`'s files: this one, or for a subagent on another that one, by this phone's own
    /// link while it has one, else through this one (`final --through`), whose server reaches it.
    func holder(_ c: Chat) -> Machine {
        guard c.far, let at = Remote(address: c.cwd)?.machine, at.address != machine.id else { return machine }
        if let m = linkedTo?(at.address) { return m }
        if let m = beyond[at.address] { return m }
        let m = Machine(remote: at, provider: .ssh, door: machine)
        beyond[at.address] = m
        return m
    }

    /// The machine subagent `k` is on when it is not its agent's (`kid_cell`'s `on`), else "".
    func kidOn(_ k: Chat) -> String {
        func at(_ c: Chat?) -> String { c.flatMap { $0.far ? Remote(address: $0.cwd)?.machine.address : nil } ?? "" }
        return at(k) == at(chat(k.parent)) ? "" : machineName(k)
    }

    /// What the agents list says past a chat's title (`kids_list`): its machine when another, where it works (nothing while
    /// every one works in its bot's own first folder) and what it used; its last line goes under.
    func kidDetail(_ k: Chat) -> String {
        let home = kids(k.parent).allSatisfy { $0.cwd == chat(k.parent)?.cwd }
        let place = home ? "" : k.branch.isEmpty ? folderName(k.cwd) : kidsSpread(k.parent) ? "\(folderName(k.home)) · \(k.branch)" : k.branch
        let used = k.meter.tokens > 0 ? count(k.meter.tokens) : ""
        return [kidOn(k), place, used].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

public extension Chat {
    /// A bot's folders button (`folders_label`): where its turns run, and how many more.
    var foldersLabel: String { folderName(cwd) + (places.count > 1 ? " +\(places.count - 1)" : "") }
}

// MARK: A bot's folders and schedules, edited (bots/bots.blood's `folders_after`, `bot_folder`)

/// What a change to a bot's folders does (`FolderOp`).
public enum FolderOp: Sendable { case first, add, remove }

/// The most folders a bot has (`FOLDERS_MAX`).
public let foldersMax = 8

extension Chat {
    /// Its folders once `op` is done to `path`, the first first, or nil when it cannot be: the
    /// first made first again, a folder it has added or past the most, the last one removed
    /// (`App.folders_after`). All are on its own machine: the phone adds only that machine's.
    public func folders(after op: FolderOp, _ path: String) -> [String]? {
        var list = places
        let at = list.firstIndex(of: path)
        switch op {
        case .first:
            guard let i = at, i > 0 else { return nil }
            list.remove(at: i)
            list.insert(path, at: 0)
        case .add:
            guard at == nil, list.count < foldersMax else { return nil }
            list.append(path)
        case .remove:
            guard let i = at, list.count > 1 else { return nil }
            list.remove(at: i)
        }
        return list
    }

    /// Whether its first folder may change now: not while it works, once it is made (`folder_rows`'s `still`).
    public var mayMove: Bool { !busy || blank }
}

extension Project {
    /// Does `op` to `path` in bot `id`'s folders (`App.bot_folder`): a new bot's are its own
    /// until it is made; a started one's go whole to its server (`folders <id> <paths…>`), which
    /// moves it when the first changes (a fresh session) and not while it works.
    public func botFolder(_ id: String, _ op: FolderOp, _ path: String) {
        guard let i = chats.firstIndex(where: { $0.id == id }), chats[i].isBot,
              let list = chats[i].folders(after: op, path) else { return }
        if chats[i].blank {
            chats[i].cwd = list[0]
            chats[i].folders = Array(list.dropFirst())
            return
        }
        if list[0] != chats[i].cwd && chats[i].busy { return }
        say(records("folders\t\(id)", list))
    }

    /// Removes bot `id`'s schedule `n` (0 the first), as its list's button does; the server
    /// answers `scheduled`, or `refused` and why (`Msg.Unschedule`).
    public func unschedule(_ id: String, _ n: Int) {
        guard let c = chat(id), c.isBot, n >= 0, n < c.schedules.count else { return }
        refused[id] = nil
        say("unschedule\t\(id)\t\(n + 1)")
    }
}
