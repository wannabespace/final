import Foundation

// Final's own compaction as the phone reads it (server/chats/compaction.blood): the `cut`, `wake … handover`,
// `carried` and `uncut` records, and the row they are.

/// Where a compaction stands (`Carry`).
enum Carry: Sendable, Equatable { case none, cutting, cut, handing, closing, handed }

/// The most bytes of a hand-over a new session is given.
private let handoverMost = 40000

/// The context a chat whose model holds `window` tokens is compacted at (`compact_line`).
func compactLine(_ window: Int) -> Int { min(400_000, (window == 0 ? 200_000 : window) * 3 / 4) }

extension Item {
    /// Whether it begins a turn: the person's message, one the server began, or a hand-over (`Item.opens`).
    public var opens: Bool { kind == .user || kind == .wake || (kind == .carry && mid) }

    /// Whether it is a compaction: its row, or the notice of one that failed (`Item.compacts`).
    public var compacts: Bool { kind == .carry || (kind == .notice && failed) }

    /// About how many tokens the new session was given of the old one (`Item.given`).
    var given: Int { (exit + (detail.isEmpty ? min(text.utf8.count, handoverMost) : 0)) / 4 }

    /// What a compaction's row says (`carry_words`).
    public var carryWords: String {
        if !done { return "Compacting…" }
        return (callID == "moved" || callID == "foreign" ? "New session" : "Compacted") + (at > 0 ? " · \(count(at)) to about \(count(given)) tokens" : " · about \(count(given)) tokens kept")
            + (text.isEmpty || !detail.isEmpty ? " · no hand-over" : "")
    }
}

extension Chat {
    /// Whether the hand-over turn runs, or just ended (`Chat.handing`).
    public var handing: Bool { carry == .handing || carry == .closing || carry == .handed }

    /// Takes the end of a turn Final cut, or of the hand-over turn (`Chat.carry_ended`): true for such
    /// a turn, whose end says nothing.
    mutating func carryEnded(_ why: String, gone: Bool = false, whole: Bool = false) -> Bool {
        if handing {
            if let k = items.lastIndex(where: { $0.kind == .carry }) { items[k].detail = stopping ? "Stopped" : items[k].stop == "lost" ? "The session could not be loaded." : why }
            waiting = false
            carry = .handed
            return true
        }
        if carry != .cutting || stopping { return false }
        // It came to its own end before the interrupt did.
        if whole, items.last?.kind == .assistant { carry = .none; return false }
        halt()
        busy = true
        carry = .cut
        return true
    }

    /// Takes an `uncut` record (`Chat.take_uncut`): the hand-over failed and the chat stays in its session,
    /// which a notice says in the row's place.
    mutating func takeUncut(_ then: String) {
        guard handing, let k = items.lastIndex(where: { $0.kind == .carry }) else { return }
        let why = items[k].detail
        let kept = items[(k + 1)...].filter { $0.kind != .assistant && $0.kind != .thinking }
        items.removeSubrange(k...)
        items += kept
        var said = Item(kind: .notice, text: "Not compacted: \(why)")
        said.failed = true
        push(said)
        halt()
        busy = then == "next"
        waiting = busy
    }

    /// Whether its last turn was refused because its context is full, or its session was not taken up: Final cuts its session and the turn
    /// goes on, unless nothing is left to leave out, so its end is news only once it stays.
    public var full: Bool { !busy && items.last?.kind == .error && [Stop.full.rawValue, Stop.foreign.rawValue].contains(items.last?.stop) }

    /// Takes a `carried` record (`Chat.take_carried`): the row keeps the hand-over, and a new session begins.
    mutating func takeCarried(_ p: [String]) {
        guard p.count >= 7 else { return }
        var row = Item(kind: .carry)
        var kept: [Item] = []
        var said: [String] = []
        if handing, let k = items.lastIndex(where: { $0.kind == .carry }) {
            row = items[k]
            for it in items[(k + 1)...] {
                let t = it.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if it.kind == .assistant, !t.isEmpty { said.append(t) }
                if it.kind != .assistant, it.kind != .thinking { kept.append(it) }
            }
            items.removeSubrange(k...)
        } else if p[0] == "full" || p[0] == "foreign", let last = items.last, last.kind == .error {
            row.detail = last.detail
            items.removeLast()
        }
        // Where it moves, asked for before its hand-over.
        let after = row.input
        row.input = ""
        row.text = said.joined(separator: "\n\n")
        row.callID = p[0]
        row.at = Int(p[1]) ?? 0
        row.exit = Int(p[4]) ?? 0
        row.done = true
        if row.mid { items.append(row) } else { push(row) }
        items += kept
        doubtGiven()
        halt()
        session = ""
        meter.context = 0; meter.base = 0; meter.baseAt = 0
        busy = p[3] == "go" || p[3] == "next"
        waiting = busy
        for l in after.split(separator: "\n") { apply(record: String(l)) }
    }
}
