import Foundation

// A reply comes in a block at a time (chat/motion.blood's `App.notice` and `App.revealed`): a
// block shows once it is whole, and blocks that become whole together come a step apart.

/// How many blocks a reply comes in as: each item of a list, anything else one.
public func revealCount(_ blocks: [Block]) -> Int {
    blocks.reduce(0) { n, b in if case let .list(_, _, items) = b { n + items.count } else { n + 1 } }
}

/// The first `n` of `blocks` as they come in: a list cut to its items that came.
public func revealPrefix(_ blocks: [Block], _ n: Int) -> [Block] {
    var out: [Block] = [], left = n
    for b in blocks where left > 0 {
        if case let .list(ordered, start, items) = b {
            out.append(.list(ordered: ordered, start: start, items: Array(items.prefix(left))))
            left -= min(left, items.count)
        } else {
            out.append(b)
            left -= 1
        }
    }
    return out
}

/// The reply in chat `c` its blocks come in for: its last since the person's last message (`live_reply`).
public func liveReply(_ c: Chat) -> Int? {
    for k in c.items.indices.reversed() {
        if c.items[k].kind == .user { return nil }
        if c.items[k].kind == .assistant { return k }
    }
    return nil
}

/// How many of reply `i`'s `n` blocks are whole: all once it is, else all but the last, which may
/// still be being written (`whole_blocks`).
public func wholeBlocks(_ c: Chat, _ i: Int, _ n: Int) -> Int {
    n == 0 || c.items[i].done || !(c.busy && i + 1 == c.items.count) || earlyCut(c.items[i].text) < c.items[i].text.utf8.count ? n : n - 1
}

/// The text reply `i` of chat `c` is drawn from: while it is written, a long last paragraph only to
/// its last whole sentence (`reply_text`'s `early_cut`).
public func replyText(_ c: Chat, _ i: Int) -> String {
    c.busy && i + 1 == c.items.count ? cutText(c.items[i].text, earlyCut(c.items[i].text)) : c.items[i].text
}

/// How many steps a cascade from `from` blocks shown to `ready` takes: a block a step, `most` at
/// most, the rest coming with the last (`cascade_steps`).
public func cascadeSteps(_ from: Int, _ ready: Int, most: Int) -> Int { ready <= from ? 0 : min(ready - from - 1, most) }

/// How many blocks show at step `k` of a cascade from `from` to `ready`: the first at once.
public func cascade(_ from: Int, _ ready: Int, _ k: Int, most: Int) -> Int {
    k >= cascadeSteps(from, ready, most: most) ? ready : from + k + 1
}

/// What the screen showed of the live reply, as `notice` last saw it (the Mac's `Noticed`), and the
/// cascade under way: struck at `at` (seconds), from `from` blocks, for `steps` steps of `step`.
public struct Reveal: Equatable, Sendable {
    public let step: Double
    public let most: Int
    var chat = "", whole = false, earlier = 0, counted = "", lively = false
    var reply: Int?
    var ready = 0, base = 0, shown = 0, from = 0
    public private(set) var at = 0.0, steps = 0

    public init(step: Double, most: Int) { self.step = step; self.most = most }

    /// The step the cascade is on at `now`, none once it has played.
    func beat(_ now: Double) -> Int? {
        let gone = now - at
        guard gone >= 0, gone < Double(steps) * step else { return nil }
        return min(Int(gone / step + 1e-6), steps)
    }

    /// Looks at chat `c` at `now`: blocks that became whole start a cascade when `lively` (the chat on
    /// screen, followed on its end, the app in front, motion allowed); anything else shows whole at
    /// once, as does what was there as it came into view. True when what shows moved.
    @discardableResult
    public mutating func notice(_ c: Chat, now: Double, lively: Bool) -> Bool {
        let same = chat == c.id && whole == c.whole
        let r = liveReply(c)
        var ready = 0, counted = ""
        if let i = r {
            counted = "\(c.items[i].text.count) \(c.items[i].done) \(c.busy && i + 1 == c.items.count)"
            ready = same && reply == r && self.counted == counted ? self.ready : wholeBlocks(c, i, revealCount(parseMarkdown(replyText(c, i))))
        }
        let kept = same && c.earlier == earlier
        let followed = kept && reply == r
        let live = kept && lively
        let showing = !followed ? 0 : beat(now).map { cascade(from, self.ready, $0, most: most) } ?? self.ready
        let base = !live ? ready : followed ? self.base : 0
        if live && ready > (followed ? self.ready : 0) {
            at = now
            from = showing
            steps = cascadeSteps(showing, ready, most: most)
        }
        let shown = max(beat(now).map { cascade(from, ready, $0, most: most) } ?? ready, base)
        let moved = shown != self.shown
        (chat, whole, earlier, reply, self.counted, self.lively) = (c.id, c.whole, c.earlier, r, counted, live)
        (self.ready, self.base, self.shown) = (ready, base, shown)
        return moved
    }

    /// How many of reply `i`'s `n` blocks show at `now`, and the first of them that fades in: a
    /// reply not followed shows its whole blocks, none fading. A view may draw before it notices:
    /// a new reply of the chat it follows shows nothing until then, so it never shows whole first.
    public func revealed(_ c: Chat, _ i: Int, _ n: Int, now: Double) -> (shown: Int, fresh: Int) {
        let whole = wholeBlocks(c, i, n)
        guard chat == c.id, reply == i else { return lively && chat == c.id && self.whole == c.whole && earlier == c.earlier ? (0, 0) : (whole, n) }
        let ready = min(self.ready, whole)
        let shown = beat(now).map { cascade(from, ready, $0, most: most) } ?? ready
        return (min(max(shown, base), whole), base)
    }
}
