package com.wannabespace.finalapp.kit

import kotlin.test.Test

class LinksTests {
    @Test fun aLongReplyIsCutAtItsParagraphs() {
        expect(replyParts("One.\n\nTwo.") == listOf("One.\n\nTwo."))
        val long = (1..30).joinToString("\n\n") { "P${it}." }
        val parts = replyParts(long, most = 12)
        expect(parts.size == 3 && parts[0].startsWith("P1.") && parts[1].startsWith("P13.") && parts[2].endsWith("P30."))
        expect(parts.joinToString("\n\n") == long)
        // Never inside a fence.
        val fence = "A.\n\n```\nx\n\ny\n\nz\n```\n\nB."
        expect(replyParts(fence, most = 2) == listOf("A.\n\n```\nx\n\ny\n\nz\n```", "B."))
    }

    @Test fun aReplyBeingWrittenShowsItsWholeBlocks() {
        expect(wholeBlocks("The first par") == "" && wholeBlocks("The first.\n") == "")
        expect(wholeBlocks("The first.\n\n") == "The first." && wholeBlocks("The first.\n\nThe sec") == "The first.")
        expect(wholeBlocks("A.\n\n```\nx\n\ny") == "A." && wholeBlocks("A.\n\n```\nx\n\ny\n```\n\nB") == "A.\n\n```\nx\n\ny\n```")
    }

    // lib/pr_link_tests.blood, lib/paths_tests.blood and lib/commits_tests.blood, as the phone reads them.

    @Test fun aPullRequestsAddressReadsAsItsReference() {
        expect(prName("https://github.com/acme/app/pull/42") == "acme/app#42")
        expect(prName("https://github.com/acme/app/pull/42/files") == "acme/app#42")
        expect(prName("https://gitlab.com/g/sub/app/-/merge_requests/7") == "g/sub/app!7")
        expect(prName("https://bitbucket.org/t/r/pull-requests/3?x=1") == "t/r#3")
        expect(prName("https://github.com/acme/app/issues/42") == "")
        expect(prName("https://github.com/acme/app/pull/042") == "")
        expect(prName("ftp://github.com/acme/app/pull/42") == "")
    }

    @Test fun pathsAsTheMacReadsThem() {
        expect(mayBePath("src/app.py") && mayBePath("README.md") && mayBePath(".env") && mayBePath("/etc/hosts"))
        expect(!mayBePath("1.2.3") && !mayBePath("https://x.y/z") && !mayBePath("*.py") && !mayBePath("/") && !mayBePath("3.5s"))
        expect(splitLine("a.swift:12:5") == Triple("a.swift", 12, 5) && splitLine("a.swift:12") == Triple("a.swift", 12, 0) && splitLine("a:b") == Triple("a:b", 0, 0))
        val spots = pathSpots("See /Users/me/app/main.swift:42, and **src/x.py** then 1.2.3.")
        expect(spots.map { it.path } == listOf("/Users/me/app/main.swift", "src/x.py"))
        expect(spots[0].line == 42 && surePath(spots[0]) && !surePath(spots[1]))
        expect(!surePath(PathAt(from = 0, to = 5, path = "/usr/bin")))
        expect(fileURLPath("file:///a%20b/c.txt") == "/a b/c.txt")
    }

    @Test fun aReplysPathsAndPullRequestsAreLinked() {
        val md = linkReply("Fixed /srv/app/main.py:12 and https://github.com/a/b/pull/9.\n```\n/srv/app/main.py\n```\nIn `/srv/x.txt` and [docs](https://x.y), <https://q.r>")
        val lines = md.split('\n')
        expect(lines[0] == "Fixed [/srv/app/main.py:12](finalpath://path?p=/srv/app/main.py&l=12) and [a/b#9](https://github.com/a/b/pull/9).")
        expect(lines[2] == "/srv/app/main.py")
        expect(lines[4] == "In [`/srv/x.txt`](finalpath://path?p=/srv/x.txt) and [docs](https://x.y), <https://q.r>")
        expect(linkedPath("finalpath://path?p=/srv/app/main.py&l=12") == ("/srv/app/main.py" to 12))
        expect(linkReply("plain words") == "plain words")
    }

    @Test fun theCommitsATurnMade() {
        val out = "[main 3f2a1bc] Fix the parser\n 1 file changed\n[main (root-commit) 0a1b2c3d] First\n[detached HEAD 9e8f7a6] Try a thing\n[main 3f2a1bc] Fix the parser"
        expect(commitsSaid(out) == listOf(Commit(hash = "3f2a1bc", subject = "Fix the parser"), Commit(hash = "0a1b2c3d", subject = "First"), Commit(hash = "9e8f7a6", subject = "Try a thing")))
        for (s in listOf("[main] x", "[main ZZZZZZZ] x", "[a b 3f2a1bc] x", "[main 3f2a1bc]", "  [main 3f2a1bc] x")) { expect(commitsSaid(s).isEmpty()) }
        val git = Item(Kind.Tool, detail = "git commit -m x", output = "[main 3f2a1bc] Fix")
        val echo = Item(Kind.Tool, detail = "echo", output = "[main 1234567] Not git")
        expect(turnCommits(listOf(git, echo, git)) == listOf(Commit(hash = "3f2a1bc", subject = "Fix")))
    }
}
