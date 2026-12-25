import Testing
@testable import FinalKit

// lib/term_tests.blood's tints, with \u{1B} for its ~; offsets are of scalars here, of bytes there.
private func tty(_ s: String) -> String { s.replacingOccurrences(of: "~", with: "\u{1B}").replacingOccurrences(of: "#", with: "\u{7}") }

@Test func coloursAndMarksBecomeTintsOverPlainText() {
    let (text, tints) = termTinted(tty("A ~[31mred~[0m word, ~[1;32mbold green~[0m"))
    #expect(text == "A red word, bold green")
    #expect(tints == [Tint(from: 2, to: 5, fg: 2), Tint(from: 12, to: 22, fg: 3, marks: Tint.bold)])
    let (t2, k2) = termTinted(tty("~[38;5;196mX~[38;2;1;2;3mY~[38:2::4:5:6mZ~[48;5;21;97mW~[mV"))
    #expect(t2 == "XYZWV")
    #expect(k2 == [Tint(from: 0, to: 1, fg: 197), Tint(from: 1, to: 2, fg: Tint.trueColor | 0x010203), Tint(from: 2, to: 3, fg: Tint.trueColor | 0x040506), Tint(from: 3, to: 4, fg: 16, bg: 22)])
    let (t3, k3) = termTinted(tty("~[4mu~[24m ~[7mi~[27m ~[1;2mb~[22m ~[3mx~[23m ~[9ms~[29m"))
    #expect(t3 == "u i b x s")
    #expect(k3 == [Tint(from: 0, to: 1, marks: Tint.underline), Tint(from: 2, to: 3, marks: Tint.inverse), Tint(from: 4, to: 5, marks: Tint.bold | Tint.dim), Tint(from: 6, to: 7, marks: Tint.italic), Tint(from: 8, to: 9, marks: Tint.struck)])
    #expect(termTinted(tty("~[90mgrey~[39m")).1 == [Tint(from: 0, to: 4, fg: 9)])
    #expect(termTinted(tty("é ~[31mrouge~[0m")).1 == [Tint(from: 2, to: 7, fg: 2)])
}

@Test func otherSequencesGoAndOSC8IsALink() {
    #expect(termText(tty("~]0;a title#hi~[?25l there~[?25h~[2J~[H!~(B~7~8")) == "hi there!")
    let (text, tints) = termTinted(tty("see ~]8;;https://x.y/z~\\the docs~]8;;~\\ now"))
    #expect(text == "see the docs now")
    #expect(tints == [Tint(from: 4, to: 12, href: "https://x.y/z")])
    #expect(termText("[==    ] 30%\r[======] 99%\r\u{1B}[K[=======] 100%\n") == "[=======] 100%\n")
    #expect(termText("plain") == "plain" && termTinted("plain").1.isEmpty)
}
