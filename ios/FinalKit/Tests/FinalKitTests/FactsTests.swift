import Testing
@testable import FinalKit

/// The twins of models/model_facts_tests.blood and the model list's folded line in models/models_tests.blood.
@Suite struct FactsTests {
    @Test func foundByTheWordsOfItsName() {
        #expect(factsOf("Opus 5.6", series: "opus")?.full == "Claude Opus 5.6")
        #expect(factsOf("Claude Opus 5.6", series: "grok:claude-opus-5-6")?.maker == "Anthropic")
        #expect(factsOf("GPT-6.3-Astra", series: "codex:gpt-6.3-astra")?.input == 8000)
        #expect(factsOf("Gemini Hydrogen", series: "agy:gemini-4-hydrogen")?.full == "Gemini 4 Hydrogen")
        #expect(factsOf("Opus 5")?.input == 5000)
        #expect(factsOf("Opus 6", series: "opus") == nil && factsOf("Auto", series: "grok:default") == nil && factsOf("") == nil)
    }

    @Test func everyRowIsWhole() {
        #expect(modelFacts.count > 30)
        for f in modelFacts {
            #expect(!f.full.isEmpty && f.agent != nil && !f.asof.isEmpty && (f.input > 0) == (f.output > 0))
            #expect(factsOf(f.full)?.full == f.full)
        }
    }

    @Test func pricesAndTokensRead() {
        #expect(priceText(4000) == "$4" && priceText(200) == "$0.20" && priceText(75) == "$0.075" && priceText(1500) == "$1.50" && priceText(10) == "$0.01")
        #expect(tokensText(1_000_000) == "1M" && tokensText(1_050_000) == "1.05M" && tokensText(1_500_000) == "1.5M" && tokensText(272_000) == "272K" && tokensText(500) == "500")
        #expect(factsOf("GPT-6.2-Sol")?.priceNote == "List price, Dec 2026 · more past 272K")
    }

    @Test func aboutLineIsTheMacsFoldedPanel() {
        #expect(aboutLine(Model(series: "claude-opus-5-6", name: "Opus 5.6")) == "Anthropic · 1M context · API $4 in, $20 out")
        #expect(aboutLine(Model(series: "", name: "Default", about: "Opus 5.6, what Claude Code is set to use")) == "Anthropic · 1M context · API $4 in, $20 out")
        // Another CLI serving it: its price, not what its maker says of it under its own.
        #expect(aboutLine(Model(series: "grok:claude-opus-5-6", name: "Claude Opus 5.6")) == "Anthropic · API $4 in, $20 out")
        #expect(aboutLine(Model(series: "grok:grok-9", name: "Grok 9")) == "")
    }
}
