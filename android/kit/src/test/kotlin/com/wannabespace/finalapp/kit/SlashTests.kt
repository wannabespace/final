package com.wannabespace.finalapp.kit

import kotlin.test.Test

class SlashTests {
    // view/slash_tests.blood's cases, with the caret at the draft's end.

    @Test fun slashAtTheStartOfALine() {
        expect(slashAt("/") == SlashAt(at = 0, name = ""))
        expect(slashAt("/mo") == SlashAt(at = 0, name = "mo"))
        expect(slashAt("fix it\n  /mo") == SlashAt(at = 9, name = "mo"))
        expect(slashAt("/model op") == SlashAt(at = 0, name = "model", spaced = true, arg = "op"))
        expect(slashAt("see /mo") == null)
        expect(slashAt("src/a.blood") == null)
        expect(slashAt("/Users/me") == null)
        expect(slashAt("https://x") == null)
        expect(slashAt("```\n/mo") == null)
        expect(slashAt("```\nx\n```\n/mo") == SlashAt(at = 10, name = "mo"))
        expect(slashAt("héllo\n/mo") == SlashAt(at = 7, name = "mo"))
        expect(withoutSlash("fix the login\n/new", slashAt("fix the login\n/new")!!) == "fix the login\n")
    }

    @Test fun slashRowsBySectionThenRanked() {
        val idle = slashOn(null)
        val all = slashRows(SlashAt(at = 0, name = ""), idle, yours = listOf(Yours("review", "Review the diff\nthen say")))
        expect(all[0].name == "new" && all[0].section == "Chat" && all[0].words == "New Chat")
        expect(all.any { it.name == "worktree" && it.section == "Place" && it.words == "Branch or Worktree" })
        expect(all.last() == SlashRow(name = "review", symbol = "text.quote", words = "Review the diff", section = "Yours", text = "Review the diff\nthen say"))
        for (n in listOf("stop", "rename", "continue", "fresh", "context")) { expect(!all.any { it.name == n }) }
        val ranked = slashRows(SlashAt(at = 0, name = "mo"), idle, yours = listOf())
        expect(ranked[0].name == "model" && ranked[0].section == "")
        expect(slashRows(SlashAt(at = 0, name = "zzz"), idle, yours = listOf()).isEmpty())
        expect(slashFit("worktree", "Branch or Worktree", "br") == 1)
        expect(slashFit("continue", "Continue in a New Chat", "cnt") == 2)
    }

    @Test fun slashOnAsTheShortcutsAre() {
        var c = Chat("a", "/p")
        c.items = listOf(Item(Kind.User, "hi"))
        c.busy = true
        val busy = slashOn(c)
        for (n in listOf("stop", "rename", "continue", "context")) { expect(busy[n] != null) }
        expect(busy["fresh"] == null && busy["worktree"] == null)
        c.busy = false
        c.bot = "Ada"
        val bot = slashOn(c)
        expect(bot["fresh"] != null && bot["continue"] == null && bot["stop"] == null && bot["rename"] == "Rename Bot")
    }

    @Test fun slashWordsNameAModel() {
        val models = listOf(
            Model(series = "opus", name = "Opus 5", levels = listOf("low", "high")),
            Model(series = "claude-opus-4-8", name = "Opus 4.8", older = true),
            Model(series = "codex:gpt-6", name = "GPT-6", levels = listOf("xhigh")),
        )
        expect(modelByWords(listOf("opus"), models = models, only = null) == ("opus" to "Opus 5"))
        expect(modelByWords(listOf("opus", "high"), models = models, only = null) == ("opus@high" to "Opus 5 · High"))
        expect(modelByWords(listOf("gpt", "extra", "high"), models = models, only = null) == null)
        expect(modelByWords(listOf("gpt", "xhigh"), models = models, only = null) == ("codex:gpt-6@xhigh" to "GPT-6 · Extra High"))
        expect(modelByWords(listOf("4.8"), models = models, only = null) == ("claude-opus-4-8" to "Opus 4.8"))
        expect(modelByWords(listOf("gpt"), models = models, only = Agent.Claude) == null)
        val rows = slashRows(SlashAt(at = 0, name = "model", spaced = true, arg = "opus high"), slashOn(null), yours = listOf()) { modelByWords(it, models = models, only = null) }
        expect(rows.size == 1 && rows[0].words == "Opus 5 · High" && rows[0].pick == "opus@high")
        val wait = slashRows(SlashAt(at = 0, name = "model", spaced = true), slashOn(null), yours = listOf())
        expect(wait.size == 1 && wait[0].words.startsWith("A model's name"))
        expect(slashRows(SlashAt(at = 0, name = "new", spaced = true, arg = "x"), slashOn(null), yours = listOf()).isEmpty())
    }

    @Test fun yoursReadAsTheMacReadsThem() {
        val (y, notes) = readYours("# mine\n/review Look at the diff\\nthen fix\nship Ship it\n\nbad! x\nempty\nnew taken\nship again")
        expect(y == listOf(Yours("review", "Look at the diff\nthen fix"), Yours("ship", "Ship it")))
        expect(notes == listOf("~/.final/commands, line 5: “bad!” is not a name.", "~/.final/commands, line 6: /empty has no text after it.", "~/.final/commands, line 7: /new is taken.", "~/.final/commands, line 8: /ship is taken."))
    }

    @Test fun quotesAsTheMacQuotes() {
        expect(quoteBlock("one\n\ntwo", before = "") == "> one\n>\n> two\n\n")
        expect(quoteBlock("x", before = "hi") == "\n\n> x\n\n")
        expect(quoteBlock("x", before = "hi\n") == "\n> x\n\n")
        expect(quoteBlock("x  \n", before = "", head = "a.swift") == "`a.swift`\n> x\n\n")
    }

    @Test fun sharesAndTotalsAsTheMeterSaysThem() {
        expect(share(3, 1000) == "<1%" && share(0, 10) == "0%" && share(500, 1000) == "50%" && share(1, 0) == "")
        val own = Meter(turns = 2, tokens = 1000, cached = 500, ms = 2000)
        val kids = Meter(turns = 1, tokens = 3000, cached = 3000, ms = 1000, priced = true, cost = 0.5)
        expect(own.plus(kids).totals == "4K tokens (87% cached) · \$0.50 · 3s")
        expect(own.totals == "1K tokens (50% cached) · 2s")
    }

    @Test fun aServerThatHasNotListedItsModelsStillOffersClaudeCodes() {
        expect(startingModels.map { it.series } == listOf("", "opus", "sonnet", "haiku"))
        expect(modelLabel("") == "Default model")
    }
}
