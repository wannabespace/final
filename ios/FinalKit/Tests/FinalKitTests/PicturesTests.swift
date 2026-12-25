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
    #expect(readFetch("file\naGk=") == .bytes(Data("hi".utf8)))
    #expect(readFetch("file\n!!") == .failed("The copy that came was broken."))
    #expect(readFetch("ssh: connect to host x port 22: Connection refused\nmore") == .failed("ssh: connect to host x port 22: Connection refused"))
    #expect(readFetch("") == .failed("The machine did not answer."))
}

@Test func thePictureScriptIsTheMacs() throws {
    // The same text as PICTURE_SCRIPT in pictures.blood, read from the Blood source.
    let src = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../pictures.blood").standardized, encoding: .utf8)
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
