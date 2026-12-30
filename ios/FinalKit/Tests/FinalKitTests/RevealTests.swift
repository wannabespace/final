import Testing
@testable import FinalKit

// chat/reveal_tests.blood's cases (2026-12-26), as the phone counts a reply's blocks.

private let step = 0.04, most = 4
private let hold = 10.0

/// Chat c1, its person asking and its reply `text`, still being written while `busy`.
private func replyChat(_ text: String, busy: Bool) -> Chat {
    var c = Chat(id: "c1", cwd: "/Users/x/proj")
    c.items = [Item(kind: .user, text: "go"), Item(kind: .assistant, text: text, done: !busy)]
    c.busy = busy
    return c
}

/// How many of the reply's blocks show now, and the first that fades in.
private func shows(_ r: Reveal, _ c: Chat, at now: Double = hold) -> (Int, Int) {
    let v = r.revealed(c, 1, revealCount(parseMarkdown(replyText(c, 1))), now: now)
    return (v.shown, v.fresh)
}

/// A dozen blocks of every kind, as a reply that lands whole.
private let twelve = "# Done\n\nOne paragraph.\n\n- a\n- b\n- c\n\n```\nx = 1\n```\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\n> quoted\n\n1. first\n2. second\n\n## Next\n\nLast one."

@Test func theBlockStillBeingWrittenIsHeldBack() {
    let r = Reveal(step: step, most: most)
    var c = replyChat("Para one.\n\nPara tw", busy: true)
    #expect(shows(r, c) == (1, 2))
    c.items[1].text = "Para one.\n\nPara two.\n\n- an item"
    #expect(shows(r, c).0 == 2)
    // A fence shows once it closes and what follows begins, never half written.
    c.items[1].text = "Intro.\n\n```\nlet x = 1"
    #expect(shows(r, c).0 == 1)
    c.items[1].text = "Intro.\n\n```\nlet x = 1\n```\n\nThen"
    #expect(shows(r, c).0 == 2)
    // Whole, it all shows.
    c.items[1].done = true
    #expect(shows(r, c).0 == 3)
}

@Test func blocksWholeTogetherComeAStepApartCapped() {
    #expect(cascade(0, 3, 0, most: most) == 1 && cascade(0, 3, 1, most: most) == 2 && cascade(0, 3, 2, most: most) == 3)
    #expect(cascadeSteps(2, 3, most: most) == 0 && cascade(2, 3, 0, most: most) == 3)
    #expect(cascadeSteps(0, 40, most: most) == most)
    #expect(cascade(0, 40, most - 1, most: most) == most && cascade(0, 40, most, most: most) == 40)
    // Never more than shows: a reply that came back shorter shows what it has.
    #expect(cascade(5, 3, 0, most: most) == 3)
}

@Test func aReplyLandingWholeCascadesInThenRests() {
    var r = Reveal(step: step, most: most)
    var c = replyChat("", busy: true)
    c.items.removeLast()
    r.notice(c, now: hold - step, lively: true)
    r.notice(c, now: hold, lively: true)
    c.items.append(Item(kind: .assistant, text: twelve, done: true))
    let n = revealCount(parseMarkdown(twelve))
    #expect(n >= 12)
    // Drawn before it is noticed, it shows nothing yet rather than all of it.
    #expect(shows(r, c, at: hold) == (0, 0))
    let moved = r.notice(c, now: hold + 0.001, lively: true)
    #expect(moved)
    #expect(shows(r, c, at: hold + 0.001) == (1, 0))
    #expect(shows(r, c, at: hold + 0.001 + step) == (2, 0))
    #expect(shows(r, c, at: hold + 0.001 + Double(most) * step) == (n, 0))
    // Played, it is gone.
    #expect(r.beat(hold + 0.001 + Double(most + 2) * step) == nil)
}

@Test func aReplyAlreadyThereShowsWhole() {
    // Opened with its reply in: the first look sees it whole, none fading.
    var a = Reveal(step: step, most: most)
    let c = replyChat(twelve, busy: false)
    a.notice(c, now: hold, lively: true)
    let n = revealCount(parseMarkdown(twelve))
    #expect(shows(a, c) == (n, n) && a.beat(hold) == nil)
    // Switched to mid-reply: what came shows whole; only what comes after fades in.
    var b = Reveal(step: step, most: most)
    b.notice(Chat(id: "c2", cwd: "/Users/x/proj"), now: hold, lively: true)
    var d = replyChat("One.\n\nTwo.\n\nThr", busy: true)
    b.notice(d, now: hold + step, lively: true)
    #expect(shows(b, d, at: hold + step) == (2, 2))
    d.items[1].text = "One.\n\nTwo.\n\nThree.\n\nFo"
    b.notice(d, now: hold + 2 * step, lively: true)
    #expect(shows(b, d, at: hold + 2 * step) == (3, 2))
}

@Test func notLivelyBlocksShowWholeAsTheyCome() {
    // Scrolled up, in the background or under Reduce Motion: `lively` is false.
    var r = Reveal(step: step, most: most)
    var c = replyChat("", busy: true)
    c.items.removeLast()
    r.notice(c, now: hold, lively: false)
    c.items.append(Item(kind: .assistant, text: twelve, done: true))
    r.notice(c, now: hold + 0.001, lively: false)
    let n = revealCount(parseMarkdown(twelve))
    #expect(shows(r, c, at: hold + 0.001) == (n, n))
}

@Test func earlierTurnsComingInStartNoCascade() {
    var r = Reveal(step: step, most: most)
    var c = replyChat("One.\n\nTwo.", busy: false)
    c.earlier = 3
    r.notice(c, now: hold, lively: true)
    // A page of earlier turns goes above: its reply's place moves, and nothing fades.
    c.earlier = 0
    c.items.insert(contentsOf: [Item(kind: .user, text: "before"), Item(kind: .assistant, text: "Old.\n\nOlder.", done: true)], at: 0)
    r.notice(c, now: hold + step, lively: true)
    let v = r.revealed(c, 3, 2, now: hold + step)
    #expect(v.shown == 2 && v.fresh == 2)
}

@Test func aListComesInAnItemAtATime() {
    let blocks = parseMarkdown("Intro.\n\n- a\n- b\n- c\n\nEnd.")
    #expect(revealCount(blocks) == 5)
    let three = revealPrefix(blocks, 3)
    #expect(three.count == 2)
    if case let .list(_, _, items) = three[1] { #expect(items.count == 2) } else { Issue.record("no list") }
    #expect(revealPrefix(blocks, 5) == blocks && revealPrefix(blocks, 0).isEmpty)
}

// chat/growing_turn_tests.blood's case: a long paragraph being written shows its whole sentences as a block.
@Test func aLongParagraphBeingWrittenShowsItsWholeSentencesAsABlock() {
    let long = "This sentence is long enough on its own to run past the early mark, with words that go on and on. And a second one that keeps going for a while too, as a paragraph does. Third"
    var c = replyChat("Head.\n\n" + long, busy: true)
    let text = replyText(c, 1)
    #expect(text.hasSuffix("as a paragraph does. "))
    #expect(wholeBlocks(c, 1, revealCount(parseMarkdown(text))) == 2)
    c = replyChat("Head.\n\nA short one. Still", busy: true)
    #expect(wholeBlocks(c, 1, revealCount(parseMarkdown(replyText(c, 1)))) == 1)
}
