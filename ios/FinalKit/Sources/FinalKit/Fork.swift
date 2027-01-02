import Foundation

// A fork (chat/fork.blood): a copy of a chat up to one of its points, in the same place and on the same
// model, opened at once with its transcript; its server makes it (server/chats/fork.blood). Nothing reaches
// the model that the person does not send.

/// Where a fork comes from: the chat, its title then and how it goes on from it ("transcript" or
/// "session"), the fields of its `origin` record.
public struct Origin: Codable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var kind: String
    public init(id: String, title: String, kind: String, kid: Bool = false) { self.id = id; self.title = title; self.kind = kind; self.kid = kid }
    /// What its first line says (`Chat.origin_words`).
    public var words: String { "\(from) · \(originHow(kind))" }
    /// A subagent's origin is the one it goes on from on another CLI (`Chat.origin_from`).
    public var kid = false
    public var from: String { "\(kid ? "Goes on" : "Forked") from \(title)" }
}

/// How a fork goes on from its origin, in words (`Chat.origin_how`).
public func originHow(_ kind: String) -> String { kind == "session" ? "keeps its context" : "reads its transcript" }

extension Chat {
    /// The index of `item` in what the chat holds.
    public func index(of item: Item) -> Int? {
        if let first = items.first, case let k = item.id - first.id, k >= 0, k < items.count, items[k].id == item.id { return k }
        return items.firstIndex { $0.id == item.id }
    }

    /// The chat's last whole reply, the point a fork from its end goes on from (`Chat.last_reply`).
    public var lastReply: Int? {
        var k = items.count
        while k > 0 {
            k -= 1
            let it = items[k]
            if it.kind == .assistant && !it.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !(busy && k + 1 == items.count) { return k }
        }
        return nil
    }

    /// Whether reply `at` can be forked from: whole, and not of the turn still running (`Chat.forks_at`).
    public func forksAt(_ at: Int) -> Bool {
        guard at >= 0, at < items.count, items[at].kind == .assistant, !items[at].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        return !(busy && !items[(at + 1)...].contains { $0.kind == .user })
    }

    /// How many messages (the person's, or a turn the server began) it holds from item `from` on (`Chat.messages_from`).
    func messages(from: Int) -> Int { items[from...].filter { $0.opens }.count }

    /// A fork from reply `at` (nil: its last): how many of its last messages the copy leaves out
    /// (`App.fork`). Nil where it cannot fork.
    public func fork(at: Int? = nil) -> Int? {
        guard let point = at ?? lastReply, forksAt(point) else { return nil }
        return messages(from: point + 1)
    }

    /// Edit in New Chat: a copy up to just before the person's message `at`, that message its draft
    /// (`App.edit_fork`); no copy (nil) before the first one, where there is nothing to copy.
    public func editFork(at: Int) -> (after: Int?, text: String)? {
        guard at >= 0, at < items.count, items[at].kind == .user, !items[at].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let first = earlier == 0 && !items[..<at].contains { $0.kind == .assistant }
        return (first ? nil : messages(from: at), untagged(items[at].text, items[at].images.count))
    }

    /// Where this chat came from, when it is a fork.
    public var forkedFrom: Origin? { origin.isEmpty ? nil : Origin(id: origin, title: originTitle, kind: originKind, kid: !parent.isEmpty) }
}
