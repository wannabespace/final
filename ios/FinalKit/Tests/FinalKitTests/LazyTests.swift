import Testing
import Foundation
@testable import FinalKit

/// A `list` line as server/chats/records.blood's `list_line` writes it: the row of a chat whose last turn
/// failed, unseen, with its meter.
private let row = "w-3\tlist\t\"/w\"\t\"Fix the login\"\t\"claude-opus-4-5\"\t\"claude-opus-4-5-20251101\"\t\"\"\t\"0\"\t\"\"\t\"\"\t\"1700000000000000000\"\t\"1690000000000000000\"\t\"\"\t\"yes\"\t\"yes\"\t\"7\"\t\"error\"\t\"Failed: boom\"\t\"2\"\t\"5000\"\t\"200000\"\t\"1200\"\t\"800\"\t\"9000\"\t\"4000\"\t\"3\"\t\"0.41\"\t\"yes\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\""

@MainActor private func project() -> Project { Project(machine: Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), path: "/w") }

private func claude(_ json: String) -> String { "claude\t" + json }

@Test func aListRecordIsTheRowAlone() {
    var c = Chat(id: "w-3", cwd: "")
    c.apply(record: fields(row, 2)[1])
    #expect(!c.whole && c.items.isEmpty && c.count == 7 && !c.blank)
    #expect(c.cwd == "/w" && c.title == "Fix the login" && c.pick == "claude-opus-4-5")
    #expect(c.unread && !c.busy && c.failed && c.hasAsked && c.kidState == "failed")
    #expect(c.ended == "Failed: boom")
    #expect(c.active == Date(timeIntervalSince1970: 1_700_000_000) && c.started == Date(timeIntervalSince1970: 1_690_000_000))
    #expect(c.meter.turns == 2 && c.meter.context == 5000 && c.meter.window == 200000 && c.meter.tokens == 1200 && c.meter.cached == 800)
    #expect(c.meter.priced && c.meter.cost == 0.41 && c.meter.ms == 9000)
    // The question its turn ended asking.
    #expect(c.asksAs == "")
    var q = Chat(id: "w-4", cwd: "")
    q.apply(record: fields(row.replacingOccurrences(of: "\"yes\"\t\"\"\t\"\"\t\"\"\t\"\"\t\"\"", with: "\"yes\"\t\"Want me to open a pull request?\"\t\"\"\t\"\"\t\"\"\t\"\""), 2)[1])
    #expect(q.asksAs == "Want me to open a pull request?")
    // Too few parts: a broken record changes nothing.
    var d = Chat(id: "x", cwd: "/w")
    d.apply(record: records("list", ["/w", "t"]))
    #expect(d.whole && d.title == "New chat")
}

@MainActor @Test func aChatOnScreenAsksForItsLogOnce() {
    let p = project()
    p.receive(row)
    #expect(p.chats.count == 1 && p.chats[0].machine == "ssh://u@h" && p.chats[0].address == "ssh://u@h/w")
    p.show("w-3")
    p.show("w-3")
    #expect(p.outbox.filter { $0 == "open\tw-3\n" }.count == 1)
    #expect(p.outbox.contains("read\tw-3\n"))
}

@MainActor @Test func anOpenedChatsLogComesBetweenOpenAndShown() {
    let p = project()
    var ended = 0
    p.finished = { _ in ended += 1 }
    p.receive(row)
    p.receive("w-3\topen\t\"\"")
    #expect(!p.chats[0].whole && !p.chats[0].blank)
    for rec in [records("user", ["Fix the login"]), claude(#"{"type":"assistant","message":{"content":[{"type":"text","text":"Done."}]}}"#), claude(#"{"type":"result","duration_ms":1000}"#), records("user", ["Again"]), records("fail", ["boom", ""])] {
        p.receive("w-3\t" + rec)
    }
    p.receive("w-3\t" + record("earlier", "4"))
    p.receive(row)
    #expect(!p.chats[0].whole && p.chats[0].items.count == 4 && p.chats[0].meter.window == 200000)
    p.receive("w-3\t" + record("shown", ""))
    let c = p.chats[0]
    #expect(c.whole && c.earlier == 4 && c.items.map(\.kind) == [.user, .assistant, .user, .error] && c.failed)
    // A log opened is not a turn ending now: no banner.
    #expect(ended == 0)
}

@MainActor @Test func earlierTurnsGoBeforeWithoutMovingWhatIsHeld() {
    let p = project()
    p.receive("w-3\t" + records("user", ["late"]))
    p.receive("w-3\t" + record("earlier", "2"))
    let held = p.chats[0].items.map(\.id)
    p.more("w-3")
    p.more("w-3")
    #expect(p.outbox.filter { $0.hasPrefix("page\t") } == [records("page", ["w-3", "2"]) + "\n"])
    #expect(p.paging("w-3"))
    p.receive("w-3\t" + record("page", ""))
    p.receive("w-3\tbefore\t" + records("user", ["first"]))
    p.receive("w-3\tbefore\t" + claude(#"{"type":"assistant","message":{"content":[{"type":"text","text":"One."}]}}"#))
    p.receive("w-3\t" + record("paged", "0"))
    let c = p.chats[0]
    #expect(c.earlier == 0 && !p.paging("w-3"))
    #expect(c.items.map(\.text) == ["first", "One.", "late"])
    #expect(Array(c.items.map(\.id).suffix(held.count)) == held)
    #expect(Set(c.items.map(\.id)).count == 3)
    // All of them, for the top.
    p.receive("w-3\t" + record("earlier", "5"))
    p.more("w-3", all: true)
    #expect(p.outbox.last == records("page", ["w-3", "5", "all"]) + "\n")
}

@MainActor @Test func theServerFindsWhatThisDeviceDoesNotHold() {
    let p = project()
    p.receive(row)
    #expect(!p.matches(p.chats[0], "token"))
    #expect(p.looking("token"))
    p.ready = true
    #expect(p.looking("token"))
    p.search("token")
    p.search("token")
    #expect(p.outbox.filter { $0 == record("find", "token") + "\n" }.count == 1)
    p.receive(records("lines", ["token", "w-3", "…the Token expired"]))
    p.receive(records("found", ["token", "w-3"]))
    #expect(p.foundIn(p.chats[0], "token") == "…the Token expired" && p.foundIn(p.chats[0], "login").isEmpty && p.foundIn(p.chats[0], "toke").isEmpty)
    #expect(p.matches(p.chats[0], "token") && p.matches(p.chats[0], "LOGIN"))
    #expect(!p.looking(" token") && p.looking("pelican"))
    p.receive(records("found", ["pelican"]))
    #expect(!p.looking("pelican") && p.looking("heron"))
    p.state = .failed("No answer", lasting: false)
    #expect(!p.looking("heron"))
    var c = Chat(id: "h", cwd: "/w")
    c.apply(record: records("user", ["About the Token"]))
    #expect(p.matches(c, "token") && !p.matches(c, "nothing"))
    c.apply(record: records("user", ["Then the **Другий** `one`"]))
    c.name = "Named"
    #expect(p.foundIn(c, "другий") == "Then the Другий one" && p.foundIn(c, "named").isEmpty)
}

@MainActor @Test func aChatAtRestIsCompacted() {
    let p = project()
    for l in ["c\tuser\t\"go\"", "c\tclaude\t" + #"{"type":"assistant","message":{"usage":{"context_tokens":3000},"content":[{"type":"text","text":"Done."}]}}"#] { p.receive(l) }
    #expect(!p.canCompact("c"))
    p.receive("c\tclaude\t" + #"{"type":"result","result":"Done."}"#)
    #expect(p.canCompact("c"))
    p.compact("c")
    #expect(p.outbox.last == "compact\tc\n")
}

@MainActor @Test func theStoresNoteShowsTillClosed() {
    let p = project()
    p.receive(records("store", ["It was restored from its copy."]))
    #expect(p.note == "It was restored from its copy.")
    p.closeNote()
    #expect(p.note.isEmpty && p.outbox.last == "store\tseen\n")
}

/// What a real server (this repo's `final --attach`, a scratch home with a 40-turn chat) sent a
/// phone that said `build`, `store` and `hello`, then `open` and `page` for 10 turns: Fixtures/open-paged.txt.
@MainActor @Test func aRealServersLinesOpenAndPageAChat() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/open-paged.txt")
    let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
    let p = Project(machine: Machine(remote: Remote(address: "ssh://u@h")!, provider: .ssh), path: "/p")
    var ended = 0
    p.finished = { _ in ended += 1 }
    let id = "1798100000000000000-9"
    // The rows alone, up to the open.
    let open = lines.firstIndex(of: id + "\topen\t\"\"")!
    for l in lines[..<open] { p.receive(l) }
    p.settle()
    #expect(p.chats.count == 2 && p.chats.allSatisfy { !$0.whole } && p.found)
    let row = p.chat(id)!
    #expect(row.title == "Forty steps through the modules" && row.count == 80 && row.meter.turns == 40 && row.ended == "Step 40 is fine. Module 40 passes its checks.")
    #expect(p.chat("1798119249663953000-2")?.meter.priced == true)
    let paging = lines.firstIndex(of: id + "\tpage\t\"\"")!
    for l in lines[open..<paging] { p.receive(l) }
    var c = p.chat(id)!
    #expect(c.whole && c.earlier == 10 && c.items.filter { $0.kind == .user }.count == 30 && c.meter.turns == 40)
    #expect(c.items.first?.text == "Step 11: check the module number 11" && !c.unread)
    let held = c.items.map(\.id)
    p.more(id)
    for l in lines[paging...] { p.receive(l) }
    c = p.chat(id)!
    #expect(c.earlier == 0 && c.items.filter { $0.kind == .user }.count == 40 && c.items.first?.text == "Step 1: check the module number 1")
    #expect(Array(c.items.map(\.id).suffix(held.count)) == held)
    #expect(ended == 0)
}

@Test func aWakeIsActivity() {
    #expect(lively(records("wake", ["Scheduled: x"])))
    #expect(containsFolded("Héllo World", "WORLD") && !containsFolded("ab", "abc"))
    #expect(containsFolded("Виправ Збірку", "збірку") && containsFolded("Résumé", "resume") && containsFolded("Re\u{301}sume\u{301}", "RÉSUMÉ") && containsFolded("Ёлка", "елка") && !containsFolded("йод", "иод"))
    let far = foundLine("The words before it go on for a good while and then the needle, " + String(repeating: "and more ", count: 40), Wanted("needle"))
    #expect(far.hasPrefix("…") && far.hasSuffix("…") && far.count <= 122 && far.contains("needle"))
    #expect(foundLine("one\n- a **Needle** in `hay`\ntwo", Wanted("needle")) == "a Needle in hay" && foundLine("see **bold** here", Wanted("**bold")) == "see **bold** here")
    #expect(firstNumber(#""12""#) == 12 && firstNumber("x") == 0)
}
