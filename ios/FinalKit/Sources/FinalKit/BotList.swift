import Foundation

// What the window's bots.blood and view/bots.blood say of a bot and the chats it started, for
// the phone's bot screens.

/// A folder's last name (folder.blood's `folder_name`).
public func folderName(_ path: String) -> String { path.split(separator: "/").last.map(String.init) ?? path }

/// What a new bot says first, before any task (view/bots.blood's `opening`): who it is, where it
/// works, what it does with a task and that it keeps notes, with the instructions typed for them.
/// The app writes it; no turn starts and nothing is sent.
public func botOpening(_ bot: Chat, machine: String, notes: String) -> String {
    let typed = bot.bot.trimmingCharacters(in: .whitespaces)
    let name = typed.isEmpty ? spriteName(bot.seed) : typed
    let kept = notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : ", starting with your instructions"
    return "I'm \(name), working in \(folderName(bot.cwd)) on \(machine). Give me a task; when it calls for it, I can start agents and run things on a schedule. I keep notes in my own folder\(kept)."
}

// MARK: Bots (bots.blood's `bot_state`, server/agent.blood's `kid_state` and `kid_last`)

/// A bot's state at a glance.
public enum BotState: Sendable, Equatable { case new, idle, working, waiting, needsYou, failed }

public extension Chat {
    var isBot: Bool { !bot.isEmpty }

    /// A started chat's state: working, done, failed, stopped, or new.
    var kidState: String {
        if busy { return "working" }
        if count == 0 { return "new" }
        switch endMark {
        case "error": return "failed"
        case "stopped": return "stopped"
        default: return "done"
        }
    }

    /// What it does now (its running command, else the end of what it says) or, once its turn
    /// is over, the start of its last reply or its error; one line.
    var kidLast: String {
        // A row not opened here says how its last turn ended, as its `list` record has it.
        guard whole else { return busy || endedAs == "Finished" ? "" : endedAs }
        for it in items.reversed() {
            if it.kind == .user || it.kind == .wake { break }
            let text = it.kind == .tool ? (it.text.isEmpty ? it.detail : it.text) : it.kind == .assistant || it.kind == .error ? it.text.trimmingCharacters(in: .whitespacesAndNewlines) : ""
            if text.isEmpty { continue }
            let lines = text.components(separatedBy: "\n")
            let line = (busy ? lines.last! : lines.first!).trimmingCharacters(in: .whitespaces)
            return line.count <= 200 ? line : String(line.prefix(200)) + "…"
        }
        return ""
    }
}

/// A bot's state in words, as its row and header say it.
public func botWords(_ st: BotState, _ working: Int) -> String {
    let agents = working == 1 ? "agent" : "agents"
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
        let all = kids(id)
        var out = all.filter(\.busy)
        for unseen in [true, false] { out += all.reversed().filter { !$0.busy && $0.unread == unseen } }
        return out
    }

    /// The chats a bot's row has under it in the list (`App.bot_rows`): what works, what failed
    /// unseen, or what is on screen. One that ended well is the bot's news, held by its agents list.
    func under(_ bot: String) -> [Chat] {
        kids(bot).filter { $0.busy || ($0.unread && $0.endMark == "error") || $0.id == watching }
    }

    /// The agents button's words (`kids_label`): how many work, else how many it has; "" before its first.
    func kidsLabel(_ bot: String) -> String {
        let all = kids(bot)
        let n = all.filter(\.busy).count
        if n > 0 { return "\(n) working" }
        return all.isEmpty ? "" : all.count == 1 ? "1 agent" : "\(all.count) agents"
    }

    /// Whether what bot `id` started is in more than one project (`App.kids_spread`).
    func kidsSpread(_ id: String) -> Bool { Set(kids(id).map(\.home)).count > 1 }

    /// What the agents list says past a chat's title (`kids_list`): where it works (nothing while
    /// every one works in its bot's own first folder) and what it used; its last line goes under.
    func kidDetail(_ k: Chat) -> String {
        let home = kids(k.parent).allSatisfy { $0.cwd == chat(k.parent)?.cwd }
        let place = home ? "" : k.branch.isEmpty ? folderName(k.cwd) : kidsSpread(k.parent) ? "\(folderName(k.home)) · \(k.branch)" : k.branch
        let used = k.meter.tokens > 0 ? count(k.meter.tokens) : ""
        return [place, used].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

public extension Chat {
    /// A bot's folders button (`folders_label`): where its turns run, and how many more.
    var foldersLabel: String { folderName(cwd) + (places.count > 1 ? " +\(places.count - 1)" : "") }
}

// MARK: A bot's folders and schedules, edited (bots.blood's `folders_after`, `bot_folder`)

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
