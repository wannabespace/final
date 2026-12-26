import Testing
@testable import FinalKit

// The twin of lib/sentences_tests.blood: the same cases, the same byte offsets.
@Suite struct SentencesTests {
    @Test func wholeSentencesShowTheOneBeingWrittenHeldBack() {
        #expect(sentencesEnd("") == 0)
        #expect(sentencesEnd("No end mark at all") == 0)
        #expect(sentencesEnd("One. Two") == 5)
        #expect(sentencesEnd("One. Two.") == 5)
        #expect(sentencesEnd("One. Two. ") == 5)
        #expect(sentencesEnd("One! Two? Three") == 10)
        #expect(sentencesEnd("Wait... Then") == 8)
        #expect(sentencesEnd("Wait… Then") == 8)
    }

    @Test func abbreviationsFileNamesAndNumbersEndNoSentence() {
        #expect(sentencesEnd("Use e.g. the file app.toml") == 0)
        #expect(sentencesEnd("That is, i.e. this one. Next") == 24)
        #expect(sentencesEnd("Read README.md and lib.rs then") == 0)
        #expect(sentencesEnd("The README.md. Next") == 15)
        #expect(sentencesEnd("Version 1.5 of it") == 0)
        #expect(sentencesEnd("Steps: 1. read 2. write") == 0)
        #expect(sentencesEnd("In 2024. Then") == 9)
        #expect(sentencesEnd("Made in the U.S. Then") == 0)
        #expect(sentencesEnd("Well… maybe") == 0)
    }

    @Test func quotesAndBracketsAfterAMarkBelongToItsSentence() {
        #expect(sentencesEnd("He said \"first.\" Then") == 17)
        #expect(sentencesEnd("I'll list \"first\". Then") == 19)
        #expect(sentencesEnd("(As it was.) Now") == 13)
        #expect(sentencesEnd("It is **done.** Next") == 16)
    }

    @Test func nonLatinText() {
        #expect(sentencesEnd("Все гаразд. Тепер перевірю") == 21)
        #expect(sentencesEnd("Все гаразд. тепер") == 0)
        #expect(sentencesEnd("好的。现在") == 9)
        #expect(sentencesEnd("好的。") == 0)
    }

    @Test func aLineIsWholeAtItsNewline() {
        #expect(sentencesEnd("```sh\nls -la\necho hi") == 13)
        #expect(sentencesEnd("- one\n- two") == 6)
        #expect(sentencesEnd("First part\n\nSecond") == 12)
        #expect(sentencesEnd("Ends here.\nNext") == 11)
    }

    @Test func theTailShowsOnceTheStreamPausesOrRunsLong() {
        #expect(released("Still going on and", quiet: false) == 0)
        #expect(released("Still going on and", quiet: true) == 15)
        #expect(released("Still going on and wri", quiet: true) == 19)
        #expect(released("Done. And the rest", quiet: true) == 14)
        #expect(released("Done. And the rest ", quiet: true) == 19)
        let s = String(repeating: "Word ", count: 40)
        #expect(released(s, quiet: false) == 160)
        #expect(released("A whole one. " + s, quiet: false) == 13 + 160)
        var at = 0, grown = ""
        for c in ["I'm reading, e.g. ", "the file 1.", "5 of it. The", " README.md says", " more… Next one"] {
            grown += c
            let r = released(grown, quiet: false)
            #expect(r >= at)
            at = r
        }
        #expect(at == 65)
    }

    @Test func aLongParagraphShowsItsWholeSentencesAShortOneWaits() {
        let short = "First block.\n\nA short one. Still"
        #expect(earlyCut(short) == short.utf8.count)
        let p = "This sentence is long enough on its own to run past the early mark, with words that go on and on. And a second one that keeps going for a while too, as a paragraph does. Third"
        let text = "Head.\n\n" + p
        #expect(earlyCut(text) == 7 + sentencesEnd(p))
        #expect(earlyCut(text) < text.utf8.count)
        #expect(earlyCut("- " + p) == p.utf8.count + 2)
        #expect(earlyCut("```\n" + p) == p.utf8.count + 4)
        #expect(earlyCut("# " + p) == p.utf8.count + 2)
    }

    @Test func aLongParagraphEndedOnANewlineStaysShownUntilTheNextBlockComes() {
        let p = "This sentence is long enough on its own to run past the early mark, with words that go on and on. And a second one that keeps going for a while too, as a paragraph does."
        let text = "Head.\n\n" + p, n = text.utf8.count
        #expect(earlyCut(text) == n)
        #expect(earlyCut(text + "\n") == n)
        #expect(earlyCut(text + "\nMore") == n + 1)
        #expect(earlyCut(text + "\n- item") == n + 7)
        #expect(earlyCut(text + "\n\n- item") == n)
        // Closed by a blank line, a paragraph is whole before the next block starts.
        #expect(earlyCut(text + "\n\n") == n)
        #expect(earlyCut("Head.\n\nShort one.\n\n") == 17)
        #expect(earlyCut("- one\n- two\n\n") == 13)
        #expect(earlyCut("```\ncode\n\n") == 10)
        #expect(earlyCut("```\ncode\n```\n\n") == 14)
        // The first line of the next block, which may make no block yet, leaves it whole too.
        #expect(earlyCut(text + "\n\n- ") == n)
        #expect(earlyCut(text + "\n\n# He") == n)
        #expect(earlyCut("- one\n\n- tw") == 11)
        #expect(earlyCut(text + "\n\n- a\n- b") == n + 9)
    }
}
