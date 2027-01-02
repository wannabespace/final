package com.wannabespace.finalapp.kit

import kotlin.test.Test

class PicturesTests {
    @Test fun aParagraphOfPicturesIsAnImageBlock() {
        expect(parseMarkdown("![chart](out/chart.png) ![](./b.png \"t\")") == listOf(Block.Image(listOf(Pic(dest = "out/chart.png", alt = "chart"), Pic(dest = "./b.png")))))
        expect(parseMarkdown("See ![chart](c.png) here") == listOf(Block.Paragraph("See ![chart](c.png) here")))
        expect(namedPictures("Done.\n\n![a](/tmp/a.png)\n\n> ![b](b.png)") == listOf(Pic(dest = "/tmp/a.png", alt = "a"), Pic(dest = "b.png", alt = "b")))
    }

    @Test fun whereAPictureIsAsThePicturesBloodSays() {
        expect(namesFile("a.png") && namesFile("/x/a.png") && namesFile("file:///x/a.png") && namesFile("dir/a:b.png"))
        expect(!namesFile("https://x/a.png") && !namesFile("#top") && !namesFile("//cdn/a.png") && !namesFile("data:image/png;base64,xx"))
        expect(pictureAt("out/c.png", "/w/r") == "/w/r/out/c.png")
        expect(pictureAt("./c.png", "/w/r/") == "/w/r/c.png")
        expect(pictureAt("~/Desktop/c.png", "/w") == "/~/Desktop/c.png")
        expect(pictureAt("file://localhost/w/a%20b.png", "/x") == "/w/a b.png")
        expect(pictureAt("https://x/a.png", "/w") == "")
        expect(pictureAt("out/c.png", "ssh://mini/w/r") == "/w/r/out/c.png" && pictureAt("/x/c.png", "ssh://mini/w") == "/x/c.png")
    }

    @Test fun aPathInAngleBracketsHoldsSpacesAndABareOneItsPairedBrackets() {
        expect(picturesOnly("![a](<out/my chart.png>) ![b](out/a(1).png)") == listOf(Pic("out/my chart.png", "a"), Pic("out/a(1).png", "b")))
        expect(picturesOnly("![a](out/схема#1.png \"t\")") == listOf(Pic("out/схема#1.png", "a")))
        expect(picturesOnly("![a](my chart.png)") == null)
    }

    @Test fun whatIsHeldInMemoryKeepsTheLastUsed() {
        val r = Recent<Int>(most = 2)
        r.put("a", 1); r.put("b", 2)
        expect(r.get("a") == 1)
        r.put("c", 3)
        expect(r.get("b") == null && r.get("a") == 1 && r.get("c") == 3 && r.count == 2)
    }

    // chat/composer_tests.blood's and machines/ties_tests.blood's cases of a picture's tag.
    @Test fun aPicturesTagGoesWhereItsPictureDoes() {
        val (d, tags) = Kept.Draft("make").attach(listOf("/i/1.png", "/i/2.png"), "make", "")
        expect(tags == " [Image 1] [Image 2] " && d.images == listOf("/i/1.png", "/i/2.png"))
        val (three, last) = d.attach(listOf("/i/3.png"), "", " it")
        expect(last == "[Image 3]")
        val less = three.copy(text = "é [Image 1] as [Image 2] or [Image 3] [Image 4]").detach(0)
        expect(less.text == "é as [Image 1] or [Image 2] [Image 4]" && less.images == listOf("/i/2.png", "/i/3.png"))
        val back = less.behind(Item(Kind.User, "see [Image 1]", images = listOf("/i/0.png")))
        expect(back.text == "see [Image 1]\n\né as [Image 2] or [Image 3] [Image 4]" && back.images == listOf("/i/0.png", "/i/2.png", "/i/3.png"))
        expect(untagged("[Image 1]", 1) == "" && untagged("[Image 1] like [Image 2]", 1) == "like [Image 2]")
    }
}
