package com.wannabespace.finalapp.kit

import java.io.File
import java.time.Instant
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
    }

    @Test fun whatThePictureScriptPrintsReads() {
        expect(readFetch("gone\n") == Fetched.Gone)
        expect(readFetch("big\t40000000\n") == Fetched.Big(40_000_000L))
        expect(readFetch("dir\t14\n") == Fetched.Dir(14))
        expect(readFetch("head\t900000\naGk=") == Fetched.Head(900_000L, "hi".toByteArray()))
        expect(readFetch("file\naGk=") == Fetched.Bytes("hi".toByteArray()))
        expect(readFetch("file\n!!") == Fetched.Failed("The copy that came was broken."))
        expect(readFetch("ssh: connect to host x port 22: Connection refused\nmore") == Fetched.Failed("ssh: connect to host x port 22: Connection refused"))
        expect(readFetch("") == Fetched.Failed("The machine did not answer."))
    }

    @Test fun thePictureScriptIsTheMacs() {
        // The same text as PICTURE_SCRIPT in shown.blood, read from the Blood source.
        val s = blood(File("../../shown.blood").readLines().first { it.startsWith("pub const PICTURE_SCRIPT: str = ") }.substringAfter(" = \"").dropLast(1))
        expect(s == Script.picture)
    }

    // pictures_tests.blood's `pictures_to_drop` case, and the same rule over a folder and in memory.
    @Test fun theFetchedCopiesKeepUnderTheirMostTheOldestGoing() {
        fun t(s: Long) = Instant.ofEpochSecond(s)
        expect(picturesToDrop(listOf(Copy("a", 100, t(3)), Copy("b", 100, t(1)), Copy("c", 100, t(2))), most = 150) == listOf("b", "c"))
        expect(picturesToDrop(listOf(Copy("a", 100, t(3))), most = 150).isEmpty())
        val dir = folder("final-pics")
        listOf("old.img", "mid.img", "new.img", "draft.jpg").forEachIndexed { i, n ->
            File(dir, n).apply { writeBytes(ByteArray(100)) }.setLastModified((i + 1) * 1_000_000L)
        }
        prunePictures(dir, most = 150)
        // An image waiting in a draft is never one of them.
        expect(dir.list()!!.toSet() == setOf("new.img", "draft.jpg"))
        val r = Recent<Int>(most = 2)
        r.put("a", 1); r.put("b", 2)
        expect(r.get("a") == 1)
        r.put("c", 3)
        expect(r.get("b") == null && r.get("a") == 1 && r.get("c") == 3 && r.count == 2)
    }
}
