package com.wannabespace.finalapp.kit

// A command's output as a terminal would leave it: the twin of lib/term.blood.

/** A terminal's text drawn in one way other than the plain one (lib/term.blood's Tint): code points
 *  [from] to [to] of the text, a colour 0 for the terminal's own, 1 to 256 for the 256-colour palette's
 *  (its index and one: 1 to 16 the sixteen named ones), or TRUE_COLOR with the colour; its marks (BOLD
 *  …); [href] the link OSC 8 made of it. */
data class Tint(val from: Int, val to: Int, val fg: Int = 0, val bg: Int = 0, val marks: Int = 0, val href: String = "") {
    companion object {
        const val BOLD = 1
        const val DIM = 2
        const val ITALIC = 4
        const val UNDERLINE = 8
        const val INVERSE = 16
        const val STRUCK = 32
        const val TRUE_COLOR = 0x1000000
    }
}

/** [raw] as a terminal would leave it, as plain text: the twin of term_text without its tints. */
fun termText(raw: String): String = termTinted(raw).first

private data class Pen(val fg: Int = 0, val bg: Int = 0, val marks: Int = 0, val href: String = "") {
    fun on(m: Int) = copy(marks = marks or m)
    fun off(m: Int) = copy(marks = marks and m.inv())
}

/** A cell of the screen: its code point (0 none) and its pen. */
private class Cell(val c: Int = 0, val pen: Pen = Pen())

private const val ESC = 0x1B

/** The pen after SGR's [groups]: each a parameter, its colon parts apart. */
private fun sgr(pen: Pen, groups: List<List<Int>>): Pen {
    var p = pen
    var g = 0
    while (g < groups.size) {
        val ps = groups[g++]
        when (val code = ps[0]) {
            38, 48, 58 -> {
                // A colour: in its own group's numbers (38:5:n, 38:2::r:g:b) or the groups after (38;5;n).
                val args = mutableListOf<Int>()
                if (ps.size > 1) {
                    args += ps.drop(1)
                    if (args.size >= 5 && args[0] == 2) args.removeAt(1)
                } else {
                    while (g < groups.size && (args.isEmpty() || args.size < (if (args[0] == 2) 4 else 2))) args += groups[g++][0]
                }
                val color = if (args.size >= 2 && args[0] == 5 && args[1] < 256) args[1] + 1
                else if (args.size >= 4 && args[0] == 2) Tint.TRUE_COLOR or (minOf(args[1], 255) shl 16) or (minOf(args[2], 255) shl 8) or minOf(args[3], 255)
                else 0
                if (code == 38) p = p.copy(fg = color) else if (code == 48) p = p.copy(bg = color)
            }
            0 -> p = Pen(href = p.href)
            1 -> p = p.on(Tint.BOLD)
            2 -> p = p.on(Tint.DIM)
            3 -> p = p.on(Tint.ITALIC)
            4 -> p = if (ps.size > 1 && ps[1] == 0) p.off(Tint.UNDERLINE) else p.on(Tint.UNDERLINE)
            7 -> p = p.on(Tint.INVERSE)
            9 -> p = p.on(Tint.STRUCK)
            21 -> p = p.on(Tint.UNDERLINE)
            22 -> p = p.off(Tint.BOLD or Tint.DIM)
            23 -> p = p.off(Tint.ITALIC)
            24 -> p = p.off(Tint.UNDERLINE)
            27 -> p = p.off(Tint.INVERSE)
            29 -> p = p.off(Tint.STRUCK)
            39 -> p = p.copy(fg = 0)
            49 -> p = p.copy(bg = 0)
            in 30..37 -> p = p.copy(fg = code - 30 + 1)
            in 40..47 -> p = p.copy(bg = code - 40 + 1)
            in 90..97 -> p = p.copy(fg = code - 90 + 9)
            in 100..107 -> p = p.copy(bg = code - 100 + 9)
        }
    }
    return p
}

/** [raw] as a terminal would leave it, as plain text and the runs of it drawn otherwise (lib/term.blood's
 *  term_text): SGR's colours and marks kept as [Tint]s, a carriage return, a backspace, the cursor
 *  moving up, down or along a row and a row or what follows erased applied (so a progress bar ends as
 *  its last state), OSC 8 links kept, and every other control sequence dropped. A text without an
 *  escape, a carriage return or a backspace is as it is. */
fun termTinted(raw: String): Pair<String, List<Tint>> {
    if (raw.none { it.code == ESC || it == '\r' || it == '\b' || it.code in 0x80..0x9F }) return raw to emptyList()
    val s = raw.codePoints().toArray()
    val rows = mutableListOf(mutableListOf<Cell>())
    val plain = Pen()
    var pen = plain
    var row = 0
    var col = 0
    fun room() { while (rows.size <= row) rows.add(mutableListOf()) }
    fun text(from: Int, to: Int) = String(s, from, to - from)
    var i = 0
    while (i < s.size) {
        val c = s[i]
        val after = if (c == ESC && i + 1 < s.size) s[i + 1] else 0
        if (c == 0x9B || after == '['.code) {
            val from = i + if (c == 0x9B) 1 else 2
            var j = from
            while (j < s.size && s[j] !in 0x40..0x7E) j += 1
            if (j >= s.size) break
            val params = text(from, j)
            val fin = s[j].toChar()
            i = j + 1
            // A private mode (?25l) or an intermediate byte: nothing a transcript shows.
            if (params.any { it !in "0123456789;:" }) continue
            val groups = params.split(';').map { g -> g.split(':').map { minOf(it.toIntOrNull() ?: 0, 0xFFFFFF) } }
            val first = groups[0][0]
            val n = maxOf(first, 1)
            room()
            val line = rows[row]
            when (fin) {
                'm' -> pen = sgr(pen, groups)
                'A' -> row = maxOf(row - n, 0)
                'B' -> { row += n; room() }
                'C' -> col += n
                'D' -> col = maxOf(col - n, 0)
                'E' -> { row += n; col = 0; room() }
                'F' -> { row = maxOf(row - n, 0); col = 0 }
                'G' -> col = n - 1
                'K' -> when (first) {
                    0 -> while (line.size > col) line.removeAt(line.lastIndex)
                    1 -> for (k in 0 until minOf(col + 1, line.size)) line[k] = Cell()
                    2 -> line.clear()
                }
                'J' -> if (first == 0) {
                    while (line.size > col) line.removeAt(line.lastIndex)
                    while (rows.size > row + 1) rows.removeAt(rows.lastIndex)
                }
            }
            continue
        }
        if (c == 0x9D || after == ']'.code) {
            val from = i + if (c == 0x9D) 1 else 2
            var j = from
            while (j < s.size && s[j] != 0x07 && s[j] != 0x9C && !(s[j] == ESC && j + 1 < s.size && s[j + 1] == '\\'.code)) j += 1
            // OSC 8 starts or ends a link; the rest (a title, a folder, a notification) is dropped.
            val body = text(from, maxOf(from, j))
            if (body.startsWith("8;") && ';' in body.drop(2)) pen = pen.copy(href = body.drop(2).substringAfter(';'))
            i = if (j < s.size && s[j] == ESC) j + 2 else j + 1
            continue
        }
        if (c == ESC) {
            // An escape with intermediate bytes, then its final one.
            var j = i + 1
            while (j < s.size && s[j] in 0x20..0x2F) j += 1
            i = j + 1
            continue
        }
        when {
            c == '\n'.code -> { row += 1; col = 0; room() }
            c == '\r'.code -> col = 0
            c == '\b'.code -> col = maxOf(col - 1, 0)
            c == '\t'.code || (c >= 0x20 && c !in 0x7F..0x9F) -> {
                room()
                val line = rows[row]
                while (line.size < col) line += Cell()
                if (col < line.size) line[col] = Cell(c, pen) else line += Cell(c, pen)
                col += 1
            }
        }
        i += 1
    }
    val out = StringBuilder()
    val tints = mutableListOf<Tint>()
    var n = 0
    var last = plain
    rows.forEachIndexed { k, r ->
        if (k > 0) { out.append('\n'); n += 1 }
        for (cell in r.dropLastWhile { it.pen == plain && (it.c == 0 || it.c == ' '.code) }) {
            out.appendCodePoint(if (cell.c == 0) ' '.code else cell.c)
            n += 1
            if (cell.pen == plain) continue
            val t = tints.lastOrNull()
            if (t != null && last == cell.pen && t.to == n - 1) { tints[tints.lastIndex] = t.copy(to = n); continue }
            tints += Tint(n - 1, n, cell.pen.fg, cell.pen.bg, cell.pen.marks, cell.pen.href)
            last = cell.pen
        }
    }
    return out.toString() to tints
}
