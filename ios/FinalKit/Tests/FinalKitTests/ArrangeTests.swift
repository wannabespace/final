import Foundation
import Testing
@testable import FinalKit

@Test func theArrangementReadsAndWritesAsTheMacKeepsIt() {
    #expect(Arrangement().text == "date active show=model,time,place")
    let a = Arrangement("place created show=time chats=shut")
    #expect(a.group == .place && a.created && !a.showModel && a.showTime && !a.showPlace)
    #expect(a.text == "place created show=time")
    // A word it does not know leaves that choice as it is.
    #expect(Arrangement("sideways").text == Arrangement().text)
}

@Test func aRowSaysWhereItIsFromAsTheMacsRowMetaDoes() {
    var a = Chat(id: "a", cwd: "/w/r"); a.machine = "ssh://mini"; a.apply(record: records("user", ["hi"]))
    var b = Chat(id: "b", cwd: "/w/r.worktrees/fix"); b.machine = "ssh://mini"; b.apply(record: records("user", ["hi"]))
    var c = Chat(id: "c", cwd: "/w/site"); c.machine = "ssh://mini"; c.apply(record: records("user", ["hi"]))
    let shown = Arrangement()
    // One start (a worktree counts with its repository): only a worktree says where, its project then its branch.
    #expect(!manyStarts([a, b]))
    #expect(rowPlace(a, shown, many: false, machine: nil) == "" && rowPlace(b, shown, many: false, machine: nil) == "r · fix")
    // Two starts: every row says its folder; across machines, its machine first.
    #expect(manyStarts([a, b, c]))
    #expect(rowPlace(a, shown, many: true, machine: nil) == "r" && rowPlace(c, shown, many: true, machine: "mini") == "mini · site")
    #expect(rowPlace(b, shown, many: true, machine: "mini") == "mini · r · fix" && whereFrom(b, machine: nil) == "r")
    var off = shown; off.showPlace = false
    #expect(rowPlace(b, off, many: true, machine: nil) == "")
    // A chat not started does not count.
    var d = Chat(id: "d", cwd: "/elsewhere"); d.machine = "ssh://mini"
    #expect(!manyStarts([a, d]))
}

@Test func aChatInAWorktreeThatLiesElsewhereIsItsProjects() {
    var row = Array(repeating: "", count: listFields)
    row[0] = "/t/ab/r"; row[34] = "/w/r"
    var c = Chat(id: "c", cwd: ""); c.machine = "ssh://mini"
    c.apply(record: records("list", row))
    #expect(c.cwd == "/t/ab/r" && c.home == "/w/r" && c.branch == "ab/r" && c.inWorktree && c.restart().home == "/w/r")
    #expect(rowPlace(c, Arrangement(), many: false, machine: nil) == "r · ab/r")
    c.apply(record: records("place", ["/t/try", "/w/r"]))
    #expect(c.home == "/w/r" && c.branch == "try")
    c.apply(record: record("place", "/n"))
    #expect(c.home == "/n" && c.branch.isEmpty && !c.inWorktree)
    #expect(Brief(["x", "/t/ab/r", "", "working", "1", "/w/r"])?.within("/w/r") == true)
}

@Test func projectsOfOneFolderNameAreToldApart() {
    let at = { (id: String, cwd: String, machine: String) in var c = Chat(id: id, cwd: cwd); c.machine = machine; return c }
    let a = at("a", "/w/own/final", "1"), b = at("b", "/w/work/final.worktrees/fix", "1"), c = at("c", "/w/site", "1"), d = at("d", "/w/own/final", "2")
    let one = projectNames([a, b, c], machine: { _ in nil })
    #expect([a, b, c].map { one[projectKey($0)] } == ["own/final", "work/final", "site"])
    let two = projectNames([a, b, d], machine: { $0.machine == "1" ? "mini" : "box" })
    #expect([a, b, d].map { two[projectKey($0)] } == ["mini · own/final", "mini · work/final", "box · final"])
    let far = at("e", "ssh://box/w/own/final", "1")
    let both = projectNames([a, far], machine: { _ in nil })
    #expect([a, far].map { both[projectKey($0)] } == ["final", "box · final"])
}

@Test func theListGroupsAndSortsAsTheMacsShelves() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func chat(_ id: String, _ cwd: String, active: Double, started: Double, model: String) -> Chat {
        var c = Chat(id: id, cwd: cwd); c.active = now.addingTimeInterval(-active); c.started = now.addingTimeInterval(-started); c.model = model; return c
    }
    let x = chat("x", "/w/r", active: 60, started: 9 * 86400, model: "opus")
    let y = chat("y", "/w/site", active: 2 * 86400, started: 2 * 86400, model: "")
    let z = chat("z", "/w/r", active: 30, started: 100, model: "opus")
    let label = { (c: Chat) in c.model }
    let place = { (c: Chat) in whereFrom(c, machine: nil) }
    var a = Arrangement()
    #expect(shelves([x, y, z], a, model: label, place: place, now: now).map { "\($0.0):\($0.1.map(\.id).joined())" } == ["Today:zx", "Previous 7 days:y"])
    a.created = true
    #expect(shelves([x, y, z], a, model: label, place: place, now: now).map { "\($0.0):\($0.1.map(\.id).joined())" } == ["Today:z", "Previous 7 days:y", "Previous 30 days:x"])
    a.created = false; a.group = .model
    #expect(shelves([x, y, z], a, model: label, place: place, now: now).map { "\($0.0):\($0.1.map(\.id).joined())" } == ["opus:zx", "Default model:y"])
    a.group = .place
    #expect(shelves([x, y, z], a, model: label, place: place, now: now).map { "\($0.0):\($0.1.map(\.id).joined())" } == ["r:zx", "site:y"])
    a.group = .none
    #expect(shelves([x, y, z], a, model: label, place: place, now: now).map { "\($0.0):\($0.1.map(\.id).joined())" } == [":zxy"])
    // Ties go to the last made.
    let t1 = chat("t1", "/w", active: 5, started: 5, model: ""), t2 = chat("t2", "/w", active: 5, started: 5, model: "")
    #expect(sorted([t1, t2], Arrangement(), now: now).map(\.id) == ["t2", "t1"])
}

// sidebar/chat_row.blood's `row_meta`: a chat whose worktree is gone says Removed where its place goes.
@Test func aRowWhoseWorktreeIsGoneSaysRemoved() throws {
    var c = Chat(id: "a", cwd: "/r.worktrees/fix")
    c.machine = "ssh://mini"
    #expect(rowPlace(c, Arrangement(), many: false, machine: nil, gone: true) == "Removed")
    var off = Arrangement(); off.showPlace = false
    #expect(rowPlace(c, off, many: false, machine: nil, gone: true) == "")
    // One call says which of the rows' worktrees are gone.
    let h = FileManager.default.temporaryDirectory.appendingPathComponent("final-gone-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: h) }
    try FileManager.default.createDirectory(at: h.appendingPathComponent("here"), withIntermediateDirectories: true)
    let asked = [h.appendingPathComponent("here").path, h.appendingPathComponent("gone one").path]
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/sh")
    p.arguments = ["-c", Script.goneAll, "sh"] + asked
    let o = Pipe()
    p.standardOutput = o
    try p.run()
    p.waitUntilExit()
    let out = String(decoding: o.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    #expect(goneOf(out, asked) == [asked[1]] && goneOf("gone\t/elsewhere\n", asked).isEmpty)
}

/// A folder that is a project there by another name (a link) is opened by that one.
@Test func aLinkedFolderOpensAsTheProjectThereIs() throws {
    let h = FileManager.default.temporaryDirectory.appendingPathComponent("final-link-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: h) }
    let real = h.appendingPathComponent("real").path, link = h.appendingPathComponent("link").path
    try FileManager.default.createDirectory(atPath: real + "/a", withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: real)
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/sh")
    p.arguments = ["-c", Script.folders, "sh", real, "", "/", link]
    let o = Pipe()
    p.standardOutput = o
    try p.run()
    p.waitUntilExit()
    let f = parseFolders(String(decoding: o.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
    #expect(f?.at == link && f?.folders == ["a"])
}
