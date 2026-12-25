import Testing
@testable import FinalKit

// lib/asks_tests.blood of the rich worktree (2026-12-25), its cases as they are there.

@Test func aReplyThatEndsAskingIsReadAsAsking() {
    let cases: [(String, String)] = [
        ("I've updated the parser and the tests pass.\n\nShould I also update the README?", "Should I also update the README?"),
        ("Done. Want me to open a pull request?", "Want me to open a pull request?"),
        ("The build fails on Linux because of the missing header.\n\nWould you like me to add a fallback for older glibc?", "Would you like me to add a fallback for older glibc?"),
        ("I found two places that call the old API. Do you want me to migrate both now?", "Do you want me to migrate both now?"),
        ("Which database should I use: SQLite or Postgres?", "Which database should I use: SQLite or Postgres?"),
        ("Before I delete anything: are these files safe to remove?", "Before I delete anything: are these files safe to remove?"),
        ("Which approach do you prefer?\n\n1. Rewrite the module\n2. Patch the existing code\n3. Leave it as is", "Which approach do you prefer?"),
        ("There are three ways to do this:\n\n- Add a cache\n- Batch the requests\n- Do nothing for now\n\nWhich one should I take?", "Which one should I take?"),
        ("Should I keep the old flag for compatibility (it is used in two scripts)?", "Should I keep the old flag for compatibility (it is used in two scripts)?"),
        ("The migration is ready. **Shall I run it against staging?**", "Shall I run it against staging?"),
        ("Готово. Оновити також документацію?", "Оновити також документацію?"),
        ("Я знайшов дві помилки. Виправити обидві зараз?", "Виправити обидві зараз?"),
        ("He terminado los cambios. ¿Quieres que los suba a la rama principal?", "¿Quieres que los suba a la rama principal?"),
        ("Les tests passent. Voulez-vous que je crée la PR ?", "Voulez-vous que je crée la PR ?"),
        ("Die Tests laufen durch. Soll ich auch die Doku anpassen?", "Soll ich auch die Doku anpassen?"),
        ("変更が完了しました。プルリクエストを作成しますか？", "プルリクエストを作成しますか？"),
        ("这个函数有两个实现。要删除旧的吗？", "要删除旧的吗？"),
        ("What port should the server listen on?", "What port should the server listen on?"),
        ("I need one thing from you: what is the staging URL?", "I need one thing from you: what is the staging URL?"),
        ("The config has `strict: false`. Is that intentional?", "Is that intentional?"),
        ("Pick one:\n1. Fast but approximate\n2. Slow but exact", ""),
        ("Two options:\n\n1) Keep both versions\n2) Drop the old one\n\nWhich do you want?", "Which do you want?"),
        ("I can't find the API key in the environment. Where is it stored?", "Where is it stored?"),
        ("Should I proceed?", "Should I proceed?"),
        ("Do you want the dark theme as the default, or should it follow the system?", "Do you want the dark theme as the default, or should it follow the system?"),
        ("The tests pass, but the linter flags 12 warnings.\n\nFix them now, or leave them for a separate PR?", "Fix them now, or leave them for a separate PR?"),
        ("Run `make test` to check?", "Run make test to check?"),
    ]
    for (text, q) in cases { #expect(questionOf(text) == q, "\(text)") }
}

@Test func aReplyThatDoesNotEndAskingIsNot() {
    let cases: [String] = [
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
    ]
    for text in cases { #expect(questionOf(text) == "", "\(text)") }
}

@Test func theChoicesAQuestionOffers() {
    let cases: [(String, [String])] = [
        ("Which approach do you prefer?\n\n1. Rewrite the module\n2. Patch the existing code\n3. Leave it as is", ["Rewrite the module", "Patch the existing code", "Leave it as is"]),
        ("There are three ways to do this:\n\n- Add a cache\n- Batch the requests\n- Do nothing for now\n\nWhich one should I take?", ["Add a cache", "Batch the requests", "Do nothing for now"]),
        ("Which database should I use: SQLite or Postgres?", ["SQLite", "Postgres"]),
        ("Two options:\n\n1) Keep both versions\n2) Drop the old one\n\nWhich do you want?", ["Keep both versions", "Drop the old one"]),
        ("How should I name it?\n- **final-ui**\n- **ui-kit**", ["final-ui", "ui-kit"]),
        ("Should I proceed?", []),
        ("Do you want the dark theme as the default, or should it follow the system?", []),
        ("The tests pass, but the linter flags 12 warnings.\n\nFix them now, or leave them for a separate PR?", ["Fix them now", "Leave them for a separate PR"]),
        ("Done. Let me know if you want any changes.", []),
        ("Which one?\n\n1. A very long option that goes on and on and on, describing every single detail of what would happen if chosen, far too long\n2. Short", []),
    ]
    for (text, want) in cases { #expect(choicesOf(text) == want, "\(text)") }
    let long = String(repeating: "Some line of the reply that goes on.\n", count: 2000)
    #expect(questionOf(long + "\nShould I go on?") == "Should I go on?")
    #expect(choicesOf(long + "\nWhich one?\n\n1. This\n2. That") == ["This", "That"])
}

@Test func severalQuestionsAreReadAsSteps() {
    let yes: [(String, [String])] = [
        ("Two things before I start.\n\nWhich database should I use?\n\n1. SQLite\n2. Postgres\n\nHow should users sign in?\n\n1. Sessions\n2. JWT", ["Which database should I use?", "How should users sign in?"]),
        ("Which database should I use?\n- SQLite\n- Postgres\n\nHow should users sign in?\n- Sessions\n- JWT\n- OAuth", ["Which database should I use?", "How should users sign in?"]),
        ("1. Which database should I use?\n   - SQLite\n   - Postgres\n2. How should users sign in?\n   - Sessions\n   - JWT", ["Which database should I use?", "How should users sign in?"]),
        ("A few choices:\n\n1. Which framework?\n   - React\n   - Svelte\n2. Which styling?\n   - Tailwind\n   - CSS modules\n3. Do you want tests?\n   - Yes\n   - No", ["Which framework?", "Which styling?", "Do you want tests?"]),
        ("**Scope.** Should I touch the API?\n\n- Yes, update it\n- No, leave it\n\n**Naming.** Which name do you prefer?\n\n- fetchUser\n- loadUser", ["Should I touch the API?", "Which name do you prefer?"]),
        ("Какую базу взять?\n\n1. SQLite\n2. Postgres\n\nКак логиниться?\n\n1. Сессии\n2. JWT", ["Какую базу взять?", "Как логиниться?"]),
        ("Яку мову взяти?\n\n- Rust\n- Go\n\nДе розгорнути?\n\n- Fly\n- AWS\n- Свій сервер", ["Яку мову взяти?", "Де розгорнути?"]),
        ("¿Qué base de datos uso?\n\n1. SQLite\n2. Postgres\n\n¿Cómo inician sesión?\n\n1. Sesiones\n2. JWT", ["¿Qué base de datos uso?", "¿Cómo inician sesión?"]),
        ("First, the format: which one?\n\n1. JSON\n2. YAML\n\nThen the location: where should it live?\n\n1. In the repo\n2. In the home folder\n\nAnd should I migrate the old file?\n\n1. Yes\n2. No", ["First, the format: which one?", "Then the location: where should it live?", "And should I migrate the old file?"]),
        ("1. Should I keep the old flag?\n   - Keep it\n   - Drop it\n2. Which log level by default?\n   - info\n   - debug\n   - warn", ["Should I keep the old flag?", "Which log level by default?"]),
    ]
    for (text, qs) in yes { #expect(questionsOf(text).map(\.question) == qs, "\(text)") }
    let got = questionsOf(yes[0].0)
    #expect(got[0].choices == ["SQLite", "Postgres"] && got[1].choices == ["Sessions", "JWT"])
    let no: [String] = [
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
    ]
    for text in no { #expect(questionsOf(text).isEmpty, "\(text)") }
}

@Test func severalAnswersGoAsOneMessage() {
    let qs = questionsOf("Which database should I use?\n\n1. SQLite\n2. Postgres\n\nHow should users sign in?\n\n1. Sessions\n2. JWT")
    let said = answersText(qs, ["Postgres", "Sessions"])
    #expect(said == "1. Which database should I use: Postgres\n2. How should users sign in: Sessions")
    #expect(picksOf(qs, said) == [1, 0])
    #expect(picksOf(qs, "Postgres").isEmpty)
    #expect(picksOf(qs, "1. Which database should I use: MySQL\n2. How should users sign in: Sessions").isEmpty)
}

@Test func whatTheTranscriptShowsOfAQuestion() {
    let a = askingOf("I looked at both.\n\nWhich approach do you prefer?\n\n1. Rewrite the module\n2. Patch it")!
    #expect(a.body == "I looked at both.\n\nWhich approach do you prefer?" && a.choices == ["Rewrite the module", "Patch it"])
    let b = askingOf("Three ways:\n\n- Cache\n- Batch\n\nWhich one should I take?")!
    #expect(b.body == "Three ways:\n\nWhich one should I take?" && b.choices == ["Cache", "Batch"])
    let c = askingOf("Done. Which database should I use: SQLite or Postgres?")!
    #expect(c.body == "Done. Which database should I use: SQLite or Postgres?" && c.choices == ["SQLite", "Postgres"])
    let d = askingOf("Two things.\n\nWhich database?\n\n1. SQLite\n2. Postgres\n\nHow should users sign in?\n\n1. Sessions\n2. JWT")!
    #expect(d.body == "Two things." && d.several.count == 2)
    #expect(askingOf("Should I proceed?") == nil && askingOf("Done.") == nil)
    #expect(chosenOf("Which one?\n\n1. A thing\n2. B thing", said: "B thing") == 1)
}

@Test func whetherAChatAsksIsReadAsItsTurnEndsAndFromItsRow() {
    let reply = #"{"type":"assistant","message":{"content":[{"type":"text","text":"Which one?\n\n1. A thing\n2. B thing"}]}}"#
    var c = Chat(id: "a", cwd: "/w")
    for line in [records("user", ["go"]), "claude\t" + reply, "claude\t" + #"{"type":"result","duration_ms":1000}"#] { c.apply(record: line) }
    #expect(c.asksAs == "Which one?" && c.asking?.ask.choices == ["A thing", "B thing"])
    c.apply(record: records("user", ["B thing"]))
    #expect(c.asksAs == "" && c.asking == nil)
    // A row that says the chat asks nothing is the one reading: no choices drawn from the text.
    var d = Chat(id: "b", cwd: "/w")
    for line in [records("user", ["go"]), "claude\t" + reply, "claude\t" + #"{"type":"result","duration_ms":1000}"#, records("stopped", [""])] { d.apply(record: line) }
    #expect(d.asksAs == "" && d.asking == nil)
}

// answers.blood's `chosen_of` and `chosen_parts` (view/view_tests.blood's answered-question cases):
// an answered question keeps its mark, read from the transcript.
@Test func anAnsweredQuestionIsReadBackFromTheTranscript() {
    func chat(_ reply: String, _ said: String?) -> Chat {
        var c = Chat(id: "c", cwd: "/w")
        let r = #"{"type":"assistant","message":{"content":[{"type":"text","text":"# + "\(jsonString(reply))" + #"}]}}"#
        for line in [records("user", ["go"]), "claude\t" + r, "claude\t" + #"{"type":"result","duration_ms":1000}"#] { c.apply(record: line) }
        if let said { c.apply(record: records("user", [said])) }
        return c
    }
    let one = "Which approach do you prefer?\n\n1. Add the index\n2. Cache the **result**"
    let c = chat(one, "Cache the result")
    #expect(c.chosen(1) == 1 && c.answered(1) == [Answered(choices: ["Add the index", "Cache the result"], pick: 1)])
    // The reply's own list is the one ticked, its item read as the choice is.
    let blocks = parseMarkdown(one)
    guard case let .list(_, _, items) = blocks.last! else { Issue.record("no list"); return }
    #expect(tick(items, c.answered(1)) == 1)
    // Words of the person's own are no pick; nor is anything before the next message.
    #expect(chat(one, "Neither, do both").answered(1).isEmpty && chat(one, nil).answered(1).isEmpty)
    // Several questions answered as one message, each with its pick.
    let two = "Two things.\n\nWhich database should I use?\n\n1. SQLite\n2. Postgres\n\nHow should users sign in?\n\n1. Sessions\n2. JWT"
    let qs = questionsOf(two)
    let s = chat(two, answersText(qs, ["Postgres", "Sessions"]))
    #expect(s.answered(1) == [Answered(choices: ["SQLite", "Postgres"], pick: 1), Answered(choices: ["Sessions", "JWT"], pick: 0)])
    let lists = parseMarkdown(two).compactMap { b -> [ListItem]? in if case let .list(_, _, i) = b { return i }; return nil }
    #expect(lists.map { tick($0, s.answered(1)) } == [1, 0])
    // A list that is not one of its questions is never ticked.
    #expect(tick(lists[0], [Answered(choices: ["Sessions", "JWT"], pick: 0)]) == nil)
}
