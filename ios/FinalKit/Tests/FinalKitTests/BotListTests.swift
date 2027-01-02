import Testing
import Foundation
@testable import FinalKit

@MainActor private func board() -> Project {
    let p = Project(machine: Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), path: "/w")
    p.receive("b\t" + records("bot", ["Juno", "42"]))
    p.receive("b\t" + records("user", ["Ship it"]))
    func kid(_ id: String, _ cwd: String, _ recs: [String]) {
        p.receive(id + "\t" + records("parent", ["b"]))
        p.receive(id + "\t" + records("place", [cwd]))
        for r in recs { p.receive(id + "\t" + r) }
    }
    let done = "claude\t" + #"{"type":"result","duration_ms":1000}"#
    kid("k1", "/w", [records("user", ["old one"]), done, record("read", "")])
    kid("k2", "/w.worktrees/fix", [records("user", ["working one"])])
    kid("k3", "/w", [records("user", ["ended unseen"]), done])
    kid("k4", "/w", [records("user", ["failed unseen"]), records("fail", ["boom", ""])])
    kid("k5", "/w", [records("user", ["second working"])])
    return p
}

@MainActor @Test func aBotsAgentsListAsTheMacOrdersIt() {
    let p = board()
    #expect(p.kidsNow("b").map(\.id) == ["k2", "k5", "k4", "k3", "k1"])
    #expect(p.kidsLabel("b") == "2 working")
    // Under its row: what works and what failed unseen; one that ended well is its bot's news.
    #expect(p.under("b").map(\.id) == ["k2", "k4", "k5"])
    p.watching = "k1"
    #expect(p.under("b").map(\.id) == ["k1", "k2", "k4", "k5"])
    // Shut, the bot's row says what needs the person, and nothing of one that ended well.
    #expect(p.carried("b") == ("1 failed", true))
    #expect(!unfolded("", "b") && folding("a", "b") == "a,b" && unfolded("a,b", "b") && folding("a,b", "b") == "a")
    #expect(p.kidDetail(p.chat("k2")!) == "fix")
    #expect(p.kidDetail(p.chat("k4")!) == "w" && p.chat("k4")!.kidLast == "boom")
    #expect(!p.kidsSpread("b"))
    p.interrupt("k2"); p.receive("k2\t" + record("stopped", ""))
    p.interrupt("k5"); p.receive("k5\t" + record("stopped", ""))
    #expect(p.kidsLabel("b") == "5 subagents")
    // Where they work goes without saying while each works where the bot does.
    p.chats.removeAll { $0.id == "k2" }
    #expect(p.kidDetail(p.chat("k4")!) == "")
    // A row not opened here says how its last turn ended.
    var row = Chat(id: "r", cwd: "/w")
    row.takeList(["/w", "Lint", "", "", "", "0", "b", "", "0", "0", "", "yes", "yes", "2", "", "Done: lint is clean"] + Array(repeating: "0", count: 9) + ["", "", "", "", "", "", "", "", "", ""])
    #expect(!row.whole && row.kidLast == "Done: lint is clean")
    #expect(Project(machine: p.machine, path: "/w").kidsLabel("b") == "")
}

// The twins of server/bots/subagents_tests.blood's notice and row, and of `kids_sum`.
@MainActor @Test func whatAnAgentStartedInATurnIsOneNoticeWithEachAsItStands() {
    let p = board()
    p.receive("b\t" + records("noted", ["spawn", "k1", "One"]))
    p.receive("b\t" + records("noted", ["spawn", "k2", "Two"]))
    let it = p.chat("b")!.items.last!
    #expect(it.detail == "spawn" && it.callID == "k1 k2" && it.text == "Started: One, Two")
    #expect(p.kidsFrom(it).map(\.id) == ["k2", "k1"])
    #expect(p.kidsSum(p.kidsFrom(it)) == ("1 working, 1 done", false))
    p.receive("k2\t" + records("noted", ["sent", "k1", "Message sent: One", "to One: which table?"]))
    #expect(p.chat("k2")!.wrote == "to One: which table?")
    // One not opened here says both by its row.
    var fields = Array(repeating: "", count: listFields)
    fields[10] = "yes"; fields[32] = "Run the tests"; fields[33] = "to One: hi"
    var row = Chat(id: "r", cwd: "/w")
    row.takeList(fields)
    #expect(row.kidNow == "Run the tests" && row.wrote == "to One: hi")
}

// The twin of bots/bots.blood's `App.needs_you` (and the rows of sidebar/sidebar.blood that say it).
@MainActor @Test func needsYouIsTheMacsOneRuleForBotsAndChats() {
    let p = board()
    let done = "claude\t" + #"{"type":"result","duration_ms":1000}"#
    let ask = "claude\t" + #"{"type":"assistant","message":{"content":[{"type":"text","text":"Which one?\n\n1. A thing\n2. B thing"}]}}"#
    let tell = "claude\t" + #"{"type":"assistant","message":{"content":[{"type":"text","text":"Done: the tests pass."}]}}"#
    // A plain chat that ended asking needs the person until it is answered, seen or not.
    for r in [records("user", ["go"]), ask, done] { p.receive("q\t" + r) }
    #expect(p.needsYou(p.chat("q")!))
    p.receive("q\t" + record("read", ""))
    #expect(p.needsYou(p.chat("q")!) && !p.chat("q")!.unread)
    // One that only finished is news, not a question.
    for r in [records("user", ["go"]), tell, done] { p.receive("t\t" + r) }
    #expect(p.chat("t")!.unread && !p.needsYou(p.chat("t")!))
    // A chat not opened says it from its row (the list record's question).
    var row = Chat(id: "r", cwd: "/w")
    row.unread = true
    row.asksAs = "Shall I retry?"
    p.chats.append(row)
    #expect(p.needsYou(p.chat("r")!))
    // A bot whose agents still work waits on them; when they are done and it ended unseen, it needs you.
    p.receive("b\t" + done)
    #expect(p.chat("b")!.unread && !p.needsYou(p.chat("b")!) && p.botState(p.chat("b")!).0 == .waiting)
    for k in ["k2", "k5"] { p.interrupt(k); p.receive(k + "\t" + record("stopped", "")) }
    #expect(p.needsYou(p.chat("b")!) && p.botState(p.chat("b")!).0 == .needsYou)
    // While it works, nothing needs you.
    p.receive("q\t" + records("user", ["again"]))
    #expect(!p.needsYou(p.chat("q")!))
}

@MainActor @Test func aNewBotOutlivesANewLink() {
    let p = Project(machine: Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), path: "/w")
    p.receive("old\t" + records("user", ["hi"]))
    let id = p.newBot(7)
    p.rejoin()
    #expect(p.chats.map(\.id) == [id] && p.chat(id)?.isBot == true)
}

@Test func aNewBotSpeaksFirstInTheMacsWords() {
    var b = Chat(id: "n", cwd: "/Users/me/final")
    b.seed = 42
    b.bot = "Juno"
    #expect(botOpening(b, machine: "mini") == "I'm Juno, working in final on mini. Give me a task; when it calls for it, I can start subagents and run things on a schedule. I keep notes in my own folder.")
    b.bot = "  "
    #expect(botOpening(b, machine: "mini").hasPrefix("I'm \(spriteName(42)), working"))
    b.folders = ["/a", "/b"]
    #expect(b.foldersLabel == "final +2")
}

@Test func aBotsFoldersChangeAsTheMacsFoldersAfter() {
    var b = Chat(id: "b", cwd: "/w/a"); b.bot = "Pip"; b.folders = ["/w/b"]
    #expect(b.folders(after: .first, "/w/b") == ["/w/b", "/w/a"])
    #expect(b.folders(after: .first, "/w/a") == nil)
    #expect(b.folders(after: .add, "/w/c") == ["/w/a", "/w/b", "/w/c"])
    #expect(b.folders(after: .add, "/w/b") == nil)
    #expect(b.folders(after: .remove, "/w/a") == ["/w/b"])
    b.folders = []
    #expect(b.folders(after: .remove, "/w/a") == nil)
    b.folders = (1..<8).map { "/w/\($0)" }
    #expect(b.folders(after: .add, "/w/9") == nil)
}

@MainActor @Test func aStartedBotsFoldersGoWholeAndItsSchedulesByNumber() {
    let p = Project(machine: Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), path: "/w")
    p.receive("b\t" + records("bot", ["Pip", "7"]))
    p.receive("b\t" + records("place", ["/w/a"]))
    p.receive("b\t" + records("user", ["hi"]))
    p.receive("b\t" + records("folders", ["/w/b"]))
    p.receive("b\tschedules\t\"at 2026-12-25 14:52\"\t\"Look at the queue\"\t\"1798203120000000000\"\t\"1798201329472982000\"\t\"0\"\t\"2026-12-25 14:52\"")
    p.botFolder("b", .add, "/w/c")
    #expect(p.outbox.last == records("folders\tb", ["/w/a", "/w/b", "/w/c"]) + "\n")
    p.unschedule("b", 0)
    #expect(p.outbox.last == "unschedule\tb\t1\n")
    p.receive("b\t" + records("refused", ["there is no schedule 1"]))
    #expect(p.refused["b"] == "there is no schedule 1")
    p.receive("b\tscheduled")
    #expect(p.refused["b"] == nil)
    // A new first folder waits while it works.
    p.receive("b\t" + records("queued", ["more"]))
    let n = p.outbox.count
    if p.chat("b")?.busy == true {
        p.botFolder("b", .first, "/w/b")
        #expect(p.outbox.count == n)
    }
    // A new bot's are its own until it is made, then sent after it.
    let id = p.newBot(3)
    p.botFolder(id, .add, "/w/d")
    #expect(p.chat(id)?.places == ["/w", "/w/d"])
    p.send(id, text: "go")
    #expect(p.outbox.contains(records("folders\t\(id)", ["/w", "/w/d"]) + "\n"))
}


// An agent renamed is its `bot` record again, its seed and place kept; an empty or unchanged name says nothing.
@MainActor @Test func anAgentRenamedKeepsItsSeedAndPlace() {
    let p = Project(machine: Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), path: "/w")
    p.receive("b\t" + records("bot", ["Pip", "7"]))
    p.receive("b\t" + records("place", ["/w/a"]))
    p.receive("b\t" + records("user", ["hi"]))
    let cwd = p.chat("b")!.cwd
    p.rename("b", "  Atlas ")
    #expect(p.outbox.last == records("bot\tb\t\(cwd)", ["Atlas", "7"]) + "\n")
    #expect(p.chat("b")?.title == "Atlas" && p.chat("b")?.seed == 7 && p.chat("b")?.cwd == cwd)
    let n = p.outbox.count
    p.rename("b", "   ")
    p.rename("b", "Atlas")
    #expect(p.outbox.count == n && p.chat("b")?.title == "Atlas")
}

// The twin of chat/subagent_questions_tests.blood: a subagent's question in its agent's chat.
@MainActor @Test func aSubagentsQuestionWaitsInItsAgentsChatAndIsAnsweredThere() {
    let p = Project(machine: board().machine, path: "/w")
    let done = "claude\t" + #"{"type":"result","duration_ms":1000}"#
    var kid = Chat(id: "k", cwd: "/w")
    kid.parent = "b"; kid.name = "Drop the column"; kid.asksAs = "Drop it or keep it?"
    p.chats = [Chat(id: "b", cwd: "/w"), kid]
    let asked = ["k:9", "waits", "", "", "Drop it or keep it?", "Drop it or keep it?", "Drop it\nKeep it"]
    p.receive("b\t" + records("bot", ["Iris", "7"]))
    p.receive("b\t" + records("wake", ["Asked: Drop the column", "", "p", "", "k:9"]))
    p.receive("b\t" + records("asks", asked))
    #expect(!p.needsYou(p.chat("b")!))
    p.receive("b\t" + done)
    let ask = p.chat("b")!.asks[0]
    #expect(p.chat("b")!.items[0].callID == "k:9" && p.takes(ask) && ask.card(live: true).state == .live && ask.qs[0].choices == ["Drop it", "Keep it"])
    // The agent's chat needs the person, not the subagent's, and says what is asked.
    #expect(p.needsYou(p.chat("b")!) && !p.needsYou(p.chat("k")!) && p.asksNow(p.chat("b")!) == "Drop the column asks: Drop it or keep it?")
    // Answered here, it takes no second answer while the first is on its way.
    p.send("k", text: "Keep it")
    #expect(!p.takes(ask) && !p.needsYou(p.chat("b")!))
    p.receive("b\t" + records("asks", ["k:9", "person", "Keep it", "1"] + asked[4...]))
    let settled = p.chat("b")!.asks[0]
    #expect(p.chat("b")!.asks.count == 1 && settled.card(live: false).pages[0].picked == 1 && settled.answered(by: "Iris") == "You answered")
    p.receive("b\t" + records("asks", ["k:9", "agent", "Rename it", ""] + asked[4...]))
    #expect(p.chat("b")!.asks[0].answered(by: "Iris") == "Iris answered: Rename it")
    // Its agent's answer, in the subagent's own chat, checks the choice it picked.
    var own = Chat(id: "o", cwd: "/w")
    for r in [records("user", ["go"]), "claude\t" + #"{"type":"assistant","message":{"content":[{"type":"text","text":"Drop it or keep it?\n\n1. Drop it\n2. Keep it"}]}}"#, done, records("user", ["[final] From Iris (b), the agent that started you; 1 of 8 messages up or across since a person spoke:\n\nKeep it"])] { own.apply(record: r) }
    #expect(own.chosen(1) == 1)
}

/// A subagent's files are on its own machine: by the phone's own link while it has one, else through the machine that lists it.
@MainActor @Test func aSubagentsFilesAreOnItsOwnMachine() {
    let here = Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), mini = Machine(remote: Remote(address: "ssh://mini")!, provider: .ssh)
    let p = Project(machine: here, path: "/w"), k = Chat(id: "k", cwd: "ssh://mini/w.worktrees/a")
    #expect(p.holder(Chat(id: "c", cwd: "/w")) === here && p.holder(Chat(id: "c", cwd: "ssh://u@h/w")) === here)
    let far = p.holder(k)
    #expect(far.door === here && far.id == "ssh://mini" && far.name == "mini" && p.holder(k) === far)
    // One only its agent's machine reaches is named for itself, and had the same way.
    let orb = p.holder(Chat(id: "o", cwd: "through://me@studio!dev@orb/w"))
    #expect(orb.door === here && orb.id == "through://me@studio!dev@orb" && orb.name == "dev")
    p.linkedTo = { $0 == mini.id ? mini : nil }
    #expect(p.holder(k) === mini)
}
