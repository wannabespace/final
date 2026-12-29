package com.wannabespace.finalapp.kit

import kotlin.test.Test

/** KindsTests.swift's cases (lib/kinds_tests.blood's, lib/table_tests.blood's and
 *  lib/text_head_tests.blood's), the same rows. */
class KindsTests {
    @Test fun aFilesExtensionNamesItsKindInAnyCase() {
        val rows = mapOf(
            "out/latency.PNG" to ShownKind.Image, "logo.svg" to ShownKind.Image, "report.pdf" to ShownKind.Pdf, "demo.mp4" to ShownKind.Video,
            "song.flac" to ShownKind.Audio, "dash.html" to ShownKind.Web, "bench.csv" to ShownKind.Table, "notes.md" to ShownKind.Text,
            "cube.usdz" to ShownKind.Model, "scene.usda" to ShownKind.Model, "deck.pptx" to ShownKind.Doc, "build/App.dmg" to ShownKind.Other,
            "Makefile" to null, "dir.d/noext" to null, "trailing." to null,
        )
        for ((name, kind) in rows) expect(kindByExt(name) == kind)
    }

    @Test fun withNoExtensionTheFirstBytesNameIt() {
        fun head(vararg b: Int) = kindByHead(ByteArray(b.size) { b[it].toByte() })
        fun said(s: String) = kindByHead(s.toByteArray())
        expect(said("%PDF-") == ShownKind.Pdf && head(0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a) == ShownKind.Image && head(0xff, 0xd8, 0xff, 0xe0) == ShownKind.Image)
        expect(said("GIF89a") == ShownKind.Image && head(0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50) == ShownKind.Image)
        expect(said("\u0000\u0000\u0000\u0018ftypisom") == ShownKind.Video && said("\u0000\u0000\u0000\u0018ftypheic") == ShownKind.Image)
        expect(said("ID3\u0004") == ShownKind.Audio && said("PK\u0003\u0004") == ShownKind.Other)
        expect(said("  <svg xmlns=") == ShownKind.Image && said("<?xml version=\"1.0\"?><svg>") == ShownKind.Image && said("<!DOCTYPE html><html>") == ShownKind.Web)
        expect(said("hello") == null && said("") == null)
    }

    @Test fun theLineUnderAFileSaysItsKindAndItsSizeOrItems() {
        expect(shownDetail(ShownKind.Other, 2) == "File · 2 bytes" && shownDetail(ShownKind.Pdf, 340_000) == "PDF · 332 KB" && shownDetail(ShownKind.Video, 50_331_648) == "Video · 48.0 MB")
        expect(shownDetail(ShownKind.Folder, 0, 14) == "Folder · 14 items" && shownDetail(ShownKind.Folder, 0, 1) == "Folder · 1 item")
    }

    private fun sheet(s: String, most: Int, head: Boolean = false) = readSheet(s.toByteArray(), false, most, head)

    @Test fun aCsvReadsAsItsHeaderAndRows() {
        expect(sheet("name,qty\napple,3\npear,12\n", 10) == Sheet(listOf("name", "qty"), listOf(listOf("apple", "3"), listOf("pear", "12")), 2))
        expect(sheet("a,b\n\"x, y\",\"say \"\"hi\"\"\"\n\"two\nlines\",z\n", 10).rows == listOf(listOf("x, y", "say \"hi\""), listOf("two lines", "z")))
        val ragged = sheet("a\n1,2,3\n4\n", 10)
        expect(ragged.cols == 3 && ragged.head == listOf("a", "", "") && ragged.rows[1] == listOf("4", "", ""))
        val blank = sheet("\uFEFFh\n\n1\n\n", 10)
        expect(blank.head == listOf("h") && blank.rows == listOf(listOf("1")))
        val open = sheet("h\n1\n\"open\n", 10)
        expect(open.broken && open.rows == listOf(listOf("1")))
    }

    @Test fun rowsPastTheLimitAreCountedAndAHeadDropsItsCutLastLine() {
        val s = sheet("h\n1\n2\n3\n4\n5\n", 2)
        expect(s.rows.size == 2 && s.more == 3 && tableMore(s, 2, 8) == "3 more rows" && tableMore(s, 1, 8) == "4 more rows")
        val h = sheet("h,i\n1,2\n3,4\n5,", 10, true)
        expect(h.rows == listOf(listOf("1", "2"), listOf("3", "4")) && !h.whole && tableMore(h, 12, 8) == "More rows")
        expect(tableMore(sheet("a,b,c\n1,2,3\n", 10), 10, 2) == "1 more column")
    }

    @Test fun tsvByItsExtensionOrItsFirstLine() {
        expect(tabSeparated("x.tsv", "a,b".toByteArray()) && !tabSeparated("x.csv", "a\tb".toByteArray()))
        expect(tabSeparated("x", "a\tb\n".toByteArray()) && !tabSeparated("x", "a,b\tc\n".toByteArray()))
        expect(readSheet("a\tb\n1\t2\n".toByteArray(), true, 10, false).rows == listOf(listOf("1", "2")))
    }

    @Test fun numbersSortByValueWordsWithoutCaseEmptyCellsLast() {
        val rows = listOf("10", "9", "", "1,200", "b", "A", "-3").map { listOf(it) }
        expect(sortedRows(rows, 0, false) == listOf(6, 1, 0, 3, 5, 4, 2) && sortedRows(rows, 0, true) == listOf(4, 5, 3, 0, 1, 6, 2))
        val ties = listOf(listOf("x", "1"), listOf("y", "1"), listOf("z", "0"))
        expect(sortedRows(ties, 1, false) == listOf(2, 0, 1) && sortedRows(ties, 1, true) == listOf(0, 1, 2))
        expect(numberOf("$1,234.5") == 1234.5 && numberOf("12%") == 12.0 && numberOf("1e3") == 1000.0 && numberOf("12 apples") == null && numberOf("") == null)
        expect(numericCol(listOf(listOf("1"), listOf(""), listOf("2.5")), 0) && !numericCol(listOf(listOf("1"), listOf("n/a")), 0) && !numericCol(listOf(listOf("")), 0))
        expect(sheetWidths(listOf("id", "description"), listOf(listOf("1", "x"), listOf("22", "a very long description that goes on and on and on and on")), 8) == listOf(COL_LEAST, COL_MOST))
    }

    private fun lines(s: String, most: Int, head: Boolean = false) = textHead(s.toByteArray(), most, head)

    @Test fun aTextsFirstLinesAndHowManyFollow() {
        val h = lines("one\ntwo\nthree\n", 2)
        expect(h == TextHead(listOf("one", "two"), 1) && textMore(h) == "1 more line" && lines("a\nb", 5) == TextHead(listOf("a", "b")) && textMore(lines("a\nb", 5)) == "")
        val cut = lines("a\nb\ncu", 5, true)
        expect(cut.lines == listOf("a", "b") && textMore(cut) == "More lines" && lines("\tx\r\ny\r\n", 5).lines == listOf("    x", "y"))
    }

    @Test fun aUtf16TextReadsByItsMarkAndAZeroByteIsNoText() {
        val u = "one\nпривіт\n"
        for (d in listOf(byteArrayOf(-1, -2) + u.toByteArray(Charsets.UTF_16LE), byteArrayOf(-2, -1) + u.toByteArray(Charsets.UTF_16BE))) expect(textHead(d, 5, false).lines == listOf("one", "привіт") && isText(d))
        expect(isText("all: build\n".toByteArray()) && !isText(byteArrayOf(1, 0, 2)) && !isText(ByteArray(0)))
    }
}
