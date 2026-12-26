package com.wannabespace.finalapp.kit

import kotlin.test.Test

class TermTests {
    // lib/term_tests.blood's tints, with \u{1B} for its ~; offsets are of scalars here, of bytes there.
    private fun tty(s: String): String = s.replace("~", "\u001B").replace("#", "\u0007")

    @Test fun coloursAndMarksBecomeTintsOverPlainText() {
        val (text, tints) = termTinted(tty("A ~[31mred~[0m word, ~[1;32mbold green~[0m"))
        expect(text == "A red word, bold green")
        expect(tints == listOf(Tint(from = 2, to = 5, fg = 2), Tint(from = 12, to = 22, fg = 3, marks = Tint.BOLD)))
        val (t2, k2) = termTinted(tty("~[38;5;196mX~[38;2;1;2;3mY~[38:2::4:5:6mZ~[48;5;21;97mW~[mV"))
        expect(t2 == "XYZWV")
        expect(k2 == listOf(Tint(from = 0, to = 1, fg = 197), Tint(from = 1, to = 2, fg = Tint.TRUE_COLOR or 0x010203), Tint(from = 2, to = 3, fg = Tint.TRUE_COLOR or 0x040506), Tint(from = 3, to = 4, fg = 16, bg = 22)))
        val (t3, k3) = termTinted(tty("~[4mu~[24m ~[7mi~[27m ~[1;2mb~[22m ~[3mx~[23m ~[9ms~[29m"))
        expect(t3 == "u i b x s")
        expect(k3 == listOf(Tint(from = 0, to = 1, marks = Tint.UNDERLINE), Tint(from = 2, to = 3, marks = Tint.INVERSE), Tint(from = 4, to = 5, marks = Tint.BOLD or Tint.DIM), Tint(from = 6, to = 7, marks = Tint.ITALIC), Tint(from = 8, to = 9, marks = Tint.STRUCK)))
        expect(termTinted(tty("~[90mgrey~[39m")).second == listOf(Tint(from = 0, to = 4, fg = 9)))
        expect(termTinted(tty("é ~[31mrouge~[0m")).second == listOf(Tint(from = 2, to = 7, fg = 2)))
    }

    @Test fun otherSequencesGoAndOSC8IsALink() {
        expect(termText(tty("~]0;a title#hi~[?25l there~[?25h~[2J~[H!~(B~7~8")) == "hi there!")
        val (text, tints) = termTinted(tty("see ~]8;;https://x.y/z~\\the docs~]8;;~\\ now"))
        expect(text == "see the docs now")
        expect(tints == listOf(Tint(from = 4, to = 12, href = "https://x.y/z")))
        expect(termText("[==    ] 30%\r[======] 99%\r\u001B[K[=======] 100%\n") == "[=======] 100%\n")
        expect(termText("plain") == "plain" && termTinted("plain").second.isEmpty())
    }
}
