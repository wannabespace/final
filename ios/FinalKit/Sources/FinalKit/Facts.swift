import Foundation

/// A model as its maker publishes it (models/model_facts.blood's `Facts`): the words of its name
/// (lower case, alternatives after a "|"), its full name, its maker, its list price per million
/// tokens in thousandths of a dollar (0 not published) in, out and cached, the prompt past which it
/// costs more, the month that was checked, and under its maker's own CLI its context window and
/// longest reply (0 not known) and whether it takes images; what it is for. The table itself is
/// `modelFacts`, which ios/gen.swift writes from the Mac's.
public struct Facts: Equatable, Sendable {
    public var name: String, full: String, maker: String
    public var input: Int, output: Int, cached: Int, tier: Int
    public var asof: String
    public var context: Int, reply: Int
    public var images: Bool
    public var about: String

    public init(name: String, full: String, maker: String, input: Int = 0, output: Int = 0, cached: Int = 0, tier: Int = 0, asof: String = "", context: Int = 0, reply: Int = 0, images: Bool = false, about: String = "") {
        self.name = name; self.full = full; self.maker = maker; self.input = input; self.output = output; self.cached = cached; self.tier = tier
        self.asof = asof; self.context = context; self.reply = reply; self.images = images; self.about = about
    }

    /// The CLI that is the maker's own (`maker_agent`).
    public var agent: Agent? {
        switch maker { case "Anthropic": .claude; case "OpenAI": .codex; case "Google": .antigravity; case "xAI": .grok; default: nil }
    }

    /// What its price is: "List price, Dec 2026", "… · more past 272K" (`Facts.price_note`).
    public var priceNote: String { "List price, \(asof)" + (tier > 0 ? " · more past \(tokensText(tier))" : "") }
}

/// A name's words, lower case (`name_words`).
func nameWords(_ s: String) -> [String] {
    s.lowercased().replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: ":", with: " ").split(separator: " ").map(String.init)
}

/// The maker's facts of the model a CLI names `name` (or of its series), none for a model no row
/// names (`facts_of`): the words of a row's name, whole and in order.
public func factsOf(_ name: String, series: String = "") -> Facts? {
    let words = nameWords(name), more = nameWords(series)
    func holds(_ w: [String], _ want: [String]) -> Bool {
        guard !want.isEmpty, want.count <= w.count else { return false }
        return (0...(w.count - want.count)).contains { i in Array(w[i..<(i + want.count)]) == want }
    }
    for f in modelFacts {
        for p in f.name.split(separator: "|") where holds(words, nameWords(String(p))) || holds(more, nameWords(String(p))) { return f }
    }
    return nil
}

/// A price in thousandths of a dollar as a person reads it: "$4", "$0.20", "$0.075" (`price_text`).
public func priceText(_ mills: Int) -> String {
    let dollars = mills / 1000, rest = mills % 1000
    if rest == 0 { return "$\(dollars)" }
    let cents = rest % 10 == 0 ? String(format: "%02d", rest / 10) : String(format: "%03d", rest)
    return "$\(dollars).\(cents)"
}

/// A count of tokens: "1M", "1.05M", "272K" (`tokens_text`).
public func tokensText(_ n: Int) -> String {
    if n >= 1_000_000 {
        let tenths = n % 1_000_000 / 10_000
        if tenths == 0 { return "\(n / 1_000_000)M" }
        let two = tenths % 10 == 0 ? "\(tenths / 10)" : String(format: "%02d", tenths)
        return "\(n / 1_000_000).\(two)M"
    }
    return n >= 1000 ? "\(n / 1000)K" : "\(n)"
}

/// A model's facts on one line, as the Mac's model list folds its panel (`ModelAbout.line`): its
/// maker, its context under its maker's own CLI, its list price, which applies when paying by API
/// key ("Anthropic · 1M context · API $4 in, $20 out"); "" for a model no maker's page names. The
/// default is the model it resolves to, named first in what it is for.
public func aboutLine(_ m: Model) -> String {
    let named = m.series.isEmpty ? String(m.about.prefix { $0 != "," }) : m.name
    guard !named.isEmpty, let f = factsOf(named, series: m.series) else { return "" }
    var parts = [f.maker]
    if f.agent == m.agent, f.context > 0 { parts.append("\(tokensText(f.context)) context") }
    if f.input > 0, f.output > 0 { parts.append("API \(priceText(f.input)) in, \(priceText(f.output)) out") }
    return parts.joined(separator: " · ")
}
