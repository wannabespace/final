package com.wannabespace.finalapp.kit

// Inline Markdown as styled runs: the twin of what Foundation's AttributedString reads for the iPhone,
// which Android has no reader of.

/** A run of text in one style; [link] is where it goes, "" for none. */
data class Styled(
    val text: String, val strong: Boolean = false, val emphasis: Boolean = false, val struck: Boolean = false, val code: Boolean = false, val link: String = "",
)

private val autolink = Regex("<([A-Za-z][A-Za-z0-9+.-]{1,31}:[^\\s<>]*)>")
private val target = Regex("\\(\\s*(?:<([^<>\\n]*)>|([^\\s()]*(?:\\([^\\s()]*\\)[^\\s()]*)*))(?:\\s+(?:\"[^\"]*\"|'[^']*'))?\\s*\\)")

/** The runs of [md], one paragraph's text: escapes, code, links, strong, emphasis and struck-out text.
 *  A mark that closes nothing stays as it is typed. */
fun parseInline(md: String): List<Styled> {
    val out = mutableListOf<Styled>()
    runs(md, Styled(""), out)
    // Neighbours in one style are one run.
    return out.fold(mutableListOf<Styled>()) { all, r ->
        val last = all.lastOrNull()
        if (last != null && last.copy(text = r.text) == r) all[all.lastIndex] = last.copy(text = last.text + r.text) else all += r
        all
    }
}

private fun runs(s: String, style: Styled, out: MutableList<Styled>) {
    val plain = StringBuilder()
    fun flush() {
        if (plain.isNotEmpty()) out += style.copy(text = plain.toString())
        plain.clear()
    }
    var i = 0
    while (i < s.length) {
        val c = s[i]
        if (c == '\\' && i + 1 < s.length && punctuation(s[i + 1])) { plain.append(s[i + 1]); i += 2; continue }
        if (c == '`') {
            val end = codeEnd(s, i)
            val n = runAt(s, i)
            if (end < 0) { plain.append(s, i, i + n); i += n; continue }
            flush()
            val said = s.substring(i + n, end - n).replace('\n', ' ')
            out += style.copy(text = if (said.startsWith(" ") && said.endsWith(" ") && said.isNotBlank()) said.substring(1, said.length - 1) else said, code = true)
            i = end
            continue
        }
        val auto = if (c == '<') autolink.matchAt(s, i) else null
        if (auto != null) {
            flush()
            out += style.copy(text = auto.groupValues[1], link = auto.groupValues[1])
            i = auto.range.last + 1
            continue
        }
        if (c == '[' && style.link.isEmpty()) {
            val end = bracketEnd(s, i)
            val m = if (end < 0) null else target.matchAt(s, end + 1)
            if (m != null) {
                flush()
                runs(s.substring(i + 1, end), style.copy(link = m.groupValues[1].ifEmpty { m.groupValues[2] }), out)
                i = m.range.last + 1
                continue
            }
        }
        if (c == '*' || c == '_' || c == '~') {
            val run = runAt(s, i)
            val n = if (opens(s, i, run)) (minOf(run, 3) downTo 1).firstOrNull { !(c == '~' && it != 2) && closing(s, i, it) >= 0 } else null
            if (n == null) { plain.append(s, i, i + run); i += run; continue }
            flush()
            val end = closing(s, i, n)
            runs(s.substring(i + n, end), if (c == '~') style.copy(struck = true) else style.copy(strong = style.strong || n >= 2, emphasis = style.emphasis || n != 2), out)
            i = end + n
            continue
        }
        plain.append(c)
        i += 1
    }
    flush()
}

private fun punctuation(c: Char): Boolean = c in '!'..'/' || c in ':'..'@' || c in '['..'`' || c in '{'..'~'

/** How many of the character at [i] stand in a row. */
private fun runAt(s: String, i: Int): Int {
    var k = i
    while (k < s.length && s[k] == s[i]) k += 1
    return k - i
}

/** Just past the code span that opens at [i], or -1 when nothing closes it. */
private fun codeEnd(s: String, i: Int): Int {
    val n = runAt(s, i)
    var k = i + n
    while (k < s.length) {
        if (s[k] != '`') { k += 1; continue }
        val m = runAt(s, k)
        if (m == n) return k + m
        k += m
    }
    return -1
}

/** Past what is at [k] when it is an escape or a code span, whose marks close nothing; else [k]. */
private fun past(s: String, k: Int): Int =
    if (s[k] == '\\') minOf(k + 2, s.length) else if (s[k] == '`') codeEnd(s, k).let { if (it < 0) k + runAt(s, k) else it } else k

private fun bracketEnd(s: String, i: Int): Int {
    var depth = 0
    var k = i
    while (k < s.length) {
        val to = past(s, k)
        if (to > k) { k = to; continue }
        if (s[k] == '[') depth += 1
        if (s[k] == ']') { depth -= 1; if (depth == 0) return k }
        k += 1
    }
    return -1
}

private fun opens(s: String, i: Int, run: Int): Boolean =
    s.getOrNull(i + run)?.isWhitespace() == false && !(s[i] == '_' && s.getOrNull(i - 1)?.isLetterOrDigit() == true)

private fun closes(s: String, i: Int, run: Int): Boolean =
    s.getOrNull(i - 1)?.isWhitespace() == false && !(s[i] == '_' && s.getOrNull(i + run)?.isLetterOrDigit() == true)

/** Where the [n] marks closing those at [i] start, or -1: marks opened inside close first. */
private fun closing(s: String, i: Int, n: Int): Int {
    val open = mutableListOf<Int>()
    var k = i + n
    while (k < s.length) {
        val to = past(s, k)
        if (to > k) { k = to; continue }
        if (s[k] != s[i]) { k += 1; continue }
        val run = runAt(s, k)
        var left = run
        if (k > i + n && closes(s, k, run)) {
            while (open.isNotEmpty() && left >= open.last()) left -= open.removeAt(open.lastIndex)
            if (open.isEmpty() && left >= n) return k + run - left
        } else if (opens(s, k, run)) open += run
        k += run
    }
    return -1
}
