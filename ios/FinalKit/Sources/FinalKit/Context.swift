import Foundation

/// One part of what fills the context: what it is and its tokens.
public struct Share: Equatable, Sendable, Identifiable {
    public var label: String
    public var tokens: Int
    public var id: String { label }
}

public let contextParts = ["Your messages", "Replies", "Reasoning", "Commands", "Command output"]

/// A rough token count: four bytes a token, about 1.6K an image.
public func estimate(_ text: String, _ images: Int) -> Int { (text.utf8.count + 3) / 4 + images * 1600 }

extension Item {
    var weights: [Int] {
        var w = [0, 0, 0, 0, 0]
        switch kind {
        case .user: w[0] = estimate(text, images.count)
        case .assistant: w[1] = estimate(text, 0)
        case .thinking: w[2] = estimate(text, 0)
        case .tool:
            w[3] = estimate(detail.isEmpty ? input : detail, 0) + estimate(text, 0)
            w[4] = estimate(output, 0)
        default: break
        }
        return w
    }
}

extension Chat {
    private var scale: (fixed: Int, rest: Int, total: Int) {
        var first = 0, total = 0
        for (k, it) in items.enumerated() {
            let n = it.weights.reduce(0, +)
            total += n
            if k < meter.baseAt { first += n }
        }
        let fixed = min(meter.context, meter.base > first ? meter.base - first : 0)
        return (fixed, meter.context - fixed, total)
    }

    /// What fills the context, part by part, adding up to it; none before it is known.
    public var contextShares: [Share] {
        guard meter.context > 0 else { return [] }
        let (fixed, rest, total) = scale
        var sums = [0, 0, 0, 0, 0]
        for it in items { for (p, w) in it.weights.enumerated() { sums[p] += w } }
        var out = [Share(label: "System prompt", tokens: fixed)]
        var given = 0
        for p in 0..<5 where sums[p] > 0 && total > 0 {
            let n = sums[p] * rest / total
            given += n
            out.append(Share(label: contextParts[p], tokens: n))
        }
        if out.count > 1 { out[out.count - 1].tokens += rest - given }
        return out
    }

    /// `contextShares` as the breakdown lists them (`folded`).
    public var shownShares: [Share] { folded(contextShares, meter.context) }
}

/// The least share, in percent, a part of the context has a row of its own at (`PART_LEAST`).
public let partLeast = 5

/// `parts` as the breakdown lists them: each that is at least `partLeast` of `whole` in its
/// place, and those under it together last as "Other"; one alone keeps its name (`folded`).
public func folded(_ parts: [Share], _ whole: Int) -> [Share] {
    let small = parts.filter { $0.tokens * 100 < whole * partLeast }
    guard small.count >= 2 else { return parts }
    return parts.filter { $0.tokens * 100 >= whole * partLeast } + [Share(label: "Other", tokens: small.reduce(0) { $0 + $1.tokens })]
}
