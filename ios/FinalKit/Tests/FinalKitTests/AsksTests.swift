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

// chat/questions.blood's `App.asking` (chat/questions_tests.blood's asking cases): what goes in the card and
// what stays as prose above it, the question's sentence never in both.
@Test func whatTheTranscriptShowsOfAQuestion() {
    let a = askingOf("I looked at both.\n\nWhich approach do you prefer?\n\n1. Rewrite the module\n2. Patch it")!
    #expect(a.prose == "I looked at both." && a.pages == [AskPage(question: "Which approach do you prefer?", choices: ["Rewrite the module", "Patch it"])])
    let b = askingOf("Three ways:\n\n- Cache\n- Batch\n\nWhich one should I take?")!
    #expect(b.prose == "Three ways:" && b.pages[0].question == "Which one should I take?" && b.pages[0].choices == ["Cache", "Batch"])
    let c = askingOf("Done. Which database should I use: SQLite or Postgres?")!
    #expect(c.prose == "Done." && c.pages == [AskPage(question: "Which database should I use: SQLite or Postgres?", choices: ["SQLite", "Postgres"])])
    let d = askingOf("Two things.\n\nWhich database?\n\n1. SQLite\n2. Postgres\n\nHow should users sign in?\n\n1. Sessions\n2. JWT")!
    #expect(d.prose == "Two things." && d.several.count == 2 && d.pages.map(\.question) == ["Which database?", "How should users sign in?"])
    #expect(askingOf("Should I proceed?") == nil && askingOf("Done.") == nil)
    #expect(chosenOf("Which one?\n\n1. A thing\n2. B thing", said: "B thing") == 1)
    // The Mac's samples: a list after its question, before it, "A or B?", several.
    let only = askingOf("Which approach do you prefer?\n\n1. Add the index\n2. Cache the result")!
    #expect(only.prose == "" && only.pages[0].question == "Which approach do you prefer?" && only.pages[0].choices == ["Add the index", "Cache the result"])
    let after = askingOf("The query scans the table.\n\n1. Add the index\n2. Cache the result\n\nWhich do you prefer?")!
    #expect(after.prose == "The query scans the table." && after.pages[0].question == "Which do you prefer?")
    let either = askingOf("The schema is ready. Which should I target: SQLite or Postgres?")!
    #expect(either.prose == "The schema is ready." && either.pages[0].choices == ["SQLite", "Postgres"])
    let steps = askingOf("Two things.\n\nWhich database should I use?\n\n1. SQLite\n2. Postgres\n\nHow should users sign in?\n\n1. Sessions\n2. JWT\n3. A magic link by email, which needs a mail provider set up first, and a domain")!
    #expect(steps.prose == "Two things." && steps.pages.count == 2 && steps.pages[1].choices.count == 3)
    // A question line over its list stays out of the prose; a bold one too.
    #expect(askingOf("How should I name it?\n- **final-ui**\n- **ui-kit**")!.prose == "")
    #expect(askingOf("The migration is ready. **Shall I run it now or later?**\n\n1. Now\n2. Later")!.prose == "The migration is ready.")
}

// chat/questions.blood's `without_question`: a paragraph loses the question it ends on.
@Test func aParagraphLosesTheQuestionItEndsOn() {
    #expect(withoutQuestion("I looked at both. Which one?", "Which one?") == "I looked at both.")
    #expect(withoutQuestion("Which one?", "Which one?") == nil)
    #expect(withoutQuestion("The migration is ready. **Shall I run it against staging?**", "Shall I run it against staging?") == "The migration is ready.")
    #expect(withoutQuestion("**Done.** **Shall I?**", "Shall I?") == "**Done.**")
    #expect(withoutQuestion("The config has `strict: false`. Is that intentional?", "Is that intentional?") == "The config has `strict: false`.")
    #expect(withoutQuestion("Two lines here.\nShould I go on?", "Should I go on?") == "Two lines here.")
    // Words it does not end on leave it as it is (a question cut at its length, another).
    #expect(withoutQuestion("Done. Should I go on?", "Should I stop?") == "Done. Should I go on?")
}

@Test func whetherAChatAsksIsReadAsItsTurnEndsAndFromItsRow() {
    let reply = #"{"type":"assistant","message":{"content":[{"type":"text","text":"Which one?\n\n1. A thing\n2. B thing"}]}}"#
    var c = Chat(id: "a", cwd: "/w")
    for line in [records("user", ["go"]), "claude\t" + reply, "claude\t" + #"{"type":"result","duration_ms":1000}"#] { c.apply(record: line) }
    #expect(c.asksAs == "Which one?" && c.asking?.ask.pages[0].choices == ["A thing", "B thing"])
    c.apply(record: records("user", ["B thing"]))
    #expect(c.asksAs == "" && c.asking == nil)
    // A row that says the chat asks nothing is the one reading: no choices drawn from the text.
    var d = Chat(id: "b", cwd: "/w")
    for line in [records("user", ["go"]), "claude\t" + reply, "claude\t" + #"{"type":"result","duration_ms":1000}"#, records("stopped", [""])] { d.apply(record: line) }
    #expect(d.asksAs == "" && d.asking == nil)
}

// chat/questions.blood's `App.asking` and `chosen_of` (chat/questions_tests.blood's answered-question cases):
// a card is live while the chat waits on it, then its record, its pick read from the transcript.
@Test func anAnsweredQuestionIsReadBackFromTheTranscript() {
    func chat(_ reply: String, _ said: String?, then: String? = nil) -> Chat {
        var c = Chat(id: "c", cwd: "/w")
        let r = #"{"type":"assistant","message":{"content":[{"type":"text","text":"# + "\(jsonString(reply))" + #"}]}}"#
        for line in [records("user", ["go"]), "claude\t" + r, "claude\t" + #"{"type":"result","duration_ms":1000}"#] { c.apply(record: line) }
        if let said { c.apply(record: records("user", [said])) }
        if let then {
            let t = #"{"type":"assistant","message":{"content":[{"type":"text","text":"# + "\(jsonString(then))" + #"}]}}"#
            for line in ["claude\t" + t, "claude\t" + #"{"type":"result","duration_ms":1000}"#] { c.apply(record: line) }
        }
        return c
    }
    let one = "Which approach do you prefer?\n\n1. Add the index\n2. Cache the **result**"
    let waiting = chat(one, nil)
    #expect(waiting.card(1)?.state == .live && waiting.card(1)?.pages[0].picked == nil)
    let c = chat(one, "Cache the result", then: "Cached.")
    #expect(c.chosen(1) == 1)
    let settled = c.card(1)!
    #expect(settled.state == .settled && settled.pages == [AskPage(question: "Which approach do you prefer?", choices: ["Add the index", "Cache the result"], picked: 1)])
    // The reply after it asks nothing: no card there.
    #expect(c.card(3) == nil)
    // Words of the person's own are no pick: the record has none checked.
    #expect(chat(one, "Neither, do both").card(1)?.pages[0].picked == nil && chat(one, "Neither, do both").card(1)?.state == .settled)
    // Several questions answered as one message, each with its pick.
    let two = "Two things.\n\nWhich database should I use?\n\n1. SQLite\n2. Postgres\n\nHow should users sign in?\n\n1. Sessions\n2. JWT"
    let qs = questionsOf(two)
    let s = chat(two, answersText(qs, ["Postgres", "Sessions"]))
    #expect(s.card(1)?.state == .settled && s.card(1)?.pages.map(\.picked) == [1, 0])
    #expect(chat(two, nil).card(1)?.state == .live)
    // Its answer on its way, the server's turn not begun: the card stays, and is no text for that moment.
    var sent = chat(two, nil)
    sent.busy = true; sent.waiting = true
    #expect(sent.setsOut && sent.card(1)?.state != nil && sent.card(1)?.state != .settled)
    sent.apply(record: records("user", [answersText(qs, ["Postgres", "Sessions"])]))
    #expect(!sent.setsOut && sent.card(1)?.state == .settled)
    // A reply that is not its turn's last, and one still streaming, have no card.
    var w = chat(one, nil)
    w.apply(record: records("user", ["go on"]))
    w.apply(record: "claude\t" + #"{"type":"assistant","message":{"content":[{"type":"text","text":"Which one?\n\n1. A\n2. B"}]}}"#)
    #expect(w.busy && w.card(w.items.count - 1) == nil)
}

// server/chats/chat_tests.blood's and chat/questions_tests.blood's wake cases: a turn the server starts (a
// schedule, an ended agent) leaves the question waiting, its card live, none picked until the person picks.
@Test func aTurnTheServerStartsKeepsTheQuestionThePersonHasNotAnswered() {
    let reply = #"{"type":"assistant","message":{"content":[{"type":"text","text":"Which dev server should stay running?\n\n1. 8080\n2. 8081"}]}}"#
    let said = #"{"type":"assistant","message":{"content":[{"type":"text","text":"The scheduled check passed."}]}}"#
    let done = "claude\t" + #"{"type":"result","duration_ms":1000}"#
    var c = Chat(id: "b", cwd: "/w")
    for line in [records("user", ["go"]), "claude\t" + reply, done, records("wake", ["Scheduled: Check the dev server"])] { c.apply(record: line) }
    #expect(c.asksAs == "Which dev server should stay running?" && c.woken)
    for line in ["claude\t" + said, done] { c.apply(record: line) }
    let asked = c.items.firstIndex { $0.kind == .assistant }!
    #expect(c.asksAs == "Which dev server should stay running?" && c.asking?.id == c.items[asked].id)
    #expect(c.card(asked)?.state == .live && c.chosen(asked) == nil)
    // A wake that is stopped or fails leaves it too.
    for line in [records("wake", ["Ended: Write the README"]), records("stopped", [""]), records("wake", ["Ended: Write the README"])] { c.apply(record: line) }
    c.fail("Codex stopped.", "")
    #expect(c.asksAs == "Which dev server should stay running?")
    // The person's pick answers it, read back after the wakes.
    for line in [records("user", ["8081"]), "claude\t" + #"{"type":"assistant","message":{"content":[{"type":"text","text":"Kept 8081."}]}}"#, done] { c.apply(record: line) }
    #expect(c.asksAs == "" && c.asking == nil && c.chosen(asked) == 1 && c.card(asked)?.state == .settled)
}

@Test func aCommandsFirstResultIsItsOwn() {
    var c = Chat(id: "a", cwd: "/w")
    c.apply(record: records("user", ["go"]))
    c.apply(.toolUse(id: "exec-9", description: "", command: "blood run", at: 0))
    c.apply(.toolResult(id: "exec-9", output: "The turn ended before this command did.", failed: false, at: 0))
    c.apply(.toolResult(id: "exec-9", output: "Exit code 143\nterminated", failed: true, at: 0))
    #expect(c.items[1].done && !c.items[1].failed && c.items[1].exit == 0 && c.items[1].output == "The turn ended before this command did.")
}
