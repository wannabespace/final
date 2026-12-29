package com.wannabespace.finalapp.kit

// Finding words in a text: lib/folded.blood's twin. Case is ignored in every script, and the accents
// of letters, so "дев" finds "Дев" and "resume" finds "résumé", by the one rule the server, the Mac
// and its marks find by.

/** Each letter, then the accented ones read as it. */
private val PLAIN_OF: Map<Int, Int> = listOf("aàáâãäåāăąǎạảấầẩẫậắằẳẵặ", "cçćĉċč", "dďđ", "eèéêëēĕėęěẹẻẽếềểễệ", "gĝğġģǧ", "hĥħ", "iìíîïĩīĭįıǐỉị", "jĵ", "kķ", "lĺļľŀł", "nñńņňŉ", "oòóôõöøōŏőơǒọỏốồổỗộớờởỡợ", "rŕŗř", "sśŝşšș", "tţťŧț", "uùúûüũūŭůűųưǔụủứừửữự", "wŵẁẃẅ", "yýÿŷỳỵỷỹ", "zźżž", "еѐё", "иѝ")
    .flatMap { g -> g.drop(1).map { it.code to g[0].code } }.toMap()

/** A character as it is compared: small, less its accent. */
internal fun foldedChar(v: Int): Int {
    if (v < 0x80) return if (v in 0x41..0x5a) v + 32 else v
    if (v in 0x410..0x44f) return if (v < 0x430) v + 32 else v
    val f = Character.toLowerCase(v)
    // The final sigma is a sigma, as in any fold.
    return if (f == 0x3c2) 0x3c3 else PLAIN_OF[f] ?: f
}

/** A mark that joins the letter before it: no letter of its own. */
private fun joins(v: Int): Boolean = v in 0x300..0x36f

/** What is searched for, folded once. */
class Wanted(part: String) {
    private val chars: IntArray = part.trim().codePoints().filter { !joins(it) }.map { foldedChar(it) }.toArray()

    val isEmpty: Boolean get() = chars.isEmpty()

    /** Where [text] first holds it, from its first letter to past its last one and the marks on that. */
    fun within(text: String): Pair<Int, Int>? {
        if (chars.isEmpty()) return null
        var i = 0
        while (i < text.length) {
            val c = text.codePointAt(i)
            if (foldedChar(c) == chars[0] && !joins(c)) ends(text, i + Character.charCount(c))?.let { return i to it }
            i += Character.charCount(c)
        }
        return null
    }

    private fun ends(text: String, at: Int): Int? {
        var i = at
        var k = 1
        while (i < text.length) {
            val c = text.codePointAt(i)
            if (!joins(c)) {
                if (k == chars.size) return i
                if (foldedChar(c) != chars[k]) return null
                k += 1
            }
            i += Character.charCount(c)
        }
        return if (k == chars.size) i else null
    }
}

/** Whether [text] holds [part], case and accents ignored. */
fun containsFolded(text: String, part: String): Boolean = part.isEmpty() || Wanted(part).within(text) != null

/** The line of [text] that holds [q], as a chat's row shows it (found_line): its Markdown's marks and
 *  runs of spaces left out, begun at a word a little before what was found, "…" where it is cut. */
fun foundLine(text: String, q: Wanted): String {
    val (from, to) = q.within(text) ?: return ""
    val start = if (from == 0) 0 else text.lastIndexOf('\n', from - 1) + 1
    val end = text.indexOf('\n', to).let { if (it < 0) text.length else it }
    val near = whole(text, maxOf(start, from - 200))
    val far = whole(text, minOf(end, to + 300))
    val raw = text.substring(near, far)
    var line = oneSpaced(linePlain(raw))
    if (q.within(line) == null) line = oneSpaced(raw)
    val a = q.within(line)?.first ?: return ""
    var head = whole(line, maxOf(0, a - FOUND_LEAD))
    val cut = head > 0 || near > start
    if (head > 0) head = line.indexOf(' ', head).let { if (it in 0 until a) it + 1 else a }
    val tail = whole(line, minOf(line.length, head + FOUND_MOST))
    return (if (cut) "…" else "") + line.substring(head, tail) + (if (tail < line.length || far < end) "…" else "")
}

private const val FOUND_LEAD = 16
private const val FOUND_MOST = 120

/** [at], or the character before it when it falls inside a pair. */
private fun whole(text: String, at: Int): Int = if (at in 1 until text.length && text[at].isLowSurrogate()) at - 1 else at

/** A line less what Markdown writes round its words. */
private fun linePlain(line: String): String {
    var s = line.trim()
    while (s.startsWith("#") || s.startsWith(">") || s.startsWith("- ") || s.startsWith("* ")) s = s.drop(1).trim()
    return s.replace("**", "").replace("`", "")
}

private fun oneSpaced(line: String): String = line.split(' ', '\t', '\r').filter { it.isNotEmpty() }.joinToString(" ")
