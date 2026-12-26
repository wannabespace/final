import Foundation
import Testing
@testable import FinalKit

@Test func aParagraphOfPicturesIsAnImageBlock() {
    #expect(parseMarkdown("![chart](out/chart.png) ![](./b.png \"t\")") == [.image([Pic(dest: "out/chart.png", alt: "chart"), Pic(dest: "./b.png")])])
    #expect(parseMarkdown("See ![chart](c.png) here") == [.paragraph("See ![chart](c.png) here")])
    #expect(namedPictures("Done.\n\n![a](/tmp/a.png)\n\n> ![b](b.png)") == [Pic(dest: "/tmp/a.png", alt: "a"), Pic(dest: "b.png", alt: "b")])
}

@Test func whereAPictureIsAsThePicturesBloodSays() {
    #expect(namesFile("a.png") && namesFile("/x/a.png") && namesFile("file:///x/a.png") && namesFile("dir/a:b.png"))
    #expect(!namesFile("https://x/a.png") && !namesFile("#top") && !namesFile("//cdn/a.png") && !namesFile("data:image/png;base64,xx"))
    #expect(pictureAt("out/c.png", cwd: "/w/r") == "/w/r/out/c.png")
    #expect(pictureAt("./c.png", cwd: "/w/r/") == "/w/r/c.png")
    #expect(pictureAt("~/Desktop/c.png", cwd: "/w") == "/~/Desktop/c.png")
    #expect(pictureAt("file://localhost/w/a%20b.png", cwd: "/x") == "/w/a b.png")
    #expect(pictureAt("https://x/a.png", cwd: "/w") == "")
}

@Test func whatThePictureScriptPrintsReads() {
    #expect(readFetch("gone\n") == .gone)
    #expect(readFetch("big\t40000000\n") == .big(40_000_000))
    #expect(readFetch("dir\t14\n") == .dir(14))
    #expect(readFetch("file\naGk=") == .bytes(Data("hi".utf8)))
    #expect(readFetch("file\n!!") == .failed("The copy that came was broken."))
    #expect(readFetch("head\t900000\naGk=") == .head(900_000, Data("hi".utf8)))
    #expect(readFetch("ssh: connect to host x port 22: Connection refused\nmore") == .failed("ssh: connect to host x port 22: Connection refused"))
    #expect(readFetch("") == .failed("The machine did not answer."))
}

@Test func thePictureScriptIsTheMacs() throws {
    // The same text as PICTURE_SCRIPT in shown.blood, read from the Blood source.
    let src = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../shown.blood").standardized, encoding: .utf8)
    let line = try #require(src.components(separatedBy: "\n").first { $0.hasPrefix("pub const PICTURE_SCRIPT: str = ") })
    var s = String(line.dropFirst("pub const PICTURE_SCRIPT: str = \"".count).dropLast())
    // Blood's escapes, read left to right: \n, \", \\, and $$ for a dollar.
    var out = "", it = Array(s), i = 0
    while i < it.count {
        if it[i] == "\\", i + 1 < it.count { out.append(it[i + 1] == "n" ? "\n" : it[i + 1]); i += 2; continue }
        if it[i] == "$", i + 1 < it.count, it[i + 1] == "$" { out.append("$"); i += 2; continue }
        out.append(it[i]); i += 1
    }
    s = out
    #expect(s == Script.picture)
}

// shown_tests.blood's `pictures_to_drop` case, and the same rule over a folder and in memory.
@Test func theFetchedCopiesKeepUnderTheirMostTheOldestGoing() throws {
    let t = { (s: Double) in Date(timeIntervalSince1970: s) }
    #expect(picturesToDrop([("a", 100, t(3)), ("b", 100, t(1)), ("c", 100, t(2))], most: 150) == ["b", "c"])
    #expect(picturesToDrop([("a", 100, t(3))], most: 150).isEmpty)
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("final-pics-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: dir) }
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    for (i, n) in ["old.img", "mid.img", "new.img", "draft.jpg"].enumerated() {
        let u = dir.appendingPathComponent(n)
        try Data(repeating: 0, count: 100).write(to: u)
        try FileManager.default.setAttributes([.modificationDate: t(Double(i + 1) * 1000)], ofItemAtPath: u.path)
    }
    prunePictures(dir, most: 150)
    // An image waiting in a draft is never one of them.
    #expect(Set(try FileManager.default.contentsOfDirectory(atPath: dir.path)) == ["new.img", "draft.jpg"])
    var r = Recent<Int>(most: 2)
    r.put("a", 1); r.put("b", 2)
    #expect(r.get("a") == 1)
    r.put("c", 3)
    #expect(r.get("b") == nil && r.get("a") == 1 && r.get("c") == 3 && r.count == 2)
}
