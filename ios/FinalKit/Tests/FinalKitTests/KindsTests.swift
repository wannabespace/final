import Foundation
import Testing
@testable import FinalKit

// lib/kinds_tests.blood's, lib/table_tests.blood's, lib/text_head_tests.blood's and
// lib/local_url_tests.blood's cases, the same rows.

@Test func aFilesExtensionNamesItsKindInAnyCase() {
    #expect(kindByExt("out/latency.PNG") == .image)
    #expect(kindByExt("logo.svg") == .image)
    #expect(kindByExt("report.pdf") == .pdf)
    #expect(kindByExt("demo.mp4") == .video)
    #expect(kindByExt("song.flac") == .audio)
    #expect(kindByExt("dash.html") == .web)
    #expect(kindByExt("bench.csv") == .table)
    #expect(kindByExt("notes.md") == .text)
    #expect(kindByExt("cube.usdz") == .model)
    #expect(kindByExt("scene.usda") == .model)
    #expect(kindByExt("deck.pptx") == .doc)
    #expect(kindByExt("build/App.dmg") == .other)
    #expect(kindByExt("Makefile") == nil)
    #expect(kindByExt("dir.d/noext") == nil)
    #expect(kindByExt("trailing.") == nil)
}

@Test func withNoExtensionTheFirstBytesNameIt() {
    #expect(kindByHead([0x25, 0x50, 0x44, 0x46, 0x2d]) == .pdf)
    #expect(kindByHead([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a]) == .image)
    #expect(kindByHead([0xff, 0xd8, 0xff, 0xe0]) == .image)
    #expect(kindByHead(Array("GIF89a".utf8)) == .image)
    #expect(kindByHead([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50]) == .image)
    #expect(kindByHead([0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70, 0x69, 0x73, 0x6f, 0x6d]) == .video)
    #expect(kindByHead([0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70, 0x68, 0x65, 0x69, 0x63]) == .image)
    #expect(kindByHead([0x49, 0x44, 0x33, 4]) == .audio)
    #expect(kindByHead([0x50, 0x4b, 0x03, 0x04]) == .other)
    #expect(kindByHead(Array("  <svg xmlns=".utf8)) == .image)
    #expect(kindByHead(Array("<?xml version=\"1.0\"?><svg>".utf8)) == .image)
    #expect(kindByHead(Array("<!DOCTYPE html><html>".utf8)) == .web)
    #expect(kindByHead(Array("hello".utf8)) == nil)
    #expect(kindByHead([]) == nil)
}

@Test func theExtensionWinsOverBytesThatSayOtherwiseAndTheTypeComesLast() {
    #expect(kindOf("fake.png", head: [0x25, 0x50, 0x44, 0x46]) == .image)
    #expect(kindOf("report-copy", head: [0x25, 0x50, 0x44, 0x46]) == .pdf)
    #expect(kindOf("README", head: Array("plain words".utf8), uti: "public.plain-text") == .text)
    #expect(kindOf("blob", head: [1, 2, 3]) == .other)
    #expect(kindOf("assets", head: [], uti: "public.folder", folder: true) == .folder)
}

@Test func anotherMachinesFileIsFetchedWithinItsKindsLimit() {
    #expect(farMost(.video) == 67_108_864 && farMost(.web) == 4_194_304 && farMost(.pdf) == pictureMost)
    #expect(readInline(.table) && readInline(.text) && !readInline(.pdf))
    #expect(pictureArgs("/w/b.csv", .table) == ["/w/b.csv", "262144", "262144"])
    #expect(pictureArgs("/w/d.mp4", .video) == ["/w/d.mp4", "67108864"])
}

@Test func theLineUnderAFileSaysItsKindPagesOrItemsAndSize() {
    #expect(shownDetail(.pdf, what: "PDF document", bytes: 340000, pages: 12) == "PDF · 12 pages · 332 KB")
    #expect(shownDetail(.other, what: "Disk Image", bytes: 50_331_648) == "Disk Image · 48.0 MB")
    #expect(shownDetail(.other, bytes: 2) == "File · 2 bytes")
    #expect(shownDetail(.folder, what: "Folder", bytes: 0, items: 14) == "Folder · 14 items")
    #expect(shownDetail(.folder, bytes: 0, items: 1) == "Folder · 1 item")
    #expect(shownDetail(.image, what: "GIF image", bytes: 4096, pages: 12) == "GIF image · animated · 4 KB")
}

@Test func aLocalAddressIsLocalhostOrALoopbackAddressItsHostComparedWhole() throws {
    let l = try #require(localAddress("http://localhost:5173/app?x=1"))
    #expect(l.host == "localhost" && l.port == 5173 && l.path == "/app?x=1" && l.origin == "http://localhost:5173" && l.name == "localhost:5173" && l.url == "http://localhost:5173/app?x=1")
    #expect(localAddress("https://127.0.0.1") != nil && localAddress("http://[::1]:8080")?.name == "[::1]:8080")
    #expect(localAddress("http://LOCALHOST:3000")?.url == "http://localhost:3000/")
    for t in ["http://localhost.evil.com", "http://localhost@evil.com", "http://evil.com@localhost", "http://127.0.0.1.nip.io:80", "http://example.com", "ftp://localhost", "localhost:5173", "http://localhost:0", "http://localhost:99999", "http://localhost:80a", "http://0.0.0.0:3000", "file:///tmp/a.html", "http://localhost:3000/a b"] {
        #expect(localAddress(t) == nil, "\(t)")
    }
}

private func sheetOf(_ s: String, _ most: Int, head: Bool = false) -> Sheet { readSheet(Data(s.utf8), tab: false, most: most, head: head) }

@Test func aCsvReadsAsItsHeaderAndRows() {
    let s = sheetOf("name,qty\napple,3\npear,12\n", 10)
    #expect(s.head == ["name", "qty"])
    #expect(s.rows == [["apple", "3"], ["pear", "12"]])
    #expect(s.cols == 2 && s.more == 0 && s.whole && !s.broken)
}

@Test func quotedFieldsKeepTheirCommasDoubledQuotesAndBreaksAsOneLine() {
    let s = sheetOf("a,b\n\"x, y\",\"say \"\"hi\"\"\"\n\"two\nlines\",z\n", 10)
    #expect(s.rows[0] == ["x, y", "say \"hi\""])
    #expect(s.rows[1] == ["two lines", "z"])
}

@Test func raggedRowsArePaddedToTheWidest() {
    let s = sheetOf("a\n1,2,3\n4\n", 10)
    #expect(s.cols == 3)
    #expect(s.head == ["a", "", ""])
    #expect(s.rows[1] == ["4", "", ""])
}

@Test func rowsPastTheLimitAreCountedNotHeld() {
    let s = sheetOf("h\n1\n2\n3\n4\n5\n", 2)
    #expect(s.rows.count == 2 && s.more == 3)
    #expect(tableMore(s, rows: 2, cols: 8) == "3 more rows")
    #expect(tableMore(s, rows: 1, cols: 8) == "4 more rows")
}

@Test func aHeadDropsItsCutLastLineAndDoesNotCountWhatFollows() {
    let s = sheetOf("h,i\n1,2\n3,4\n5,", 10, head: true)
    #expect(s.rows == [["1", "2"], ["3", "4"]])
    #expect(!s.whole)
    #expect(tableMore(s, rows: 12, cols: 8) == "More rows")
}

@Test func blankLinesAreNoRowsAByteOrderMarkNoHeader() {
    let s = sheetOf("\u{feff}h\n\n1\n\n", 10)
    #expect(s.head == ["h"])
    #expect(s.rows == [["1"]])
}

@Test func aBrokenQuoteStopsTheReadingAndSaysSo() {
    let s = sheetOf("h\n1\n\"open\n", 10)
    #expect(s.broken)
    #expect(s.rows == [["1"]])
}

@Test func columnsPastTheMostAreLeftOutAndTheLineSaysHowManyItHides() {
    #expect(tableMore(sheetOf("a,b,c\n1,2,3\n", 10), rows: 10, cols: 2) == "1 more column")
}

@Test func tsvByItsExtensionOrItsFirstLine() {
    #expect(tabSeparated("x.tsv", Data("a,b".utf8)))
    #expect(!tabSeparated("x.csv", Data("a\tb".utf8)))
    #expect(tabSeparated("x", Data("a\tb\n".utf8)))
    #expect(!tabSeparated("x", Data("a,b\tc\n".utf8)))
    #expect(readSheet(Data("a\tb\n1\t2\n".utf8), tab: true, most: 10, head: false).rows == [["1", "2"]])
}

@Test func numbersSortByValueWordsWithoutCaseEmptyCellsLast() {
    let rows = [["10"], ["9"], [""], ["1,200"], ["b"], ["A"], ["-3"]]
    #expect(sortedRows(rows, 0, down: false) == [6, 1, 0, 3, 5, 4, 2])
    #expect(sortedRows(rows, 0, down: true) == [4, 5, 3, 0, 1, 6, 2])
}

@Test func aTieKeepsTheRowsOrder() {
    let rows = [["x", "1"], ["y", "1"], ["z", "0"]]
    #expect(sortedRows(rows, 1, down: false) == [2, 0, 1])
    #expect(sortedRows(rows, 1, down: true) == [0, 1, 2])
}

@Test func cellsReadAsNumbers() {
    #expect(numberOf("$1,234.5") == 1234.5)
    #expect(numberOf("12%") == 12)
    #expect(numberOf("1e3") == 1000)
    #expect(numberOf("12 apples") == nil)
    #expect(numberOf("") == nil)
    #expect(numericCol([["1"], [""], ["2.5"]], 0))
    #expect(!numericCol([["1"], ["n/a"]], 0))
    #expect(!numericCol([[""]], 0))
}

@Test func columnsAreAsWideAsTheirLongestCellWithinBounds() {
    let ws = sheetWidths(["id", "description"], [["1", "x"], ["22", "a very long description that goes on and on and on and on"]], cols: 8)
    #expect(ws == [colLeast, colMost])
    #expect(sheetWidths(["a", "b", "c"], [], cols: 2).count == 2)
}

private func headOf(_ s: String, _ most: Int, head: Bool = false) -> TextHead { textHead(Data(s.utf8), most: most, head: head) }

@Test func aTextsFirstLinesAndHowManyFollow() {
    let h = headOf("one\ntwo\nthree\n", 2)
    #expect(h.lines == ["one", "two"] && h.more == 1 && h.whole)
    #expect(textMore(h) == "1 more line")
    #expect(textMore(headOf("a\nb", 5)) == "")
    #expect(headOf("a\nb", 5).lines == ["a", "b"])
}

@Test func aTextHeadDropsItsCutLastLineAndSaysMoreFollow() {
    let h = headOf("a\nb\ncu", 5, head: true)
    #expect(h.lines == ["a", "b"] && !h.whole)
    #expect(textMore(h) == "More lines")
}

@Test func tabsAsFourSpacesCarriageReturnsDropped() {
    #expect(headOf("\tx\r\ny\r\n", 5).lines == ["    x", "y"])
}
