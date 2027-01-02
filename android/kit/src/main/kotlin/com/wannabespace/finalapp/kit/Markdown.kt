package com.wannabespace.finalapp.kit

/** A reply's Markdown as blocks; inline text stays Markdown for the view to style. */
sealed interface Block {
    data class Heading(val level: Int, val text: String) : Block
    data class Paragraph(val text: String) : Block
    data class Code(val lang: String, val text: String) : Block
    data class Quote(val blocks: List<Block>) : Block
    data class Listing(val ordered: Boolean, val start: Int, val items: List<ListItem>) : Block
    data class Table(val header: List<String>, val align: List<Align>, val rows: List<List<String>>) : Block
    data object Rule : Block
    /** A paragraph of nothing but pictures (Block.Image). */
    data class Image(val pics: List<Pic>) : Block
}

/** [task] is null for a plain item, else whether its task box is checked. */
data class ListItem(val task: Boolean?, val blocks: List<Block>)

enum class Align { Leading, Center, Trailing }

/** The blocks of [text]: headings, paragraphs, fenced code, quotes, lists (task lists too), tables and
 *  rules. A fence still open (a reply on the way) holds what came so far. */
fun parseMarkdown(text: String): List<Block> = parseBlocks(text.replace("\r\n", "\n").split('\n'))

private fun isFence(t: String) = t.startsWith("```") || t.startsWith("~~~")

/** A long reply cut at blank lines outside its code fences into parts of at most [most] paragraphs, so
 *  a transcript lays each out on its own; one part when it is short. Joined with a blank line they are
 *  the reply again. */
fun replyParts(text: String, most: Int = 12): List<String> {
    val out = mutableListOf<String>()
    val cur = mutableListOf<String>()
    fun cut() {
        out += cur.dropLastWhile { it.isBlank() }.joinToString("\n")
        cur.clear()
    }
    var fenced = false
    var blank = false
    var blocks = 0
    for (line in text.split('\n')) {
        if (!fenced && line.isBlank()) { blank = true; cur += line; continue }
        if (blank && !fenced) {
            blocks += 1
            if (blocks >= most) { cut(); blocks = 0 }
        }
        blank = false
        if (isFence(line.trim())) fenced = !fenced
        cur += line
    }
    if (cur.any { it.isNotBlank() } || out.isEmpty()) cut()
    return out
}

/** What shows of a reply still being written: its blocks that are whole, each ended by a blank line outside a code
 *  fence; "" before the first is. */
fun wholeBlocks(text: String): String {
    var fenced = false
    var end = 0
    var at = 0
    for (line in text.split('\n')) {
        if (!fenced && line.isBlank() && at + line.length < text.length) end = at
        if (isFence(line.trim())) fenced = !fenced
        at += line.length + 1
    }
    return text.take(end).trimEnd()
}

private fun indentOf(l: String): Int = l.takeWhile { it == ' ' || it == '\t' }.sumOf { if (it == '\t') 4L else 1L }.toInt()

private fun dropIndent(l: String, n: Int): String {
    var k = 0
    var i = 0
    while (i < l.length && k < n && (l[i] == ' ' || l[i] == '\t')) { k += if (l[i] == '\t') 4 else 1; i += 1 }
    return l.substring(i)
}

/** A list item's marker: whether ordered, its number, and how far its text starts. */
private class Marker(val ordered: Boolean, val n: Int, val width: Int, val text: String)

private val mark = Regex("^(?:[-*+]|([0-9]{1,9})[.)]) ")

private fun marker(l: String): Marker? {
    val t = l.trimStart(' ', '\t')
    val m = mark.find(t) ?: return null
    val n = m.groupValues[1]
    return Marker(n.isNotEmpty(), n.toIntOrNull() ?: 0, indentOf(l) + m.value.length, t.substring(m.value.length))
}

private fun isRule(l: String): Boolean {
    val t = l.replace(" ", "")
    return t.length >= 3 && t[0] in "-*_" && t.all { it == t[0] }
}

private fun cells(l: String): List<String> {
    var t = l.trim().removePrefix("|")
    if (t.endsWith("|") && !t.endsWith("\\|")) t = t.dropLast(1)
    val out = mutableListOf<String>()
    val cur = StringBuilder()
    var code = false
    var esc = false
    for (c in t) {
        if (esc) esc = false
        else if (c == '\\') esc = true
        else if (c == '`') code = !code
        else if (c == '|' && !code) { out += cur.toString().trim(); cur.clear(); continue }
        cur.append(c)
    }
    out += cur.toString().trim()
    return out.map { it.replace("\\|", "|") }
}

private val alignCell = Regex(":?-[-:]*|:+-[-:]*")

private fun alignRow(l: String): List<Align>? {
    val t = l.trim()
    if ("-" !in t || !("|" in t || t.startsWith(":") || t.startsWith("-"))) return null
    return cells(l).map { s ->
        if (!alignCell.matches(s)) return null
        if (s.startsWith(":") && s.endsWith(":")) Align.Center else if (s.endsWith(":")) Align.Trailing else Align.Leading
    }
}

private fun parseBlocks(lines: List<String>): List<Block> {
    val out = mutableListOf<Block>()
    val para = mutableListOf<String>()
    fun flush() {
        if (para.isEmpty()) return
        val t = para.joinToString("\n")
        out += picturesOnly(t)?.let { Block.Image(it) } ?: Block.Paragraph(t)
        para.clear()
    }
    var i = 0
    while (i < lines.size) {
        val l = lines[i]
        val t = l.trim()
        if (t.isEmpty()) { flush(); i += 1; continue }
        // A fence: three backticks or tildes, its language after them.
        if (indentOf(l) < 4 && isFence(t)) {
            flush()
            val fence = t.takeWhile { it == t[0] }
            val body = mutableListOf<String>()
            i += 1
            while (i < lines.size) {
                val s = lines[i].trim()
                if (s.startsWith(fence) && s.all { it == fence[0] }) { i += 1; break }
                body += dropIndent(lines[i], indentOf(l))
                i += 1
            }
            out += Block.Code(t.drop(fence.length).trim(), body.joinToString("\n"))
            continue
        }
        val hashes = t.takeWhile { it == '#' }.length
        if (hashes in 1..6 && (t.length == hashes || t[hashes] == ' ')) {
            flush()
            out += Block.Heading(hashes, t.drop(hashes).trim().trimEnd('#').trim())
            i += 1
            continue
        }
        if (isRule(t) && (para.isEmpty() || t.any { it != '-' })) { flush(); out += Block.Rule; i += 1; continue }
        if (t.startsWith(">")) {
            flush()
            val body = mutableListOf<String>()
            while (i < lines.size && lines[i].trim().startsWith(">")) {
                body += lines[i].trim().drop(1).removePrefix(" ")
                i += 1
            }
            out += Block.Quote(parseBlocks(body))
            continue
        }
        val align = if (i + 1 < lines.size && "|" in t) alignRow(lines[i + 1]) else null
        if (align != null) {
            flush()
            val header = cells(l)
            val rows = mutableListOf<List<String>>()
            i += 2
            while (i < lines.size && "|" in lines[i]) { rows += cells(lines[i]); i += 1 }
            out += Block.Table(header, align + List(maxOf(0, header.size - align.size)) { Align.Leading }, rows)
            continue
        }
        val m = marker(l)
        if (m != null && (para.isEmpty() || !m.ordered || m.n == 1)) {
            flush()
            val base = indentOf(l)
            val items = mutableListOf<ListItem>()
            while (i < lines.size) {
                val mk = marker(lines[i]) ?: break
                if (indentOf(lines[i]) != base || mk.ordered != m.ordered) break
                var body = listOf(mk.text)
                i += 1
                var blank = false
                while (i < lines.size) {
                    val s = lines[i]
                    if (s.isBlank()) { blank = true; body = body + ""; i += 1; continue }
                    val plain = marker(s) == null
                    if (indentOf(s) >= mk.width || (!blank && plain && indentOf(s) > base)) { body = body + dropIndent(s, mk.width); blank = false; i += 1; continue }
                    if (!blank && plain && !s.trim().startsWith("#") && !s.trim().startsWith(">")) { body = body + s.trim(); i += 1; continue }
                    break
                }
                body = body.dropLastWhile { it.isEmpty() }
                val first = body.firstOrNull() ?: ""
                val task = if (first.startsWith("[ ] ")) false else if (first.startsWith("[x] ") || first.startsWith("[X] ")) true else null
                if (task != null) body = listOf(first.drop(4)) + body.drop(1)
                items += ListItem(task, parseBlocks(body))
                if (blank && i < lines.size && marker(lines[i]) == null) break
            }
            out += Block.Listing(m.ordered, m.n, items)
            continue
        }
        para += t
        i += 1
    }
    flush()
    return out
}
