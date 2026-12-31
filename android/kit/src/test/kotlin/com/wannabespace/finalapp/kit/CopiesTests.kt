package com.wannabespace.finalapp.kit

import java.io.ByteArrayOutputStream
import java.io.File
import java.time.Instant
import kotlin.math.abs
import kotlin.test.Test

/** CopiesTests.swift's cases, the same. */
class CopiesTests {
    @Test fun aFileIsAskedForAndItsBytesComeWholeFromAPlaceOrAsAHead() {
        val home = folder("final-copies")
        File(home, "d/sub").mkdirs()
        val body = ByteArray(100_000) { (it * 7 % 256).toByte() }
        val name = "my схема #1 100%.bin"
        val f = File(home, name).apply { writeBytes(body) }

        fun ask(vararg args: String): Pair<FileThere?, ByteArray> {
            val p = ProcessBuilder("/bin/sh", "-c", Script.command(Script.file, args.toList())).apply { environment()["HOME"] = home.path; environment()["LC_ALL"] = "en_US.UTF-8" }.start()
            val all = p.inputStream.readBytes()
            p.waitFor()
            val r = FileReader()
            val got = ByteArrayOutputStream()
            // In pieces, as a channel gives them, the first line cut anywhere.
            for (at in all.indices step 7) got.write(r.take(all.copyOfRange(at, minOf(at + 7, all.size))))
            return r.there to got.toByteArray()
        }

        val (there, none) = ask("/~/$name")
        expect(there is FileThere.Whole && there.bytes == body.size.toLong() && abs(there.stamp - Instant.now().epochSecond) < 60 && none.isEmpty())
        fun same(a: Pair<FileThere?, ByteArray>, b: ByteArray) = a.first == there && a.second.contentEquals(b)
        expect(same(ask("/~/$name", "1"), body))
        expect(same(ask("/~/$name", "99001"), body.copyOfRange(99_000, 100_000)))
        expect(same(ask("/~/$name", "1", "10"), body.copyOf(10)))
        expect(ask("/~/d").first == FileThere.Folder(1))
        expect(ask("/~/none.png", "1").first == FileThere.Gone)
        f.setReadable(false)
        expect(ask("/~/$name", "1").first == FileThere.Shut)
    }

    @Test fun whatIsNoAnswerIsKeptToSayWhy() {
        val r = FileReader()
        expect(r.take("Welcome!\nThis account is not available.\n".toByteArray()).isEmpty())
        expect(r.there == null && lastLine(r.said) == "This account is not available.")
    }

    @Test fun theFileScriptIsTheIPhones() {
        // The same text as Script.file in Copies.swift, read from its source.
        val s = File("../../ios/FinalKit/Sources/FinalKit/Copies.swift").readText().substringAfter("static let file = #\"\"\"\n").substringBefore("\n    \"\"\"#")
        expect(s.trimIndent().trim() == Script.file.trim())
    }

    @Test fun theCopiesKeepUnderTheirMostTheOldestGoingButTheOneJustBrought() {
        fun t(s: Long) = Instant.ofEpochSecond(s)
        expect(copiesToDrop(listOf(Copy("a", 100, t(3)), Copy("b", 100, t(1)), Copy("c", 100, t(2))), most = 150) == listOf("b", "c"))
        expect(copiesToDrop(listOf(Copy("a", 100, t(3))), most = 150).isEmpty())
        val dir = folder("final-kept")
        listOf("old", "mid", "new").forEachIndexed { i, n ->
            File(dir, n).apply { mkdirs(); File(this, "clip.mp4").writeBytes(ByteArray(100)) }.setLastModified((i + 1) * 1_000_000L)
        }
        pruneCopies(dir, but = "old", most = 150, now = t(4000))
        expect(dir.list()!!.toSet() == setOf("old", "new"))
        // Not shown for thirty days, one goes whatever the room.
        pruneCopies(dir, now = t(2000) + copiesFor)
        expect(dir.list()!!.toSet() == setOf("new"))
        // A machine forgotten takes its own, and nothing else.
        val other = copiesTag("ssh://box") + "a"
        listOf(copiesTag("ssh://mini") + "a", other).forEach { File(dir, it).mkdirs() }
        forgetCopies(dir, "ssh://mini")
        expect(dir.list()!!.toSet() == setOf("new", other))
    }
}
