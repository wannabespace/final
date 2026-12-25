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
    #expect(p.kidDetail(p.chat("k2")!) == "fix")
    #expect(p.kidDetail(p.chat("k4")!) == "w · boom")
    #expect(!p.kidsSpread("b"))
    p.interrupt("k2"); p.receive("k2\t" + record("stopped", ""))
    p.interrupt("k5"); p.receive("k5\t" + record("stopped", ""))
    #expect(p.kidsLabel("b") == "5 agents")
    #expect(Project(machine: p.machine, path: "/w").kidsLabel("b") == "")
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
    #expect(botOpening(b, machine: "mini", notes: "") == "I'm Juno, and I work in final on mini. Give me a task and I'll start agents on it and come back with what they did; I can also run it on a schedule. I keep notes in my own folder.")
    #expect(botOpening(b, machine: "mini", notes: " Be brief ").hasSuffix("I keep notes in my own folder, starting with your instructions."))
    b.bot = "  "
    #expect(botOpening(b, machine: "mini", notes: "").hasPrefix("I'm \(spriteName(42)), and"))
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
