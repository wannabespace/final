package com.wannabespace.finalapp.kit

import java.io.ByteArrayOutputStream
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonPrimitive

// The server's line protocol, as server/server.blood and server/chat.blood write it. A window sends
// lines such as "send\t<id>\t<cwd>\t<json text>\t<json image>…" and gets back "<chat id>\t<record>":
// a kind, a tab, then one or more JSON strings each after a tab ("claude" records carry a raw
// stream-json line).

/** One record: a kind, a tab, then the JSON string of [text]. */
fun record(kind: String, text: String): String = kind + "\t" + jsonString(text)

/** A record with several JSON strings, each after a tab. JSON escapes tabs, so they split back. */
fun records(kind: String, parts: List<String>): String = kind + parts.joinToString("") { "\t" + jsonString(it) }

/** The JSON strings of [line], one per tab-separated field, or none when one is broken. */
fun decodeAll(line: String): List<String> {
    val f = line.split('\t')
    val parts = f.mapNotNull(::decodeJSONString)
    return if (parts.size == f.size) parts else emptyList()
}

/** [line] cut at its first [n] - 1 tabs; the last field keeps any further tabs. */
fun fields(line: String, n: Int): List<String> = line.split('\t', limit = n)

/** Whether a record is the chat doing something (a message, a reply, an end). */
fun lively(rec: String): Boolean = listOf("user\t", "wake\t", "queued\t", "claude\t", "fail\t", "stopped\t").any { rec.startsWith(it) }

/** How many parts a "list" record has (server/chat.blood's LIST_FIELDS). */
const val LIST_FIELDS = 26

/** Whether [text] holds [part], ignoring ASCII case; other characters compare as they are
 *  (server/chat.blood's contains_folded). */
fun containsFolded(text: String, part: String): Boolean {
    fun fold(s: String) = String(CharArray(s.length) { if (s[it] in 'A'..'Z') s[it] + 32 else s[it] })
    return fold(text).contains(fold(part))
}

/** The number a record's one JSON string holds, as "earlier" and "paged" send it (first_number). */
fun firstNumber(rest: String): Int = decodeAll(rest).firstOrNull()?.toIntOrNull() ?: 0

/** [s] as a JSON string literal, slashes left as they are. */
fun jsonString(s: String): String = JsonPrimitive(s).toString()

/** The string a JSON string literal holds, or null when [text] is not one. */
fun decodeJSONString(text: String): String? {
    if (!text.trimStart().startsWith('"')) return null
    val p = runCatching { Json.parseToJsonElement(text) }.getOrNull() as? JsonPrimitive
    return p?.takeIf { it.isString }?.content
}

/** Bytes as they come, given back as whole lines; the unfinished tail is kept. */
class LineBuffer {
    private val held = ByteArrayOutputStream()

    fun take(bytes: ByteArray): List<String> {
        val out = mutableListOf<String>()
        var start = 0
        for (i in bytes.indices) if (bytes[i] == '\n'.code.toByte()) {
            held.write(bytes, start, i - start)
            out += tail
            held.reset()
            start = i + 1
        }
        held.write(bytes, start, bytes.size - start)
        return out
    }

    val tail: String get() = String(held.toByteArray(), Charsets.UTF_8)
}

/** [s] cut to at most [most] bytes of UTF-8, never inside a character. */
internal fun cutBytes(s: String, most: Int): String {
    var n = 0
    var i = 0
    while (i < s.length) {
        val c = s.codePointAt(i)
        n += if (c < 0x80) 1 else if (c < 0x800) 2 else if (c < 0x10000) 3 else 4
        if (n > most) break
        i += Character.charCount(c)
    }
    return s.substring(0, i)
}

internal val String.bytes: Int get() = toByteArray().size

/** The parts of [s] between [sep], the empty ones left out. */
internal fun parts(s: String, sep: Char): List<String> = s.split(sep).filter { it.isNotEmpty() }
