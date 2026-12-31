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
    #expect(pictureAt("out/c.png", cwd: "ssh://mini/w/r") == "/w/r/out/c.png" && pictureAt("/x/c.png", cwd: "ssh://mini/w") == "/x/c.png")
}

@Test func aPathInAngleBracketsHoldsSpacesAndABareOneItsPairedBrackets() {
    #expect(picturesOnly("![a](<out/my chart.png>) ![b](out/a(1).png)") == [Pic(dest: "out/my chart.png", alt: "a"), Pic(dest: "out/a(1).png", alt: "b")])
    #expect(picturesOnly("![a](out/схема#1.png \"t\")") == [Pic(dest: "out/схема#1.png", alt: "a")])
    #expect(picturesOnly("![a](my chart.png)") == nil)
}

@Test func whatIsHeldInMemoryKeepsTheLastUsed() {
    var r = Recent<Int>(most: 2)
    r.put("a", 1); r.put("b", 2)
    #expect(r.get("a") == 1)
    r.put("c", 3)
    #expect(r.get("b") == nil && r.get("a") == 1 && r.get("c") == 3 && r.count == 2)
}
