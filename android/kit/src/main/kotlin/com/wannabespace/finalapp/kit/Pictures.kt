package com.wannabespace.finalapp.kit

import java.io.File
import java.time.Instant
import java.util.Base64

/** A picture a reply names (Pic in lib/markdown.blood): where its Markdown points and its alt text. */
data class Pic(val dest: String, val alt: String = "")

private const val ONE = "!\\[([^\\]]*)\\]\\(\\s*<?([^)\\s>]+)>?(?:\\s+\"[^\"]*\")?\\s*\\)"
private val onePicture = Regex(ONE)
private val allPictures = Regex("^\\s*(?:$ONE\\s*)+$")

/** The pictures of a paragraph that holds nothing but images and the blanks between them, as
 *  lib/markdown.blood makes it an Image block (pictured); null for any other paragraph. */
fun picturesOnly(text: String): List<Pic>? {
    if ("![" !in text || !allPictures.matches(text)) return null
    return onePicture.findAll(text).map { Pic(it.groupValues[2], it.groupValues[1]) }.toList()
}

/** The pictures reply [text] names as image blocks, quotes' and lists' too (named_pictures). */
fun namedPictures(text: String): List<Pic> {
    fun walk(bs: List<Block>): List<Pic> = bs.flatMap { b ->
        when (b) {
            is Block.Image -> b.pics
            is Block.Quote -> walk(b.blocks)
            is Block.Listing -> b.items.flatMap { walk(it.blocks) }
            else -> emptyList()
        }
    }
    return if ("![" in text) walk(parseMarkdown(text)) else emptyList()
}

/** Whether the app looks for the file a Markdown image's [dest] names, rather than read it as a link: a
 *  path (absolute, from ~, or from the chat's folder) or a file:// URL; never a web address or
 *  anything else with a scheme (names_file). */
fun namesFile(dest: String): Boolean {
    val d = dest.trim()
    if (d.isEmpty() || d.startsWith("#") || d.startsWith("//")) return false
    // A colon after the first slash is part of a path, not a scheme's.
    return d.startsWith("file://") || ':' !in d.substringBefore('/')
}

/** The path on the chat's machine of the file [dest] names for a chat working in [cwd] (~ there as /~,
 *  for Script.picture to read), or "" for what names no file (picture_at: the phone's chats are all
 *  another machine's). */
fun pictureAt(dest: String, cwd: String): String {
    if (!namesFile(dest)) return ""
    val d = dest.trim()
    return when {
        d.startsWith("file://") -> fileURLPath(d)
        d.startsWith("/") -> d
        d == "~" || d.startsWith("~/") -> "/$d"
        else -> cwd.removeSuffix("/") + "/" + d.removePrefix("./")
    }
}

/** [s] with its %XX escapes read back (unescape_url). */
fun unescapeURL(s: String): String {
    val b = s.toByteArray()
    val out = java.io.ByteArrayOutputStream()
    var i = 0
    while (i < b.size) {
        val hex = if (b[i] == '%'.code.toByte() && i + 2 < b.size) String(b, i + 1, 2, Charsets.US_ASCII).takeIf { h -> h.all { it.isDigit() || it in 'a'..'f' || it in 'A'..'F' } } else null
        if (hex != null) { out.write(hex.toInt(16)); i += 3 } else { out.write(b[i].toInt()); i += 1 }
    }
    return String(out.toByteArray(), Charsets.UTF_8)
}

/** The largest picture shown (PICTURE_MOST). */
const val PICTURE_MOST = 33_554_432

/** What Script.picture printed (Fetched). */
sealed interface Fetched {
    data object Gone : Fetched
    data class Dir(val items: Int) : Fetched
    data class Big(val bytes: Long) : Fetched
    class Bytes(val data: ByteArray) : Fetched {
        override fun equals(other: Any?): Boolean = other is Bytes && data.contentEquals(other.data)
        override fun hashCode(): Int = data.contentHashCode()
    }
    /** The start of a file of [bytes] bytes, when only its head was asked. */
    class Head(val bytes: Long, val data: ByteArray) : Fetched {
        override fun equals(other: Any?): Boolean = other is Head && bytes == other.bytes && data.contentEquals(other.data)
        override fun hashCode(): Int = data.contentHashCode()
    }
    data class Failed(val why: String) : Fetched
}

/** Base64's bytes, or null when [s] is not whole Base64. */
internal fun unbase64(s: String): ByteArray? = runCatching { Base64.getDecoder().decode(s) }.getOrNull()

/** Reads what Script.picture printed; anything else (ssh's own words, a broken copy) is a failure in
 *  its first line's words (read_fetch). */
fun readFetch(out: String): Fetched {
    val head = out.substringBefore('\n').trim()
    return when {
        head == "gone" -> Fetched.Gone
        head.startsWith("dir\t") -> Fetched.Dir(head.drop(4).trim().toIntOrNull() ?: 0)
        head.startsWith("big\t") -> Fetched.Big(head.drop(4).trim().toLongOrNull() ?: 0)
        head == "file" || head.startsWith("head\t") -> unbase64(out.substringAfter('\n', "").trim())?.let {
            if (head == "file") Fetched.Bytes(it) else Fetched.Head(head.drop(5).trim().toLongOrNull() ?: 0, it)
        } ?: Fetched.Failed("The copy that came was broken.")
        else -> Fetched.Failed(out.trim().substringBefore('\n').trim().ifEmpty { "The machine did not answer." })
    }
}

/** What the copies fetched from machines keep together at most (PICTURES_KEPT). */
const val PICTURES_KEPT = 268_435_456L

/** A kept copy: its name, size and time. */
data class Copy(val name: String, val size: Long, val time: Instant)

/** The kept copies that go so the rest keep at most [most] bytes together, the oldest first
 *  (pictures_to_drop in pictures.blood). */
fun picturesToDrop(files: List<Copy>, most: Long): List<String> {
    var total = files.sumOf { it.size }
    return files.sortedBy { it.time }.takeWhile { f -> (total > most).also { total -= f.size } }.map { it.name }
}

/** Keeps the copies fetched from machines in [dir] (.img files: what waits there to be sent is never
 *  touched) under [most] bytes together, the oldest going (prune_pictures). */
fun prunePictures(dir: File, most: Long = PICTURES_KEPT) {
    val files = dir.listFiles { f -> f.name.endsWith(".img") } ?: return
    picturesToDrop(files.map { Copy(it.name, it.length(), Instant.ofEpochMilli(it.lastModified())) }, most).forEach { File(dir, it).delete() }
}

/** What is held in memory, at most [most] of them, the one used longest ago going first. */
class Recent<V>(private val most: Int) {
    private val held = LinkedHashMap<String, V>()
    val count: Int get() = held.size

    fun get(key: String): V? {
        val v = held.remove(key) ?: return null
        held[key] = v
        return v
    }

    fun put(key: String, v: V) {
        if (key in held) held[key] = v else {
            held[key] = v
            if (held.size > most) held.remove(held.keys.first())
        }
    }
}
