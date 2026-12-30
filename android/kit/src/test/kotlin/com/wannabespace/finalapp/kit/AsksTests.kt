package com.wannabespace.finalapp.kit

import kotlin.test.Test

class AsksTests {
    // lib/asks_tests.blood of the rich worktree (2026-12-25), its cases as they are there.

    @Test fun aReplyThatEndsAskingIsReadAsAsking() {
        val cases = listOf(
            "I've updated the parser and the tests pass.\n\nShould I also update the README?" to "Should I also update the README?",
            "Done. Want me to open a pull request?" to "Want me to open a pull request?",
            "The build fails on Linux because of the missing header.\n\nWould you like me to add a fallback for older glibc?" to "Would you like me to add a fallback for older glibc?",
            "I found two places that call the old API. Do you want me to migrate both now?" to "Do you want me to migrate both now?",
            "Which database should I use: SQLite or Postgres?" to "Which database should I use: SQLite or Postgres?",
            "Before I delete anything: are these files safe to remove?" to "Before I delete anything: are these files safe to remove?",
            "Which approach do you prefer?\n\n1. Rewrite the module\n2. Patch the existing code\n3. Leave it as is" to "Which approach do you prefer?",
            "There are three ways to do this:\n\n- Add a cache\n- Batch the requests\n- Do nothing for now\n\nWhich one should I take?" to "Which one should I take?",
            "Should I keep the old flag for compatibility (it is used in two scripts)?" to "Should I keep the old flag for compatibility (it is used in two scripts)?",
            "The migration is ready. **Shall I run it against staging?**" to "Shall I run it against staging?",
            "Готово. Оновити також документацію?" to "Оновити також документацію?",
            "Я знайшов дві помилки. Виправити обидві зараз?" to "Виправити обидві зараз?",
            "He terminado los cambios. ¿Quieres que los suba a la rama principal?" to "¿Quieres que los suba a la rama principal?",
            "Les tests passent. Voulez-vous que je crée la PR ?" to "Voulez-vous que je crée la PR ?",
            "Die Tests laufen durch. Soll ich auch die Doku anpassen?" to "Soll ich auch die Doku anpassen?",
            "変更が完了しました。プルリクエストを作成しますか？" to "プルリクエストを作成しますか？",
            "这个函数有两个实现。要删除旧的吗？" to "要删除旧的吗？",
            "What port should the server listen on?" to "What port should the server listen on?",
            "I need one thing from you: what is the staging URL?" to "I need one thing from you: what is the staging URL?",
            "The config has `strict: false`. Is that intentional?" to "Is that intentional?",
            "Pick one:\n1. Fast but approximate\n2. Slow but exact" to "",
            "Two options:\n\n1) Keep both versions\n2) Drop the old one\n\nWhich do you want?" to "Which do you want?",
            "I can't find the API key in the environment. Where is it stored?" to "Where is it stored?",
            "Should I proceed?" to "Should I proceed?",
            "Do you want the dark theme as the default, or should it follow the system?" to "Do you want the dark theme as the default, or should it follow the system?",
            "The tests pass, but the linter flags 12 warnings.\n\nFix them now, or leave them for a separate PR?" to "Fix them now, or leave them for a separate PR?",
            "Run `make test` to check?" to "Run make test to check?",
        )
        for ((text, q) in cases) { expect(questionOf(text) == q, text) }
    }

    @Test fun aReplyThatDoesNotEndAskingIsNot() {
        val cases = listOf(
            "I've updated the parser and the tests pass.",
            "Done. Let me know if you want any changes.",
            "Let me know if you'd like me to adjust anything?",
            "Here is the fix:\n\n```python\nif x is None:\n    return?\n```",
            "Why does this fail? Because the path is relative. I made it absolute, and the tests pass now.",
            "## What changed?\n\nThe parser now handles tabs.",
            "Is there anything else I can help with?",
            "Anything else?",
            "Hope this helps!",
            "Feel free to ask if you have any questions?",
            "> Should we keep the flag?\n\nYes: it is used by two scripts, so I kept it.",
            "| Option | Cost |\n|---|---|\n| A? | 1 |",
            "The function returns `Option<T>`.",
            "Готово. Тести проходять.",
            "Fixed the bug in `lib/paths.blood:42`.",
            "Ran the migration; 3 rows changed.",
            "What was wrong? The cache key ignored the locale. Now it does not.",
            "Summary:\n\n- Added tests\n- Fixed the parser\n- Updated docs",
            "I wonder whether this is the best design? Probably, given the constraints. I went ahead with it.",
            "Does that make sense?",
            "Sounds good?",
            "Questions?\n\n```\nnone\n```",
            "The command was `ls -la?`",
            "Done.\n\nThanks!",
            "Should I proceed? I went ahead and did it anyway: it was safe.",
            "Next steps:\n1. Review the diff\n2. Merge",
            "",
            "   ",
            "Committed as 3f2a1bc.",
            "The URL is https://example.com/search?",
            "I'll take care of the rest. How else can I help?",
            "Any questions?",
            "Does this help?",
            "Here is the plan.\n\n## Questions?\n",
        )
        for (text in cases) { expect(questionOf(text) == "", text) }
    }

    @Test fun theChoicesAQuestionOffers() {
        val cases = listOf(
            "Which approach do you prefer?\n\n1. Rewrite the module\n2. Patch the existing code\n3. Leave it as is" to listOf("Rewrite the module", "Patch the existing code", "Leave it as is"),
            "There are three ways to do this:\n\n- Add a cache\n- Batch the requests\n- Do nothing for now\n\nWhich one should I take?" to listOf("Add a cache", "Batch the requests", "Do nothing for now"),
            "Which database should I use: SQLite or Postgres?" to listOf("SQLite", "Postgres"),
            "Two options:\n\n1) Keep both versions\n2) Drop the old one\n\nWhich do you want?" to listOf("Keep both versions", "Drop the old one"),
            "How should I name it?\n- **final-ui**\n- **ui-kit**" to listOf("final-ui", "ui-kit"),
            "Should I proceed?" to emptyList<String>(),
            "Do you want the dark theme as the default, or should it follow the system?" to emptyList<String>(),
            "The tests pass, but the linter flags 12 warnings.\n\nFix them now, or leave them for a separate PR?" to listOf("Fix them now", "Leave them for a separate PR"),
            "Done. Let me know if you want any changes." to emptyList<String>(),
            "Which one?\n\n1. A very long option that goes on and on and on, describing every single detail of what would happen if chosen, far too long\n2. Short" to emptyList<String>(),
        )
        for ((text, want) in cases) { expect(choicesOf(text) == want, text) }
        val long = "Some line of the reply that goes on.\n".repeat(2000)
        expect(questionOf(long + "\nShould I go on?") == "Should I go on?")
        expect(choicesOf(long + "\nWhich one?\n\n1. This\n2. That") == listOf("This", "That"))
    }

    @Test fun severalQuestionsAreReadAsSteps() {
        val yes = listOf(
            "Two things before I start.\n\nWhich database should I use?\n\n1. SQLite\n2. Postgres\n\nHow should users sign in?\n\n1. Sessions\n2. JWT" to listOf("Which database should I use?", "How should users sign in?"),
            "Which database should I use?\n- SQLite\n- Postgres\n\nHow should users sign in?\n- Sessions\n- JWT\n- OAuth" to listOf("Which database should I use?", "How should users sign in?"),
            "1. Which database should I use?\n   - SQLite\n   - Postgres\n2. How should users sign in?\n   - Sessions\n   - JWT" to listOf("Which database should I use?", "How should users sign in?"),
            "A few choices:\n\n1. Which framework?\n   - React\n   - Svelte\n2. Which styling?\n   - Tailwind\n   - CSS modules\n3. Do you want tests?\n   - Yes\n   - No" to listOf("Which framework?", "Which styling?", "Do you want tests?"),
            "**Scope.** Should I touch the API?\n\n- Yes, update it\n- No, leave it\n\n**Naming.** Which name do you prefer?\n\n- fetchUser\n- loadUser" to listOf("Should I touch the API?", "Which name do you prefer?"),
            "Какую базу взять?\n\n1. SQLite\n2. Postgres\n\nКак логиниться?\n\n1. Сессии\n2. JWT" to listOf("Какую базу взять?", "Как логиниться?"),
            "Яку мову взяти?\n\n- Rust\n- Go\n\nДе розгорнути?\n\n- Fly\n- AWS\n- Свій сервер" to listOf("Яку мову взяти?", "Де розгорнути?"),
            "¿Qué base de datos uso?\n\n1. SQLite\n2. Postgres\n\n¿Cómo inician sesión?\n\n1. Sesiones\n2. JWT" to listOf("¿Qué base de datos uso?", "¿Cómo inician sesión?"),
            "First, the format: which one?\n\n1. JSON\n2. YAML\n\nThen the location: where should it live?\n\n1. In the repo\n2. In the home folder\n\nAnd should I migrate the old file?\n\n1. Yes\n2. No" to listOf("First, the format: which one?", "Then the location: where should it live?", "And should I migrate the old file?"),
            "1. Should I keep the old flag?\n   - Keep it\n   - Drop it\n2. Which log level by default?\n   - info\n   - debug\n   - warn" to listOf("Should I keep the old flag?", "Which log level by default?"),
        )
        for ((text, qs) in yes) { expect(questionsOf(text).map { it.question } == qs, text) }
        val got = questionsOf(yes[0].first)
        expect(got[0].choices == listOf("SQLite", "Postgres") && got[1].choices == listOf("Sessions", "JWT"))
        val no = listOf(
            "Which database should I use?\n\n1. SQLite\n2. Postgres",
            "1. Which database should I use?\n2. How should users sign in?",
            "Which database should I use?\n\n1. SQLite\n2. Postgres\n\nHow should users sign in?",
            "Which database should I use?\n\n1. SQLite\n2. Postgres\n\nHow should users sign in?\n\n1. Sessions\n2. JWT\n\nLet me know.",
            "Which database should I use?\n\n1. SQLite\n2. Postgres\n\nI added both drivers.\n\n- sqlite3\n- pg",
            "Done:\n\n- Added the cache\n- Fixed the test\n\nAlso:\n\n- Renamed the flag\n- Bumped the version",
            "Which one?\n\n1. A\n2. B\n\nHow about this?\n\n```\nx = 1\n```",
            "Steps I took:\n\n1. Read the logs\n   - found the error\n   - found the cause\n2. Fixed it\n   - patched\n   - tested",
            "1. Which database should I use?\n   - SQLite\n2. How should users sign in?\n   - Sessions\n   - JWT",
            "Which database should I use?\n\n1. SQLite\n2. Postgres\n3. MySQL\n4. Mongo\n5. Redis\n6. Dynamo\n7. Cassandra\n\nHow should users sign in?\n\n1. Sessions\n2. JWT",
            "Anything else?\n\n- More tests\n- More docs\n\nWhich one first?\n\n- Tests\n- Docs",
            "The plan:\n\n1. Which files change? The parser and the lexer.\n2. What breaks? Nothing.",
        )
        for (text in no) { expect(questionsOf(text).isEmpty(), text) }
    }

    @Test fun severalAnswersGoAsOneMessage() {
        val qs = questionsOf("Which database should I use?\n\n1. SQLite\n2. Postgres\n\nHow should users sign in?\n\n1. Sessions\n2. JWT")
        val said = answersText(qs, listOf("Postgres", "Sessions"))
        expect(said == "1. Which database should I use: Postgres\n2. How should users sign in: Sessions")
        expect(picksOf(qs, said) == listOf(1, 0))
        expect(picksOf(qs, "Postgres").isEmpty())
        expect(picksOf(qs, "1. Which database should I use: MySQL\n2. How should users sign in: Sessions").isEmpty())
    }

    @Test fun whatTheTranscriptShowsOfAQuestion() {
        val a = askingOf("I looked at both.\n\nWhich approach do you prefer?\n\n1. Rewrite the module\n2. Patch it")!!
        expect(a.body == "I looked at both.\n\nWhich approach do you prefer?" && a.choices == listOf("Rewrite the module", "Patch it"))
        val b = askingOf("Three ways:\n\n- Cache\n- Batch\n\nWhich one should I take?")!!
        expect(b.body == "Three ways:\n\nWhich one should I take?" && b.choices == listOf("Cache", "Batch"))
        val c = askingOf("Done. Which database should I use: SQLite or Postgres?")!!
        expect(c.body == "Done. Which database should I use: SQLite or Postgres?" && c.choices == listOf("SQLite", "Postgres"))
        val d = askingOf("Two things.\n\nWhich database?\n\n1. SQLite\n2. Postgres\n\nHow should users sign in?\n\n1. Sessions\n2. JWT")!!
        expect(d.body == "Two things." && d.several.size == 2)
        expect(askingOf("Should I proceed?") == null && askingOf("Done.") == null)
        expect(chosenOf("Which one?\n\n1. A thing\n2. B thing", "B thing") == 1)
    }

    @Test fun whetherAChatAsksIsReadAsItsTurnEndsAndFromItsRow() {
        val reply = $$"""{"type":"assistant","message":{"content":[{"type":"text","text":"Which one?\n\n1. A thing\n2. B thing"}]}}"""
        var c = Chat("a", "/w")
        for (line in listOf(records("user", listOf("go")), "claude\t" + reply, "claude\t" + $$"""{"type":"result","duration_ms":1000}""")) { c.applyRecord(line) }
        expect(c.asksAs == "Which one?" && c.asking?.second?.choices == listOf("A thing", "B thing"))
        c.applyRecord(records("user", listOf("B thing")))
        expect(c.asksAs == "" && c.asking == null)
        // A row that says the chat asks nothing is the one reading: no choices drawn from the text.
        var d = Chat("b", "/w")
        for (line in listOf(records("user", listOf("go")), "claude\t" + reply, "claude\t" + $$"""{"type":"result","duration_ms":1000}""", records("stopped", listOf("")))) { d.applyRecord(line) }
        expect(d.asksAs == "" && d.asking == null)
    }

    // chat/questions.blood's `chosen_of` and `chosen_parts` (chat/questions_tests.blood's answered-question cases):
    // an answered question keeps its mark, read from the transcript.
    @Test fun anAnsweredQuestionIsReadBackFromTheTranscript() {
        fun chat(reply: String, said: String?): Chat {
            var c = Chat("c", "/w")
            val r = $$"""{"type":"assistant","message":{"content":[{"type":"text","text":""" + jsonString(reply) + $$"""}]}}"""
            for (line in listOf(records("user", listOf("go")), "claude\t" + r, "claude\t" + $$"""{"type":"result","duration_ms":1000}""")) { c.applyRecord(line) }
            if (said != null) { c.applyRecord(records("user", listOf(said))) }
            return c
        }
        val one = "Which approach do you prefer?\n\n1. Add the index\n2. Cache the **result**"
        val c = chat(one, "Cache the result")
        expect(c.chosen(1) == 1 && c.answered(1) == listOf(Answered(choices = listOf("Add the index", "Cache the result"), pick = 1)))
        // The reply's own list is the one ticked, its item read as the choice is.
        val blocks = parseMarkdown(one)
        val items = (blocks.last() as Block.Listing).items
        expect(tick(items, c.answered(1)) == 1)
        // Words of the person's own are no pick; nor is anything before the next message.
        expect(chat(one, "Neither, do both").answered(1).isEmpty() && chat(one, null).answered(1).isEmpty())
        // Several questions answered as one message, each with its pick.
        val two = "Two things.\n\nWhich database should I use?\n\n1. SQLite\n2. Postgres\n\nHow should users sign in?\n\n1. Sessions\n2. JWT"
        val qs = questionsOf(two)
        val s = chat(two, answersText(qs, listOf("Postgres", "Sessions")))
        expect(s.answered(1) == listOf(Answered(choices = listOf("SQLite", "Postgres"), pick = 1), Answered(choices = listOf("Sessions", "JWT"), pick = 0)))
        val lists = parseMarkdown(two).filterIsInstance<Block.Listing>().map { it.items }
        expect(lists.map { tick(it, s.answered(1)) } == listOf(1, 0))
        // A list that is not one of its questions is never ticked.
        expect(tick(lists[0], listOf(Answered(choices = listOf("Sessions", "JWT"), pick = 0))) == null)
    }
}
