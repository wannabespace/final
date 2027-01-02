package com.wannabespace.finalapp.kit

import kotlin.test.Test

class ReadersTests {
    @Test fun uncommittedLines() {
        expect(scanChanges("branch\tmain\nhere\t3\t128\t14\ntop\n") == Scan("main", "+128 −14"))
        expect(scanChanges("branch\tmain\nhere\t0\t0\t0\n") == Scan("main", "") && scanChanges("") == Scan("", ""))
        expect(changesNote("2", "7", "0") == "+7" && changesNote("2", "0", "3") == "−3")
        // A binary file, a mode or an empty file: something moved, and no line says so.
        expect(changesNote("1", "0", "0") == "1 file" && changesNote("4", "0", "0") == "4 files")
        expect(changesSaid("+128 −14") == "128 lines added, 14 removed, uncommitted")
        expect(changesSaid("+1") == "1 line added, uncommitted" && changesSaid("−3") == "3 lines removed, uncommitted" && changesSaid("1 file") == "1 file uncommitted")
    }

    @Test fun markdownBlocks() {
        val md = """
        # Title
        Some **bold** text
        and more.

        - [x] done
        - [ ] todo
          nested line

        1. one
        2. two

        > quoted

        | a | b |
        |:--|--:|
        | 1 | 2 |

        ```swift
        let x = 1
        ```
        ---
        """.trimIndent()
        val b = parseMarkdown(md)
        expect(b[0] == Block.Heading(1, "Title"))
        expect(b[1] == Block.Paragraph("Some **bold** text\nand more."))
        val todo = b[2] as Block.Listing
        val items = todo.items
        expect(!todo.ordered && items.size == 2 && items[0].task == true && items[1].task == false)
        expect(items[1].blocks == listOf(Block.Paragraph("todo\nnested line")))
        val steps = b[3] as Block.Listing
        expect(steps.ordered && steps.items.size == 2)
        expect(b[4] == Block.Quote(listOf(Block.Paragraph("quoted"))))
        expect(b[5] == Block.Table(header = listOf("a", "b"), align = listOf(Align.Leading, Align.Trailing), rows = listOf(listOf("1", "2"))))
        expect(b[6] == Block.Code("swift", "let x = 1"))
        expect(b[7] == Block.Rule)
        expect(parseMarkdown("\u0060\u0060\u0060\nhalf") == listOf(Block.Code("", "half")))
    }

    @Test fun typedMachines() {
        expect(typed("me@host").place == "ssh://me@host")
        expect(typed("host:2222").place == "ssh://host:2222")
        expect(typed("host:/srv/app").place == "ssh://host/srv/app")
        expect(typed("ssh -p 32222 -l sandbox 127.0.0.1").place == "ssh://sandbox@127.0.0.1:32222")
        val t = typed("ssh -i ~/.ssh/k -J jump me@box")
        expect(t.place == "ssh://me@box")
        expect(t.hint.contains("its key and a jump host"))
        expect(typed("a/b").place == "")
        val r = Remote.of("ssh://me@mini.tail1.ts.net:2222/home/me/app")!!
        expect(r.user == "me" && r.bare == "mini.tail1.ts.net" && r.port == 2222 && r.name == "mini" && r.path == "/home/me/app")
        expect(Remote.of("/local") == null)
    }

    @Test fun troubleSaysWhatToDo() {
        expect(trouble("permission denied (publickey)", "mini") == "mini refused this phone's key: add it to ~/.ssh/authorized_keys there.")
        expect(lasting(trouble("permission denied (publickey)", "mini")))
        expect(!lasting(trouble("connection refused", "mini")))
    }

    @Test fun worktreesWhereverTheyLie() {
        val trees = scanTrees("branch\tmain\ntree\t/p\tmain\t0\t1\t2\t0\ntree\t/p.worktrees/calm\tcalm\t0\t3\t128\t14\ntree\t/t/ab/p\tleft\t0\t0\t0\t0\nloose\t/t/cd/p\tab12cd3\t1\t2\t0\n", "/p")
        expect(trees.map { it.name } == listOf("calm", "ab/p", "cd/p") && trees.map { it.branch } == listOf("calm", "left", "ab12cd3") && trees[1].path == "/t/ab/p")
    }

    @Test fun projectsAndFolders() {
        expect(unreadChats("final: could not read the chats here (database is locked)\n") == "could not read the chats here (database is locked)" && unreadChats("cwd\t/a\n") == null)
        val p = parseProjects("cwd\t/a\n\ncwd\t/b\n\ncwd\t/a.worktrees/x\n")
        expect(p.map { it.path } == listOf("/a", "/b"))
        expect(p[0].chats == 2)
        val f = parseFolders("/home/u\nsrc/\nnotes.txt\napp/\n")
        expect(f?.at == "/home/u" && f?.folders == listOf("src", "app"))
        // A folder that is a project there by another name (a link) is opened by that one.
        val h = folder("final-link")
        sh("mkdir -p \"\$1/real/a\"; ln -s \"\$1/real\" \"\$1/link\"", listOf(h.path))
        expect(parseFolders(sh(Script.folders, listOf("${h.path}/real", "/", "${h.path}/link"))) == Folders("${h.path}/link", listOf("a")))
        expect(Script.output("motd\nfinal-out\nhello") == "hello")
    }

    @Test fun jobsLeftRunning() {
        val out = "100\n200\nfinal-ps\n  100   100 00:05 /bin/zsh -c x\n  101   100 01:02:03 /usr/bin/python3 -m http.server\n  201   200 00:10 node a.js\n"
        val jobs = leftRunning(out)
        expect(jobs == listOf(Job(pid = 201, group = 200, command = "node a.js", secs = 10)))
        expect(etime("1-00:00:01") == 86401)
    }

    @Test fun keysReadAndWrite() {
        val key = DeviceKey.make()
        val line = key.line("final@android")
        expect(line.startsWith("ssh-ed25519 "))
        expect(fingerprint(line).startsWith("SHA256:"))
    }

    @Test fun forgettingAMachineForgetsItsKey() {
        Kept.shelf = MemoryShelf()
        val address = "ssh://qa@forget-test.local:2222"
        val id = Remote.of(address)!!.hostID
        expect(id == "[forget-test.local]:2222")
        Kept.machines = Kept.machines + listOf(Kept.Machine(address, Provider.Ssh))
        KnownHosts.trust(id, "ssh-ed25519 AAAA")
        expect(KnownHosts.known(id) == "ssh-ed25519 AAAA")
        Kept.forget(address)
        expect(KnownHosts.known(id) == null)
        expect(Kept.machines.none { it.address == address })
    }
}
