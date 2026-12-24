import Foundation

/// One part of what fills the context: what it is, a word on its kind, and its tokens.
public struct Share: Equatable, Sendable, Identifiable {
    public var label: String
    public var note = ""
    public var tokens: Int
    public var id: String { label + note }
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
        var out = [Share(label: "System prompt and tool", tokens: fixed)]
        var given = 0
        for p in 0..<5 where sums[p] > 0 && total > 0 {
            let n = sums[p] * rest / total
            given += n
            out.append(Share(label: contextParts[p], tokens: n))
        }
        if out.count > 1 { out[out.count - 1].tokens += rest - given }
        return out
    }

    /// The `n` items that take the most of the context, largest first.
    public func heaviest(_ n: Int) -> [Share] {
        guard meter.context > 0 else { return [] }
        let (_, rest, total) = scale
        guard total > 0 else { return [] }
        var all: [Share] = []
        for it in items {
            let sum = it.weights.reduce(0, +)
            guard sum > 0 else { continue }
            let label = it.kind == .tool && !it.text.isEmpty ? it.text : it.kind == .tool ? commandLabel(it.detail) : (it.text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n").first ?? "")
            let note = it.kind == .user ? "Message" : it.kind == .assistant ? "Reply" : it.kind == .thinking ? "Reasoning" : "Command"
            all.append(Share(label: label.isEmpty ? "Image" : label, note: note, tokens: sum * rest / total))
        }
        var out: [Share] = []
        while out.count < n, !all.isEmpty {
            var best = 0
            for k in 1..<all.count where all[k].tokens > all[best].tokens { best = k }
            out.append(all.remove(at: best))
        }
        return out
    }
}
