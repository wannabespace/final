package com.wannabespace.finalapp.kit

import java.util.Base64

/** A picture a reply names (Pic in lib/markdown.blood): where its Markdown points and its alt text. */
data class Pic(val dest: String, val alt: String = "")

/** An image: its alt text, and where it points, in angle brackets (which hold spaces) or bare (whose
 *  round brackets pair up). */
private const val ONE = "!\\[([^\\]]*)\\]\\(\\s*(?:<([^<>\n]+)>|([^<()\\s](?:[^()\\s]|\\([^()\\s]*\\))*))(?:\\s+\"[^\"]*\")?\\s*\\)"
private val onePicture = Regex(ONE)
private val allPictures = Regex("^\\s*(?:$ONE\\s*)+$")

/** The pictures of a paragraph that holds nothing but images and the blanks between them, as
 *  lib/markdown.blood makes it an Image block (pictured); null for any other paragraph. */
fun picturesOnly(text: String): List<Pic>? {
    if ("![" !in text || !allPictures.matches(text)) return null
    return onePicture.findAll(text).map { Pic(it.groupValues[2].ifEmpty { it.groupValues[3] }, it.groupValues[1]) }.toList()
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
 *  for Script.file to read), or "" for what names no file (picture_at: the phone's chats are all
 *  another machine's). */
fun pictureAt(dest: String, cwd: String): String {
    if (!namesFile(dest)) return ""
    val d = dest.trim()
    return when {
        d.startsWith("file://") -> fileURLPath(d)
        d.startsWith("/") -> d
        d == "~" || d.startsWith("~/") -> "/$d"
        // A subagent's on another machine is written as an address (path_there).
        else -> (Remote.of(cwd)?.path ?: cwd).removeSuffix("/") + "/" + d.removePrefix("./")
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

/** Base64's bytes, or null when [s] is not whole Base64. */
internal fun unbase64(s: String): ByteArray? = runCatching { Base64.getDecoder().decode(s) }.getOrNull()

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

/** An SVG's width and height as its root says them (its viewBox, else both of its lengths), 1 by 1 when it
 *  says neither: only their shape is used. */
fun svgSize(text: String): Pair<Double, Double> {
    val root = Regex("<svg\\b[^>]*>").find(text)?.value ?: return 1.0 to 1.0
    fun said(name: String) = Regex("\\s$name\\s*=\\s*[\"']([^\"']*)").find(root)?.groupValues?.get(1)?.trim().orEmpty()
    val box = said("viewBox").split(Regex("[\\s,]+")).mapNotNull { it.toDoubleOrNull() }
    val (w, h) = if (box.size == 4) box[2] to box[3] else (Regex("^[0-9.]+(?=(px)?$)").let { r -> r.find(said("width"))?.value?.toDoubleOrNull() to r.find(said("height"))?.value?.toDoubleOrNull() }).let { (it.first ?: 1.0) to (it.second ?: 1.0) }
    return if (w > 0 && h > 0) w to h else 1.0 to 1.0
}
