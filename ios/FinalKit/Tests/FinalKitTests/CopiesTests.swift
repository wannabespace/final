import Foundation
import Testing
@testable import FinalKit

/// What Script.file prints for `args`, run by this machine's sh under `home` as a machine's would.
private func fileScript(_ args: [String], home: URL) throws -> [UInt8] {
    let p = Process(), out = Pipe()
    p.executableURL = URL(fileURLWithPath: "/bin/sh")
    p.arguments = ["-c", Script.command(Script.file, args)]
    p.environment = ["HOME": home.path, "PATH": "/usr/bin:/bin"]
    p.standardOutput = out
    try p.run()
    let d = out.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return [UInt8](d)
}

@Test func aFileIsAskedForAndItsBytesComeWholeFromAPlaceOrAsAHead() throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent("final-copies-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: home) }
    try FileManager.default.createDirectory(at: home.appendingPathComponent("d/sub"), withIntermediateDirectories: true)
    let body = Data((0..<100_000).map { UInt8($0 * 7 % 256) }), name = "my схема #1 100%.bin"
    try body.write(to: home.appendingPathComponent(name))
    func ask(_ args: String...) throws -> (FileThere?, Data) {
        var r = FileReader(), got = Data()
        // In pieces, as a channel gives them, the first line cut anywhere.
        let all = try fileScript(args, home: home)
        for at in stride(from: 0, to: all.count, by: 7) { got.append(contentsOf: r.take(Array(all[at..<min(at + 7, all.count)]))) }
        return (r.there, got)
    }
    let (there, none) = try ask("/~/" + name)
    guard case let .file(n, stamp)? = there else { Issue.record("no file"); return }
    #expect(n == body.count && abs(Double(stamp) - Date().timeIntervalSince1970) < 60 && none.isEmpty)
    #expect(try ask("/~/" + name, "1") == (there, body))
    #expect(try ask("/~/" + name, "99001") == (there, body.suffix(1000)))
    #expect(try ask("/~/" + name, "1", "10") == (there, body.prefix(10)))
    #expect(try ask("/~/d").0 == .folder(1))
    #expect(try ask("/~/none.png", "1").0 == .gone)
    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: home.appendingPathComponent(name).path)
    #expect(try ask("/~/" + name, "1") == (.shut, Data()))
}

@Test func whatIsNoAnswerIsKeptToSayWhy() {
    var r = FileReader()
    #expect(r.take(Array("Welcome!\nThis account is not available.\n".utf8)).isEmpty)
    #expect(r.there == nil && lastLine(String(decoding: r.said, as: UTF8.self)) == "This account is not available.")
}

// files/reply_files_tests.blood's `pictures_to_drop` case, and the same rule over folders.
@Test func theCopiesKeepUnderTheirMostTheOldestGoingButTheOneJustBrought() throws {
    let t = { (s: Double) in Date(timeIntervalSince1970: s) }
    #expect(copiesToDrop([("a", 100, t(3)), ("b", 100, t(1)), ("c", 100, t(2))], most: 150) == ["b", "c"])
    #expect(copiesToDrop([("a", 100, t(3))], most: 150).isEmpty)
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("final-kept-\(UUID().uuidString)"), fm = FileManager.default
    defer { try? fm.removeItem(at: dir) }
    for (i, n) in ["old", "mid", "new"].enumerated() {
        let u = dir.appendingPathComponent(n)
        try fm.createDirectory(at: u, withIntermediateDirectories: true)
        try Data(repeating: 0, count: 100).write(to: u.appendingPathComponent("clip.mp4"))
        try fm.setAttributes([.modificationDate: t(Double(i + 1) * 1000)], ofItemAtPath: u.path)
    }
    pruneCopies(dir, but: "old", most: 150, now: t(4000))
    #expect(Set(try fm.contentsOfDirectory(atPath: dir.path)) == ["old", "new"])
    // Not shown for thirty days, one goes whatever the room.
    pruneCopies(dir, now: t(2000) + copiesFor)
    #expect(Set(try fm.contentsOfDirectory(atPath: dir.path)) == ["new"])
    // A machine forgotten takes its own, and nothing else.
    let mine = copiesTag("ssh://mini") + "a", other = copiesTag("ssh://box") + "a"
    for n in [mine, other] { try fm.createDirectory(at: dir.appendingPathComponent(n), withIntermediateDirectories: true) }
    forgetCopies(dir, of: "ssh://mini")
    #expect(Set(try fm.contentsOfDirectory(atPath: dir.path)) == ["new", other])
}
