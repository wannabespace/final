import Testing
import Foundation
@testable import FinalKit

// view/slash_tests.blood's cases, with the caret at the draft's end.

@Test func slashAtTheStartOfALine() {
    #expect(slashAt("/") == SlashAt(at: 0, name: ""))
    #expect(slashAt("/mo") == SlashAt(at: 0, name: "mo"))
    #expect(slashAt("fix it\n  /mo") == SlashAt(at: 9, name: "mo"))
    #expect(slashAt("/model op") == SlashAt(at: 0, name: "model", spaced: true, arg: "op"))
    #expect(slashAt("see /mo") == nil)
    #expect(slashAt("src/a.blood") == nil)
    #expect(slashAt("/Users/me") == nil)
    #expect(slashAt("https://x") == nil)
    #expect(slashAt("```\n/mo") == nil)
    #expect(slashAt("```\nx\n```\n/mo") == SlashAt(at: 10, name: "mo"))
    #expect(slashAt("héllo\n/mo") == SlashAt(at: 7, name: "mo"))
    #expect(withoutSlash("fix the login\n/new", slashAt("fix the login\n/new")!) == "fix the login\n")
}

@Test func slashRowsBySectionThenRanked() {
    let idle = slashOn(nil)
    let all = slashRows(SlashAt(at: 0, name: ""), on: idle, yours: [Yours(name: "review", text: "Review the diff\nthen say")])
    #expect(all[0].name == "new" && all[0].section == "Chat" && all[0].words == "New Chat")
    #expect(all.contains { $0.name == "worktree" && $0.section == "Place" && $0.words == "Branch or Worktree" })
    #expect(all.last == SlashRow(name: "review", symbol: "text.quote", words: "Review the diff", section: "Yours", text: "Review the diff\nthen say"))
    for n in ["stop", "rename", "continue", "fresh", "context"] { #expect(!all.contains { $0.name == n }) }
    let ranked = slashRows(SlashAt(at: 0, name: "mo"), on: idle, yours: [])
    #expect(ranked[0].name == "model" && ranked[0].section == "")
    #expect(slashRows(SlashAt(at: 0, name: "zzz"), on: idle, yours: []).isEmpty)
    #expect(slashFit("worktree", "Branch or Worktree", "br") == 1)
    #expect(slashFit("continue", "Continue in a New Chat", "cnt") == 2)
}

@Test func slashOnAsTheShortcutsAre() {
    var c = Chat(id: "a", cwd: "/p")
    c.items = [Item(kind: .user, text: "hi")]
    c.busy = true
    let busy = slashOn(c)
    for n in ["stop", "rename", "continue", "context"] { #expect(busy[n] != nil) }
    #expect(busy["fresh"] == nil && busy["worktree"] == nil)
    c.busy = false
    c.bot = "Ada"
    let bot = slashOn(c)
    #expect(bot["fresh"] != nil && bot["continue"] == nil && bot["stop"] == nil && bot["rename"] == "Rename Agent")
}

@Test func slashWordsNameAModel() {
    let models = [
        Model(series: "opus", name: "Opus 5", levels: ["low", "high"]),
        Model(series: "claude-opus-4-8", name: "Opus 4.8", older: true),
        Model(series: "codex:gpt-6", name: "GPT-6", levels: ["xhigh"]),
    ]
    #expect(modelByWords(["opus"], models: models, only: nil)! == ("opus", "Opus 5"))
    #expect(modelByWords(["opus", "high"], models: models, only: nil)! == ("opus@high", "Opus 5 · High"))
    #expect(modelByWords(["gpt", "extra", "high"], models: models, only: nil) == nil)
    #expect(modelByWords(["gpt", "xhigh"], models: models, only: nil)! == ("codex:gpt-6@xhigh", "GPT-6 · Extra High"))
    #expect(modelByWords(["4.8"], models: models, only: nil)! == ("claude-opus-4-8", "Opus 4.8"))
    #expect(modelByWords(["gpt"], models: models, only: .claude) == nil)
    let rows = slashRows(SlashAt(at: 0, name: "model", spaced: true, arg: "opus high"), on: slashOn(nil), yours: []) { modelByWords($0, models: models, only: nil) }
    #expect(rows.count == 1 && rows[0].words == "Opus 5 · High" && rows[0].pick == "opus@high")
    let wait = slashRows(SlashAt(at: 0, name: "model", spaced: true), on: slashOn(nil), yours: [])
    #expect(wait.count == 1 && wait[0].words.hasPrefix("A model's name"))
    #expect(slashRows(SlashAt(at: 0, name: "new", spaced: true, arg: "x"), on: slashOn(nil), yours: []).isEmpty)
}

@Test func yoursReadAsTheMacReadsThem() {
    let (y, notes) = readYours("# mine\n/review Look at the diff\\nthen fix\nship Ship it\n\nbad! x\nempty\nnew taken\nship again")
    #expect(y == [Yours(name: "review", text: "Look at the diff\nthen fix"), Yours(name: "ship", text: "Ship it")])
    #expect(notes == ["~/.final/commands, line 5: “bad!” is not a name.", "~/.final/commands, line 6: /empty has no text after it.", "~/.final/commands, line 7: /new is taken.", "~/.final/commands, line 8: /ship is taken."])
}

@Test func quotesAsTheMacQuotes() {
    #expect(quoteBlock("one\n\ntwo", before: "") == "> one\n>\n> two\n\n")
    #expect(quoteBlock("x", before: "hi") == "\n\n> x\n\n")
    #expect(quoteBlock("x", before: "hi\n") == "\n> x\n\n")
    #expect(quoteBlock("x  \n", before: "", head: "a.swift") == "`a.swift`\n> x\n\n")
}

@Test func sharesAndTotalsAsTheMeterSaysThem() {
    #expect(share(3, 1000) == "<1%" && share(0, 10) == "0%" && share(500, 1000) == "50%" && share(1, 0) == "")
    var own = Meter(); own.turns = 2; own.tokens = 1000; own.cached = 500; own.ms = 2000
    var kids = Meter(); kids.turns = 1; kids.tokens = 3000; kids.cached = 3000; kids.ms = 1000; kids.priced = true; kids.cost = 0.5
    #expect(own.plus(kids).totals == "4K tokens (87% cached) · $0.50 · 3s")
    #expect(own.totals == "1K tokens (50% cached) · 2s")
}

@Test func aServerThatHasNotListedItsModelsStillOffersClaudeCodes() {
    #expect(startingModels.map(\.series) == ["", "opus", "sonnet", "haiku"])
    #expect(modelLabel("") == "Default model")
}
