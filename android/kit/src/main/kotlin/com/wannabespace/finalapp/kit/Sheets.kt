package com.wannabespace.finalapp.kit

import java.io.ByteArrayOutputStream
import java.util.Locale

// A CSV or TSV file's head as a table and a text file's first lines (lib/table.blood and
// lib/text_head.blood), for a reply to show them as the Mac does.

/** The rows and columns a reply shows of a table, the most the full screen holds, and the most columns
 *  either keeps (SHOW_TABLE_ROWS, SHOW_TABLE_COLS, TABLE_ROWS_MOST, TABLE_COLS_MOST). */
const val SHOW_TABLE_ROWS = 12
const val SHOW_TABLE_COLS = 8
const val TABLE_ROWS_MOST = 5000
const val TABLE_COLS_MOST = 64

/** A table as read (Sheet): its header, its rows (each as many cells as the widest row held), how many
 *  rows came after those held, whether that count is the file's (false for a head), and whether the
 *  reading stopped at a record it could not read. */
data class Sheet(val head: List<String> = emptyList(), val rows: List<List<String>> = emptyList(), val cols: Int = 0, val more: Int = 0, val whole: Boolean = true, val broken: Boolean = false)

/** Whether [data], a file's start, reads as text: some of it, and no zero byte but UTF-16's. */
fun isText(data: ByteArray): Boolean = data.isNotEmpty() && 0.toByte() !in plainText(data)

/** [data] as UTF-8: UTF-16 with its byte order mark read, anything else as it is. */
internal fun plainText(data: ByteArray): ByteArray {
    val mark = if (data.size < 2) 0 else (data[0].toInt() and 255 shl 8) or (data[1].toInt() and 255)
    return if (mark == 0xfffe || mark == 0xfeff) String(data, 0, data.size and 1.inv(), Charsets.UTF_16).toByteArray() else data
}

/** Whether file [name] is read with tabs: a .tsv, or one whose first line has tabs and no comma
 *  (tab_separated). */
fun tabSeparated(name: String, data: ByteArray): Boolean {
    if (name.endsWith(".tsv", true)) return true
    if (name.endsWith(".csv", true)) return false
    val line = data.takeWhile { it != '\n'.code.toByte() }
    return '\t'.code.toByte() in line && ','.code.toByte() !in line
}

/** Reads [data] ([tab]: TSV, else CSV, quoted fields as RFC 4180 has them) into a sheet of its header
 *  and at most [most] rows; a [head] is the start of a longer file, what follows its last line break
 *  left out and the rows past those held not counted (read_sheet). */
fun readSheet(data: ByteArray, tab: Boolean, most: Int, head: Boolean): Sheet {
    val lf = '\n'.code.toByte()
    val cr = '\r'.code.toByte()
    val quote = '"'.code.toByte()
    val sep = (if (tab) '\t' else ',').code.toByte()
    var bytes = plainText(data)
    if (head) bytes = bytes.copyOf(bytes.lastIndexOf(lf) + 1)
    if (String(bytes, 0, minOf(3, bytes.size), Charsets.UTF_8) == "\uFEFF") bytes = bytes.copyOfRange(3, bytes.size)
    var top: List<String>? = null
    val rows = ArrayList<List<String>>()
    var cols = 0
    var more = 0
    var broken = false
    var record = ArrayList<String>()
    val field = ByteArrayOutputStream()
    fun endField() { record.add(String(field.toByteArray(), Charsets.UTF_8)); field.reset() }
    fun take() {
        val r = record
        record = ArrayList()
        // A blank line is no row.
        if (r.isEmpty() || (r.size == 1 && r[0].isEmpty())) return
        if (top != null && rows.size >= most) { more += 1; return }
        val cells = r.take(TABLE_COLS_MOST).map { it.replace("\r\n", " ").replace('\n', ' ').replace('\r', ' ').trim() }
        cols = maxOf(cols, cells.size)
        if (top == null) top = cells else rows.add(cells)
    }
    var i = 0
    while (i < bytes.size) {
        val c = bytes[i]
        if (c == quote && field.size() == 0) {
            // A quoted field: to its closing quote, a doubled quote one quote.
            i += 1
            var closed = false
            while (i < bytes.size) {
                if (bytes[i] == quote) {
                    if (i + 1 < bytes.size && bytes[i + 1] == quote) { field.write(quote.toInt()); i += 2; continue }
                    closed = true; i += 1; break
                }
                field.write(bytes[i].toInt()); i += 1
            }
            if (!closed || (i < bytes.size && bytes[i] != sep && bytes[i] != lf && bytes[i] != cr)) { broken = true; break }
            continue
        }
        when (c) {
            sep -> { endField(); i += 1 }
            cr, lf -> { endField(); take(); i += if (c == cr && i + 1 < bytes.size && bytes[i + 1] == lf) 2 else 1 }
            else -> { field.write(c.toInt()); i += 1 }
        }
    }
    if (!broken && (field.size() > 0 || record.isNotEmpty())) { endField(); take() }
    // Every row as wide as the widest, the header too.
    fun padded(r: List<String>) = r + List(cols - r.size) { "" }
    return Sheet(padded(top ?: emptyList()), rows.map { padded(it) }, cols, more, !head, broken)
}

/** A cell's number: digits with a sign, a point, thousands' commas, a leading currency sign or a
 *  trailing percent; null for anything else (number_of). */
fun numberOf(cell: String): Double? {
    val t = cell.trim().removePrefix("$").removeSuffix("%").replace(",", "")
    return if (t.isEmpty() || !t.all { it in "0123456789.-+eE" }) null else t.toDoubleOrNull()
}

/** Whether column [col] holds numbers, every cell but the empty, so it is set to the right (numeric_col). */
fun numericCol(rows: List<List<String>>, col: Int): Boolean {
    val cells = rows.map { it.getOrElse(col) { "" } }.filter { it.isNotBlank() }
    return cells.isNotEmpty() && cells.all { numberOf(it) != null }
}

/** The order of [rows] sorted by column [col] ([down]: largest first): numbers by value and before
 *  words, words without regard to case, empty cells last either way, ties in their order (sorted_rows). */
fun sortedRows(rows: List<List<String>>, col: Int, down: Boolean): List<Int> {
    val cells = rows.map { it.getOrElse(col) { "" }.trim() }
    val numbers = cells.map { numberOf(it) }
    val low = cells.map { it.lowercase(Locale.ROOT) }
    val order = Comparator<Int> { a, b ->
        val p = numbers[a]
        val q = numbers[b]
        if (p != null && q != null) p.compareTo(q) else if (p != null) -1 else if (q != null) 1 else low[a].compareTo(low[b])
    }
    return rows.indices.sortedWith(compareBy<Int> { cells[it].isEmpty() }.then(if (down) order.reversed() else order))
}

/** The line under a table: how many more rows and columns there are than it shows, "" when it shows
 *  them all (table_more). */
fun tableMore(s: Sheet, rows: Int, cols: Int): String {
    val n = maxOf(0, s.rows.size - rows) + s.more
    val wide = s.cols - cols
    return listOfNotNull(
        if (!s.whole) "More rows" else if (n > 0) "$n more ${if (n == 1) "row" else "rows"}" else null,
        if (wide > 0) "$wide more ${if (wide == 1) "column" else "columns"}" else null,
    ).joinToString(" · ")
}

/** A column's width from its cells: its characters at about the body's average advance, between the
 *  narrowest and the widest (CELL_CHAR_W, COL_LEAST, COL_MOST). */
const val CELL_CHAR_W = 8.2
const val COL_LEAST = 44.0
const val COL_MOST = 240.0

/** The widths of the first [cols] columns of [head] and [rows], by their longest cell (the header's
 *  counted a little wider) (sheet_widths). */
fun sheetWidths(head: List<String>, rows: List<List<String>>, cols: Int): List<Double> = (0 until minOf(cols, head.size)).map { k ->
    val longest = maxOf(head[k].length * 1.08, rows.maxOfOrNull { it.getOrElse(k) { "" }.length }?.toDouble() ?: 0.0)
    kotlin.math.ceil((longest * CELL_CHAR_W + 2).coerceIn(COL_LEAST, COL_MOST))
}

/** The lines a reply shows of a text file (SHOW_TEXT_LINES). */
const val SHOW_TEXT_LINES = 16

/** A text's first lines (tabs as four spaces) and how many follow, or, for a head, only that more may
 *  (TextHead). */
data class TextHead(val lines: List<String> = emptyList(), val more: Int = 0, val whole: Boolean = true)

/** [data]'s first [most] lines; a [head] is the start of a longer file, its cut last line left out
 *  (text_head). */
fun textHead(data: ByteArray, most: Int, head: Boolean): TextHead {
    val all = String(plainText(data), Charsets.UTF_8).split('\n')
    // A last line with no break after it is cut where the head ends, unless the file ends there.
    val kept = if ((head && all.size > 1) || (!head && all.last().isEmpty())) all.dropLast(1) else all
    return TextHead(kept.take(most).map { it.removeSuffix("\r").replace("\t", "    ") }, maxOf(0, kept.size - most), !head)
}

/** The line under a text's first lines: how many more there are, "" when it shows them all (text_more). */
fun textMore(h: TextHead): String = if (!h.whole) "More lines" else if (h.more == 0) "" else "${h.more} more ${if (h.more == 1) "line" else "lines"}"
