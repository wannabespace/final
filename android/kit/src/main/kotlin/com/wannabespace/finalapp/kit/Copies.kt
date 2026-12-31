package com.wannabespace.finalapp.kit

import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.time.Duration
import java.time.Instant
import java.util.concurrent.atomic.AtomicLong
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.selects.select
import kotlinx.coroutines.withContext

// Files brought from a machine (Copies.swift): one script says what is at a path and sends its bytes as
// they are, written to disk as they come, so a video of any size costs no memory and a cut one goes on
// from where it stopped.

/** What a machine says is at a path: nothing, a file it may not read, a folder and how many items it
 *  has, or a file with its size and the time it last changed. */
sealed interface FileThere {
    data object Gone : FileThere
    data object Shut : FileThere
    data class Folder(val items: Int) : FileThere
    data class Whole(val bytes: Long, val stamp: Long) : FileThere
}

/** Reads what Script.file prints as it comes: its first line, past any login noise, then bytes. */
class FileReader {
    var there: FileThere? = null
        private set
    private val first = ByteArrayOutputStream()

    /** What came before that line: why there is none, when there is none. */
    val said: String get() = String(first.toByteArray(), Charsets.ISO_8859_1)

    /** The file's own bytes among [b]. */
    fun take(b: ByteArray): ByteArray {
        if (there != null) return b
        first.write(b)
        // A byte a letter, so a place in it is one in the bytes.
        val mark = said.indexOf(Script.MARK + "\n")
        val from = mark + Script.MARK.length + 1
        val end = if (mark < 0) -1 else said.indexOf('\n', from)
        if (end < 0) return ByteArray(0)
        val w = said.substring(from, end).split('\t')
        there = when (w[0]) {
            "gone" -> FileThere.Gone
            "shut" -> FileThere.Shut
            "dir" -> FileThere.Folder(w.getOrNull(1)?.toIntOrNull() ?: 0)
            "file" -> FileThere.Whole(w.getOrNull(1)?.toLongOrNull() ?: 0, w.getOrNull(2)?.toLongOrNull() ?: 0)
            else -> return ByteArray(0)
        }
        return first.toByteArray().let { it.copyOfRange(end + 1, it.size) }
    }
}

/** Why what came of a file is not that file. */
class CopyFailure(val words: String) : Exception(words)

/** How long a machine may send nothing before a fetch gives it up. */
private const val STILL_MOST = 20_000L

private val fetching = CoroutineScope(SupervisorJob() + Dispatchers.IO)

/** What is at [path] there. */
suspend fun Machine.look(path: String): FileThere = ask(listOf(path)) {}

/** What is at [path] there and its first [most] bytes. */
suspend fun Machine.head(path: String, most: Int): Pair<FileThere, ByteArray> {
    val got = ByteArrayOutputStream()
    return ask(listOf(path, "1", "$most")) { got.write(it) } to got.toByteArray()
}

/** Brings the file at [path], [there] as [look] said it, to [to], written as it comes; what a fetch cut
 *  off left is gone on from. [heard] is told how many bytes are here. */
suspend fun Machine.copy(path: String, there: FileThere.Whole, to: File, heard: (Long) -> Unit = {}): Unit = withContext(Dispatchers.IO) {
    val part = File(to.path + ".part")
    to.parentFile?.mkdirs()
    var have = part.length()
    val now = if (have == there.bytes) there.also { if (have == 0L) part.createNewFile() } else FileOutputStream(part, true).use { f ->
        ask(listOf(path, "${have + 1}")) { b ->
            f.write(b)
            have += b.size
            heard(have)
        }
    }
    // Written over meanwhile: what is here is of two files.
    if (now != there || have > there.bytes) { part.delete(); throw CopyFailure("It changed while it came.") }
    if (have < there.bytes || !part.renameTo(to)) throw CopyFailure("It did not come whole.")
}

/** Runs Script.file off the caller's thread, [take] given a file's bytes as they come, at most
 *  four at once: a machine's sshd opens only so many channels on one connection. */
private suspend fun Machine.ask(args: List<String>, take: (ByteArray) -> Unit): FileThere {
    if (canned != null) return FileThere.Gone
    fetches.acquire()
    val last = AtomicLong(System.nanoTime())
    val work: Deferred<FileThere> = fetching.async {
        val ch = open(Script.command(Script.file, args))
        try {
            val r = FileReader()
            for (b in ch.output) {
                last.set(System.nanoTime())
                r.take(b).let { if (it.isNotEmpty()) take(it) }
            }
            r.there ?: throw SSHFailure.Other(lastLine(r.said))
        } finally {
            ch.close()
        }
    }
    // Given up as it opens a channel, it is not waited for, and gives its place back once it ends.
    work.invokeOnCompletion { fetches.release() }
    val watch: Deferred<Unit> = fetching.async { while (System.nanoTime() - last.get() < STILL_MOST * 1_000_000) delay(1000) }
    try {
        return select {
            work.onAwait { it }
            // Silent: the connection is as good as gone, and the next ask makes it again.
            watch.onAwait { drop(); throw SSHFailure.Other("timed out") }
        }
    } finally {
        watch.cancel()
        work.cancel()
    }
}

/** What the copies brought from machines keep together at most (PICTURES_KEPT). */
const val COPIES_KEPT = 536_870_912L

/** How long one is kept after it was last shown, as the Mac keeps a chat's (COPIES_FOR). */
val copiesFor: Duration = Duration.ofDays(30)

/** A kept copy: its name, size and time. */
data class Copy(val name: String, val size: Long, val time: Instant)

/** What the names of machine [address]'s copies begin with, for all of them to go with it. */
fun copiesTag(address: String): String =
    MessageDigest.getInstance("SHA-256").digest(address.toByteArray()).take(8).joinToString("") { "%02x".format(it) } + "-"

/** The kept copies that go: those last shown before [since], then the oldest until the rest keep at most
 *  [most] bytes together. */
fun copiesToDrop(files: List<Copy>, most: Long, since: Instant = Instant.MIN): List<String> {
    var total = files.sumOf { it.size }
    return files.sortedBy { it.time }.takeWhile { f -> (total > most || f.time < since).also { total -= f.size } }.map { it.name }
}

/** Takes all the copies of machine [address] out of [dir], as it is forgotten. */
fun forgetCopies(dir: File, address: String) {
    dir.listFiles { f -> f.name.startsWith(copiesTag(address)) }?.forEach { it.deleteRecursively() }
}

/** Keeps the copies in [dir], a folder each, to those shown within [copiesFor] and under [most] bytes
 *  together, the oldest going, but never [but], the one just brought (prune_pictures). */
fun pruneCopies(dir: File, but: String = "", most: Long = COPIES_KEPT, now: Instant = Instant.now()) {
    val all = dir.listFiles { f -> f.name != but } ?: return
    copiesToDrop(all.map { Copy(it.name, it.walk().filter { f -> f.isFile }.sumOf { f -> f.length() }, Instant.ofEpochMilli(it.lastModified())) }, most, now - copiesFor).forEach { File(dir, it).deleteRecursively() }
}
