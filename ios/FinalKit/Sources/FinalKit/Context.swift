import Foundation

/// One part of what fills the context: what it is and its tokens.
public struct Share: Equatable, Sendable, Identifiable {
    public var label: String
    public var tokens: Int
    public var id: String { label }
}

/// The parts of the context an item falls in (meter.blood's `PARTS`).
public let contextParts = ["Your messages", "Replies and thinking", "Commands and their output"]

/// A rough token count: four bytes a token, about 1.6K an image.
public func estimate(_ text: String, _ images: Int) -> Int { (text.utf8.count + 3) / 4 + images * 1600 }

extension Item {
    var weights: [Int] {
        var w = [0, 0, 0]
        switch kind {
        case .user: w[0] = estimate(text, images.count)
        case .assistant, .thinking: w[1] = estimate(text, 0)
        case .tool: w[2] = estimate(detail.isEmpty ? input : detail, 0) + estimate(text, 0) + estimate(output, 0)
        default: break
        }
        return w
    }
}

extension Chat {
    /// Where the context it holds began, and what that was given of the one before (`Item.given`).
    private var sessionFrom: Int { items.lastIndex { $0.kind == .carry && $0.done }.map { $0 + 1 } ?? 0 }
    private var carriedOver: Int { sessionFrom > 0 ? items[sessionFrom - 1].given : 0 }

    private var scale: (fixed: Int, rest: Int, total: Int) {
        var first = carriedOver, total = carriedOver
        for (k, it) in items.enumerated() where k >= sessionFrom {
            let n = it.weights.reduce(0, +)
            total += n
            if k < meter.baseAt { first += n }
        }
        let fixed = min(meter.context, meter.base > first ? meter.base - first : 0)
        return (fixed, meter.context - fixed, total)
    }

    /// What fills the context, a few parts adding up to it, largest first (a tie keeps
    /// `contextParts`' order, the built-in instructions last); none before it is known.
    public var contextShares: [Share] {
        guard meter.context > 0 else { return [] }
        let (fixed, rest, total) = scale
        var sums = [0, 0, 0]
        for it in items[sessionFrom...] { for (p, w) in it.weights.enumerated() { sums[p] += w } }
        var parts: [Share] = []
        var given = 0
        for p in 0..<3 where sums[p] > 0 && total > 0 {
            let n = sums[p] * rest / total
            given += n
            parts.append(Share(label: contextParts[p], tokens: n))
        }
        if carriedOver > 0 {
            let n = carriedOver * rest / total
            given += n
            parts.append(Share(label: "Carried over", tokens: n))
        }
        if !parts.isEmpty { parts[parts.count - 1].tokens += rest - given }
        parts.append(Share(label: "Built-in instructions", tokens: fixed))
        // Largest first: the first of the largest left each time, so a tie keeps its order.
        var left = parts.filter { $0.tokens > 0 }
        var out: [Share] = []
        while !left.isEmpty {
            var best = 0
            for i in left.indices where left[i].tokens > left[best].tokens { best = i }
            out.append(left.remove(at: best))
        }
        return out
    }
}

/// What `part` is of `whole` in words, as honest as an estimate is (meter.blood's `share_words`).
public func shareWords(_ part: Int, _ whole: Int) -> String {
    guard whole > 0 else { return "" }
    let p = part * 100 / whole
    return p >= 85 ? "nearly all" : p >= 71 ? "about three quarters" : p >= 59 ? "about two thirds" : p >= 42 ? "about half" : p >= 30 ? "about a third" : p >= 18 ? "about a quarter" : p >= 8 ? "about a tenth" : "very little"
}

extension Meter {
    /// What the meter's sheet leads with: how full the context is in words, or with no window
    /// its size (meter.blood's `Meter.says`).
    public var says: String {
        guard window > 0 else { return "\(count(context)) tokens so far" }
        let p = context * 100 / window
        return p >= 100 ? "Full" : p >= 95 ? "Nearly full" : p >= 80 ? "Getting full" : p >= 50 ? "Over half full" : "Plenty of room"
    }

    /// The percent of the window, "100%" past it, "" with none (view/composer.blood's `meter_head`).
    public var percent: String {
        guard window > 0, context > 0 else { return "" }
        return context >= window ? "100%" : FinalKit.share(context, window)
    }

    /// The one sentence under the gauge: the size against what `who` can hold at once and, from
    /// 80%, what to do on a line of its own, or that a bot's is compacted by itself; with no window, that it cannot tell (`room_note`).
    public func roomNote(who: String, bot: Bool) -> String {
        guard window > 0 else { return "\(who) does not say how much it can hold, so Final cannot tell how full this is." }
        let act = "Continue in a new chat"
        let p = context * 100 / window
        let size = "\(count(context)) of the \(count(window)) tokens \(who) can hold at once."
        if bot && p >= 80 { return "\(size)\nIt is compacted by itself." }
        if p >= 100 { return "\(who) cannot take in more here.\n\(act) to go on." }
        return p >= 95 ? "\(size)\n\(act) before a turn fails." : p >= 80 ? "\(size)\n\(act) soon." : size
    }

    /// What a screen reader hears for the closed meter: the sentence and the percent, then the
    /// totals, none while a turn works (`meter_said`).
    public func said(busy: Bool) -> String {
        let head = window > 0 ? "\(says), \(percent) full." : "\(says)."
        let rest = busy || turns == 0 ? "" : totals.replacingOccurrences(of: " · ", with: ", ")
        return rest.isEmpty ? head : "\(head) \(rest)"
    }
}

/// The sheet's "So far", a line each: what was spent and for how long, then the tokens in all
/// with the cached share; a bot (`name`) whose subagents used any (`kids`), the two together,
/// then its own and theirs apart; none before a turn has ended (`App.spent`).
public func spentLines(_ own: Meter, kids: Meter, name: String) -> [String] {
    let all = own.plus(kids)
    guard all.turns > 0, all.tokens > 0 else { return [] }
    let work = "\(duration(all.ms)) of work"
    let first = all.priced ? "\(money(all.cost)) for \(work)" : work
    var out = [kids.tokens > 0 ? "\(first), subagents included" : first, "\(count(all.tokens)) tokens in all, \(all.cached * 100 / all.tokens)% of them cached"]
    guard kids.tokens > 0 else { return out }
    let mine = own.turns > 0 ? own.totals : ""
    out.append("\(name): \(mine.isEmpty ? "none yet" : mine)")
    out.append("Subagents: \(kids.totals)")
    return out
}
