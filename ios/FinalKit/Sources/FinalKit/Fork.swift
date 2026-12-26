import Foundation

// A fork (fork.blood): a new chat in the same place and on the same model that goes on from a
// point of another, its origin, the person's to send. From any point it reads the origin's
// transcript up to there, which its draft names; from the chat's end, on an agent that forks a
// session, it starts on a copy of the origin's agent session with an empty draft. Nothing reaches
// the model that the person does not send.

/// How many characters of a reply or a message a fork's hand-over quotes (`FORK_QUOTE`).
public let forkQuote = 60

/// Where a fork comes from: the chat, its title then and how it goes on from it ("transcript" or
/// "session"), the fields of its `origin` record. One not sent yet is kept beside its draft.
public struct Origin: Codable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var kind: String
    public init(id: String, title: String, kind: String) { self.id = id; self.title = title; self.kind = kind }
    /// What its first line says (`Chat.origin_words`).
    public var words: String { "Forked from \(title) · \(originHow(kind))" }
}

/// How a fork goes on from its origin, in words (`Chat.origin_how`).
public func originHow(_ kind: String) -> String { kind == "session" ? "keeps its context" : "reads its transcript" }

extension Agent {
    /// Whether the agent starts a session on a copy of another's (`Agent.forks` in server/rpc.blood):
    /// Claude Code, Codex and Antigravity; Grok's `initialize` advertises no fork.
    public var forks: Bool { self != .grok }
}

/// The text as it reads, its Markdown's marks left out (`plain_text`).
func readsAs(_ text: String) -> String {
    func block(_ b: Block) -> String {
        switch b {
        case let .heading(_, s), let .paragraph(s): return unmark(s)
        case let .code(_, t): return t
        case let .quote(bs): return bs.map(block).joined(separator: "\n\n")
        case let .list(_, _, items): return items.map { "• " + $0.blocks.map(block).joined(separator: " ") }.joined(separator: "\n\n")
        case let .table(header, _, rows): return ([header] + rows).map { $0.map(unmark).joined(separator: "\t") }.joined(separator: "\n")
        case .rule: return ""
        case let .image(pics): return pics.map(\.alt).joined(separator: " ")
        }
    }
    return parseMarkdown(text).map(block).joined(separator: "\n\n")
}

/// The first words of `text` as it reads, at most `most` bytes, cut on a word (`first_words`).
public func firstWords(_ text: String, _ most: Int) -> String {
    let words = readsAs(text).split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).map(String.init)
    let flat = words.joined(separator: " ")
    if flat.utf8.count <= most { return flat }
    var cut = ""
    for w in words {
        if cut.utf8.count + 1 + w.utf8.count > most { break }
        if !cut.isEmpty { cut += " " }
        cut += w
    }
    if !cut.isEmpty { return cut }
    var out = ""
    for ch in flat {
        if out.utf8.count + String(ch).utf8.count > most { break }
        out.append(ch)
    }
    return out
}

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

    /// The draft of a fork from after reply `at` (`Chat.fork_handoff`).
    public func forkHandoff(at: Int, pathThere: String) -> String {
        let begins = at < items.count ? firstWords(items[at].text, forkQuote) : ""
        return "Continue from our previous chat, \"\(title)\", as it stood after the reply that begins \"\(begins)\". Its transcript is saved at \(chatsDir("~", pathThere))/\(id).md: read it up to there, leave out what came after, then go on from that point."
    }

    /// The draft of a fork from just before the person's message `at`, then the message itself (`Chat.edit_handoff`).
    public func editHandoff(at: Int, pathThere: String) -> String {
        let text = at < items.count ? asRead(items[at].text) : ""
        return "Continue from our previous chat, \"\(title)\", as it stood just before my message that begins \"\(firstWords(text, forkQuote))\". Its transcript is saved at \(chatsDir("~", pathThere))/\(id).md: read it up to there, leave out what came after, then go on from that point.\n\n\(text)"
    }

    /// Whether a fork from its end can start on a copy of its agent session: idle, on an agent
    /// that forks one. Its server knows whether there is a session, and says so in the record.
    public var sessionForks: Bool { !busy && Agent.of(pick.isEmpty ? model : pick).forks }

    /// A fork from reply `at` (nil: its last): its origin and its draft, empty for a session fork,
    /// which one from the chat's last reply is where it can be (`App.fork`). Nil where it cannot.
    public func fork(at: Int?, pathThere: String, gone: Bool = false) -> (Origin, String)? {
        guard let point = at ?? lastReply, forksAt(point) else { return nil }
        if point == lastReply && sessionForks && !gone { return (Origin(id: id, title: title, kind: "session"), "") }
        return (Origin(id: id, title: title, kind: "transcript"), forkHandoff(at: point, pathThere: pathThere))
    }

    /// Edit in New Chat: a fork from just before the person's message `at` (`App.edit_fork`).
    public func editFork(at: Int, pathThere: String) -> (Origin, String)? {
        guard at >= 0, at < items.count, items[at].kind == .user, !items[at].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return (Origin(id: id, title: title, kind: "transcript"), editHandoff(at: at, pathThere: pathThere))
    }

    /// Where this chat came from, when it is a fork.
    public var forkedFrom: Origin? { origin.isEmpty ? nil : Origin(id: origin, title: originTitle, kind: originKind) }
}
