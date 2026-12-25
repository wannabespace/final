import Foundation

/// The chat list's grouping, order and what its rows show, as `~/.final/list` keeps them:
/// "date active show=model,time,place" (`App.arrangement` and `App.arrange` in chat_list.blood).
public struct Arrangement: Equatable, Sendable {
    /// By the day chats fall on, their model, where they work (`App.where_from`), or not at all (`GroupBy`).
    public enum Group: String, Sendable, CaseIterable { case date, model, place, none }
    public var group: Group = .date
    /// Newest first by when each started, else by when each was last active (`SortBy`).
    public var created = false
    public var showModel = true
    public var showTime = true
    public var showPlace = true

    public init() {}

    /// Takes what `text` wrote; a word it does not know leaves that choice as it is (`App.arrange`).
    public init(_ text: String) {
        for w in text.split(separator: " ").map(String.init) {
            if let g = Group(rawValue: w) { group = g }
            if w == "active" { created = false }
            if w == "created" { created = true }
            if w.hasPrefix("show=") {
                let parts = w.dropFirst(5).split(separator: ",").map(String.init)
                showModel = parts.contains("model")
                showTime = parts.contains("time")
                showPlace = parts.contains("place")
            }
        }
    }

    /// `App.arrangement`, without the Chats section's fold, which the phone has not.
    public var text: String {
        var shown: [String] = []
        if showModel { shown.append("model") }
        if showTime { shown.append("time") }
        if showPlace { shown.append("place") }
        return "\(group.rawValue) \(created ? "created" : "active") show=" + shown.joined(separator: ",")
    }
}

extension Chat {
    /// When it counts as last active, or for a chat not started yet, now (`Chat.touched`).
    public func touched(_ now: Date) -> Date { active ?? now }
    /// When it started: its first message, else as `touched` (`Chat.begun`).
    public func begun(_ now: Date) -> Date { started ?? touched(now) }
    /// The folder it started in on its machine, as the list tells starts apart (`start_of`): a
    /// worktree counts with its repository.
    public var start: String { machine + "\u{0}" + home }
}

/// Whether `chats` started in more than one folder, so each row says where it is from
/// (`App.many_starts`).
public func manyStarts(_ chats: [Chat]) -> Bool {
    var first: String?
    for c in chats where !c.archived && !c.blank {
        if first == nil { first = c.start } else if c.start != first { return true }
    }
    return false
}

/// Whether `chats` are on more than one machine, so each row also names its machine.
public func manyMachines(_ chats: [Chat]) -> Bool { Set(chats.map(\.machine)).count > 1 }

/// Where a chat is from, as its row and its group by place say it (`App.where_from`): its
/// worktree's branch, else its folder's name; before it its machine's name when `machine` is given.
public func whereFrom(_ c: Chat, machine: String?) -> String {
    let w = c.branch.isEmpty ? (c.cwd as NSString).lastPathComponent : c.branch
    return machine.map { $0 + " · " + w } ?? w
}

/// What a row's second line says of where its chat is from (`row_meta`): nothing unless the
/// arrangement shows it; a worktree's branch, or every chat's folder once the list holds chats of
/// more than one start (`many`).
/// A chat whose worktree is gone says Removed (`gone`, `App.folder_gone`).
public func rowPlace(_ c: Chat, _ a: Arrangement, many: Bool, machine: String?, gone: Bool = false) -> String {
    guard a.showPlace else { return "" }
    if gone { return "Removed" }
    guard !c.branch.isEmpty || many else { return "" }
    return whereFrom(c, machine: machine)
}

/// Chats in the list's order, newest first: by when each started for Created, else by when each
/// was last active; ties by the order they were made in, the last made first (`App.sorted`).
public func sorted(_ chats: [Chat], _ a: Arrangement, now: Date = Date()) -> [Chat] {
    let down = Array(chats.reversed())
    let key = { (c: Chat) in a.created ? c.begun(now) : c.touched(now) }
    return down.enumerated().sorted { l, r in
        let x = key(l.element), y = key(r.element)
        return x != y ? x > y : l.offset < r.offset
    }.map(\.element)
}

/// The list as it shows: its chats in order under the labels of their groups, a label where its
/// first chat falls, so a group is never split (`App.shelves`, `App.shelf_of`). `model` names a
/// chat's model, `place` where it is from.
public func shelves(_ chats: [Chat], _ a: Arrangement, model: (Chat) -> String, place: (Chat) -> String, now: Date = Date()) -> [(String, [Chat])] {
    let order = sorted(chats, a, now: now)
    if a.group == .none { return order.isEmpty ? [] : [("", order)] }
    var out: [(String, [Chat])] = []
    for c in order {
        let label: String
        switch a.group {
        case .model: let m = model(c); label = m.isEmpty ? "Default model" : m
        case .place: label = place(c)
        default: label = dayGroup(a.created ? c.begun(now) : c.touched(now), now: now)
        }
        if let k = out.firstIndex(where: { $0.0 == label }) { out[k].1.append(c) } else { out.append((label, [c])) }
    }
    return out
}
