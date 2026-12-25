import Testing

@Test func aLongReplyIsCutAtItsParagraphs() {
    #expect(replyParts("One.\n\nTwo.") == ["One.\n\nTwo."])
    let long = (1...30).map { "P\($0)." }.joined(separator: "\n\n")
    let parts = replyParts(long, most: 12)
    #expect(parts.count == 3 && parts[0].hasPrefix("P1.") && parts[1].hasPrefix("P13.") && parts[2].hasSuffix("P30."))
    #expect(parts.joined(separator: "\n\n") == long)
    // Never inside a fence.
    let fence = "A.\n\n```\nx\n\ny\n\nz\n```\n\nB."
    #expect(replyParts(fence, most: 2) == ["A.\n\n```\nx\n\ny\n\nz\n```", "B."])
}
import Foundation
@testable import FinalKit

// lib/pr_link_tests.blood, lib/paths_tests.blood and lib/commits_tests.blood, as the phone reads them.

@Test func aPullRequestsAddressReadsAsItsReference() {
    #expect(prName("https://github.com/acme/app/pull/42") == "acme/app#42")
    #expect(prName("https://github.com/acme/app/pull/42/files") == "acme/app#42")
    #expect(prName("https://gitlab.com/g/sub/app/-/merge_requests/7") == "g/sub/app!7")
    #expect(prName("https://bitbucket.org/t/r/pull-requests/3?x=1") == "t/r#3")
    #expect(prName("https://github.com/acme/app/issues/42") == "")
    #expect(prName("https://github.com/acme/app/pull/042") == "")
    #expect(prName("ftp://github.com/acme/app/pull/42") == "")
}

@Test func pathsAsTheMacReadsThem() {
    #expect(mayBePath("src/app.py") && mayBePath("README.md") && mayBePath(".env") && mayBePath("/etc/hosts"))
    #expect(!mayBePath("1.2.3") && !mayBePath("https://x.y/z") && !mayBePath("*.py") && !mayBePath("/") && !mayBePath("3.5s"))
    #expect(splitLine("a.swift:12:5") == ("a.swift", 12, 5) && splitLine("a.swift:12") == ("a.swift", 12, 0) && splitLine("a:b") == ("a:b", 0, 0))
    let spots = pathSpots("See /Users/me/app/main.swift:42, and **src/x.py** then 1.2.3.")
    #expect(spots.map(\.path) == ["/Users/me/app/main.swift", "src/x.py"])
    #expect(spots[0].line == 42 && surePath(spots[0]) && !surePath(spots[1]))
    #expect(!surePath(PathAt(from: 0, to: 5, path: "/usr/bin")))
    #expect(fileURLPath("file:///a%20b/c.txt") == "/a b/c.txt")
}

@Test func aReplysPathsAndPullRequestsAreLinked() {
    let md = linkReply("Fixed /srv/app/main.py:12 and https://github.com/a/b/pull/9.\n```\n/srv/app/main.py\n```\nIn `/srv/x.txt` and [docs](https://x.y), <https://q.r>")
    let lines = md.components(separatedBy: "\n")
    #expect(lines[0] == "Fixed [/srv/app/main.py:12](finalpath://path?p=/srv/app/main.py&l=12) and [a/b#9](https://github.com/a/b/pull/9).")
    #expect(lines[2] == "/srv/app/main.py")
    #expect(lines[4] == "In [`/srv/x.txt`](finalpath://path?p=/srv/x.txt) and [docs](https://x.y), <https://q.r>")
    #expect(linkedPath(URL(string: "finalpath://path?p=/srv/app/main.py&l=12")!)! == ("/srv/app/main.py", 12))
    #expect(linkReply("plain words") == "plain words")
}

@Test func theCommitsATurnMade() {
    let out = "[main 3f2a1bc] Fix the parser\n 1 file changed\n[main (root-commit) 0a1b2c3d] First\n[detached HEAD 9e8f7a6] Try a thing\n[main 3f2a1bc] Fix the parser"
    #expect(commitsSaid(out) == [Commit(hash: "3f2a1bc", subject: "Fix the parser"), Commit(hash: "0a1b2c3d", subject: "First"), Commit(hash: "9e8f7a6", subject: "Try a thing")])
    for s in ["[main] x", "[main ZZZZZZZ] x", "[a b 3f2a1bc] x", "[main 3f2a1bc]", "  [main 3f2a1bc] x"] { #expect(commitsSaid(s).isEmpty) }
    var git = Item(kind: .tool, detail: "git commit -m x"); git.output = "[main 3f2a1bc] Fix"
    var echo = Item(kind: .tool, detail: "echo"); echo.output = "[main 1234567] Not git"
    #expect(turnCommits([git, echo, git]) == [Commit(hash: "3f2a1bc", subject: "Fix")])
}
