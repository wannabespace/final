import Testing
import Foundation
@testable import FinalKit

// sidebar/disk_space_tests.blood's cases, on the same lines.

private let GB = 1_073_741_824, MB = 1_048_576

private func disk(_ total: Int, _ free: Int, _ held: [Held]) -> Disk {
    var d = Disk()
    d.total = total * GB; d.free = free * GB; d.held = held
    return d
}

@Test func whatTheStorageScriptPrintsIsReadInBytes() {
    let d = readDisk("disk\t1000\t200\ndb\t8\ndb\t4\nlogs\t1\nall\t20\nnoise\n")
    #expect(d.total == 1000 * 1024 && d.free == 200 * 1024)
    #expect(d.of("db") == 12 * 1024 && d.of("logs") == 1024 && d.of("all") == 20 * 1024 && d.of("bots") == 0)
    #expect(!readDisk("").said && d.whole && !readDisk("disk\t1000\t200\ndb\t8\n").whole)
}

@Test func aThingWarnsPastItsSizeOrShareAndADiskWhenNearlyFull() {
    let big = disk(2000, 900, [Held(key: "db", bytes: 500 * MB), Held(key: "pictures", bytes: 600 * MB)])
    #expect(big.overs.map(\.key) == ["pictures"])
    let small = disk(100, 40, [Held(key: "backup", bytes: 5 * GB), Held(key: "logs", bytes: MB)])
    #expect(small.overs.map(\.key) == ["backup"] && 5 * GB < heldMost("backup"))
    let full = disk(100, 2, [Held(key: "all", bytes: 12 * GB)])
    #expect(full.overs.map(\.key) == ["free", "all"])
    #expect(disk(4000, 100, []).low && !disk(4000, 200, []).low && !disk(0, 0, []).low)
}

@Test func theReviewSaysEachThingInTheMacsWords() {
    let d = disk(100, 40, [Held(key: "db", bytes: GB), Held(key: "pictures", bytes: MB), Held(key: "all", bytes: 2 * GB)])
    #expect(d.rows.map(\.key) == ["db", "pictures", "all"])
    for k in heldKeys { #expect(!heldName(k).isEmpty && !heldAbout(k).isEmpty) }
    #expect(bytesWords(3 * GB + 400 * MB) == "3.4 GB" && bytesWords(900 * MB) == "900.0 MB" && bytesWords(812) == "812 bytes")
    #expect(overShort(Held(key: "free", bytes: 2 * GB)) == "Only 2.0 GB free" && overShort(Held(key: "logs", bytes: 80 * MB)) == "Server log: 80.0 MB")
    #expect(diskWords(disk(100, 50, [Held(key: "all", bytes: 3 * GB + 200 * MB)])) == "Final keeps 3.2 GB · 50.0 GB free")
}

@Test func theStorageScriptRunsOnAFinalFolderAndOnNone() throws {
    let h = FileManager.default.temporaryDirectory.appendingPathComponent("final-storage-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: h) }
    let f = h.appendingPathComponent(".final")
    for d in ["chats/w", "images", "pictures", "bots/b", "backup"] { try FileManager.default.createDirectory(at: f.appendingPathComponent(d), withIntermediateDirectories: true) }
    try Data(repeating: 1, count: 40_000).write(to: f.appendingPathComponent("final.db"))
    try Data(repeating: 2, count: 9_000).write(to: f.appendingPathComponent("pictures/p1.png"))
    try Data("a long log\n".utf8).write(to: f.appendingPathComponent("server.log"))
    func run(_ home: URL) throws -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = ["HOME=\(home.path)", "/bin/sh", "-c", Script.storage]
        let o = Pipe()
        p.standardOutput = o
        try p.run()
        p.waitUntilExit()
        return String(decoding: o.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    }
    let d = readDisk(try run(h))
    #expect(d.total > 0 && d.of("db") > 0 && d.of("pictures") > 0 && d.of("logs") > 0 && d.of("all") >= d.of("db"))
    // A machine with no Final folder says nothing.
    #expect(!readDisk(try run(h.appendingPathComponent("none"))).said)
}
