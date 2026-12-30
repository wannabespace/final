package com.wannabespace.finalapp.kit

import java.io.File
import kotlin.test.Test

class StorageTests {
    // sidebar/disk_space_tests.blood's cases, on the same lines.

    private val GB = 1_073_741_824L
    private val MB = 1_048_576L

    private fun disk(total: Long, free: Long, held: List<Held>): Disk {
        return Disk(total * GB, free * GB, held)
    }

    @Test fun whatTheStorageScriptPrintsIsReadInBytes() {
        val d = readDisk("disk\t1000\t200\ndb\t8\ndb\t4\nlogs\t1\nall\t20\nnoise\n")
        expect(d.total == 1000L * 1024 && d.free == 200L * 1024)
        expect(d.of("db") == 12L * 1024 && d.of("logs") == 1024L && d.of("all") == 20L * 1024 && d.of("bots") == 0L)
        expect(!readDisk("").said && d.whole && !readDisk("disk\t1000\t200\ndb\t8\n").whole)
    }

    @Test fun aThingWarnsPastItsSizeOrShareAndADiskWhenNearlyFull() {
        val big = disk(2000, 900, listOf(Held(key = "db", bytes = 500 * MB), Held(key = "pictures", bytes = 600 * MB)))
        expect(big.overs.map { it.key } == listOf("pictures"))
        val small = disk(100, 40, listOf(Held(key = "backup", bytes = 5 * GB), Held(key = "logs", bytes = MB)))
        expect(small.overs.map { it.key } == listOf("backup") && 5 * GB < heldMost("backup"))
        val full = disk(100, 2, listOf(Held(key = "all", bytes = 12 * GB)))
        expect(full.overs.map { it.key } == listOf("free", "all"))
        expect(disk(4000, 100, emptyList()).low && !disk(4000, 200, emptyList()).low && !disk(0, 0, emptyList()).low)
    }

    @Test fun theReviewSaysEachThingInTheMacsWords() {
        val d = disk(100, 40, listOf(Held(key = "db", bytes = GB), Held(key = "pictures", bytes = MB), Held(key = "all", bytes = 2 * GB)))
        expect(d.rows.map { it.key } == listOf("db", "pictures", "all"))
        for (k in heldKeys) { expect(heldName(k).isNotEmpty() && heldAbout(k).isNotEmpty()) }
        expect(bytesWords(3 * GB + 400 * MB) == "3.4 GB" && bytesWords(900 * MB) == "900.0 MB" && bytesWords(812) == "812 bytes")
        expect(overShort(Held(key = "free", bytes = 2 * GB)) == "Only 2.0 GB free" && overShort(Held(key = "logs", bytes = 80 * MB)) == "Server log: 80.0 MB")
        expect(diskWords(disk(100, 50, listOf(Held(key = "all", bytes = 3 * GB + 200 * MB)))) == "Final keeps 3.2 GB · 50.0 GB free")
    }

    @Test fun theStorageScriptRunsOnAFinalFolderAndOnNone() {
        val h = folder("final-storage")
        val f = File(h, ".final")
        for (d in listOf("chats/w", "images", "pictures", "bots/b", "backup")) { File(f, d).mkdirs() }
        File(f, "final.db").writeBytes(ByteArray(40_000) { 1 })
        File(f, "pictures/p1.png").writeBytes(ByteArray(9_000) { 2 })
        File(f, "server.log").writeText("a long log\n")
        val d = readDisk(sh(Script.storage, home = h))
        expect(d.total > 0L && d.of("db") > 0L && d.of("pictures") > 0L && d.of("logs") > 0L && d.of("all") >= d.of("db"))
        // A machine with no Final folder says nothing.
        expect(!readDisk(sh(Script.storage, home = File(h, "none"))).said)
    }
}
