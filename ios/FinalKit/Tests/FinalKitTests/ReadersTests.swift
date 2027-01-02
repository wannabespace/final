import Testing
import Foundation
@testable import FinalKit

@Test func uncommittedLines() {
    #expect(scanChanges("branch\tmain\nhere\t3\t128\t14\ntop\n") == ("main", "+128 −14"))
    #expect(scanChanges("branch\tmain\nhere\t0\t0\t0\n") == ("main", "") && scanChanges("") == ("", ""))
    #expect(changesNote("2", "7", "0") == "+7" && changesNote("2", "0", "3") == "−3")
    // A binary file, a mode or an empty file: something moved, and no line says so.
    #expect(changesNote("1", "0", "0") == "1 file" && changesNote("4", "0", "0") == "4 files")
    #expect(changesSaid("+128 −14") == "128 lines added, 14 removed, uncommitted")
    #expect(changesSaid("+1") == "1 line added, uncommitted" && changesSaid("−3") == "3 lines removed, uncommitted" && changesSaid("1 file") == "1 file uncommitted")
}

@Test func worktreesWithWhatIsUncommitted() {
    let out = "branch\tmain\nhere\t1\t2\t0\ntree\t/p\tmain\t0\t1\t2\t0\ntree\t/p.worktrees/calm\tcalm\t0\t3\t128\t14\ntree\t/p.worktrees/dark\tdark\t1\t0\t0\t0\ntree\t/q.worktrees/x\tx\t0\t1\t1\t1\ntree\t/t/ab/p\tleft\t0\t0\t0\t0\nloose\t/t/cd/p\tab12cd3\t1\t2\t0\n"
    let trees = scanTrees(out, of: "/p")
    #expect(trees.map(\.path) == ["/p.worktrees/calm", "/p.worktrees/dark", "/q.worktrees/x", "/t/ab/p", "/t/cd/p"])
    // Wherever they lie, each by a name of its own; on no branch, its commit.
    #expect(trees.map(\.name) == ["calm", "dark", "x", "ab/p", "cd/p"] && trees.last?.branch == "ab12cd3" && trees.last?.changes == "+2")
    #expect(trees.prefix(2).map(\.branch) == ["calm", "dark"] && trees.prefix(2).map(\.changes) == ["+128 −14", ""])
}

@Test func markdownBlocks() {
    let md = """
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

    \u{60}\u{60}\u{60}swift
    let x = 1
    \u{60}\u{60}\u{60}
    ---
    """
    let b = parseMarkdown(md)
    #expect(b.first == .heading(1, "Title"))
    #expect(b[1] == .paragraph("Some **bold** text\nand more."))
    guard case let .list(ordered, _, items) = b[2] else { Issue.record("no list"); return }
    #expect(!ordered && items.count == 2 && items[0].task == true && items[1].task == false)
    #expect(items[1].blocks == [.paragraph("todo\nnested line")])
    guard case let .list(o2, _, i2) = b[3] else { Issue.record("no list"); return }
    #expect(o2 && i2.count == 2)
    #expect(b[4] == .quote([.paragraph("quoted")]))
    #expect(b[5] == .table(header: ["a", "b"], align: [.leading, .trailing], rows: [["1", "2"]]))
    #expect(b[6] == .code(lang: "swift", text: "let x = 1"))
    #expect(b[7] == .rule)
    #expect(parseMarkdown("\u{60}\u{60}\u{60}\nhalf") == [.code(lang: "", text: "half")])
}

@Test func typedMachines() {
    #expect(Typed("me@host").place == "ssh://me@host")
    #expect(Typed("host:2222").place == "ssh://host:2222")
    #expect(Typed("host:/srv/app").place == "ssh://host/srv/app")
    #expect(Typed("ssh -p 32222 -l sandbox 127.0.0.1").place == "ssh://sandbox@127.0.0.1:32222")
    let t = Typed("ssh -i ~/.ssh/k -J jump me@box")
    #expect(t.place == "ssh://me@box")
    #expect(t.hint.contains("its key and a jump host"))
    #expect(Typed("a/b").place == "")
    let r = Remote(address: "ssh://me@mini.tail1.ts.net:2222/home/me/app")!
    #expect(r.user == "me" && r.bare == "mini.tail1.ts.net" && r.port == 2222 && r.name == "mini" && r.path == "/home/me/app")
    #expect(Remote(address: "/local") == nil)
}

@Test func troubleSaysWhatToDo() {
    #expect(trouble("permission denied (publickey)", "mini") == "mini refused this iPhone's key: add it to ~/.ssh/authorized_keys there.")
    #expect(lasting(trouble("permission denied (publickey)", "mini")))
    #expect(!lasting(trouble("connection refused", "mini")))
}

@Test func projectsAndFolders() {
    #expect(unreadChats("final: could not read the chats here (database is locked)\n") == "could not read the chats here (database is locked)" && unreadChats("cwd\t/a\n") == nil)
    let p = parseProjects("cwd\t/a\n\ncwd\t/b\n\ncwd\t/a.worktrees/x\n")
    #expect(p.map(\.path) == ["/a", "/b"])
    #expect(p[0].chats == 2)
    let f = parseFolders("final-folder\n/home/u\nsrc/\nnotes.txt\napp/\n")
    #expect(f?.at == "/home/u" && f?.folders == ["src", "app"])
    // The Mac's samples (`take_folders`): read past a greeting, a repository marked and still a folder.
    let r = parseFolders("Welcome!\nfinal-folder\n/home/me\napp/\nmy site/\napi/\tgit\n")
    #expect(r?.at == "/home/me" && r?.folders == ["app", "my site", "api"] && r?.repos == ["api"] && r?.trouble == "")
    #expect(parseFolders("final-folder\n/\nhome/\n")?.folders == ["home"])
    #expect(Script.folders.contains(#"if [ -e "$d.git" ]; then printf '%s\tgit\n'"#))
    #expect(parseFolders("ssh: Could not resolve hostname box\n\n") == nil)
    #expect(Script.output("motd\nfinal-out\nhello") == "hello")
}

@Test func aFolderNotThereSaysSoPlainly() {
    // Made with a plain mkdir, never -p, only when asked.
    #expect(Script.folders.hasPrefix(#"if [ -n "$2" ]; then m=$(mkdir -- "$1" 2>&1) || {"#) && !Script.folders.contains("mkdir -p"))
    let m = parseFolders("bash: line 1: cd: /home/me/qa: No such file or directory\nfinal-nofolder missing\n", path: "/home/me/qa", machine: "box")
    #expect(m?.nofolder == "missing" && m?.trouble == "There is no folder /home/me/qa on box.")
    #expect(parseFolders("final-nofolder file\n", path: "/home/me/notes.txt", machine: "box")?.trouble == "/home/me/notes.txt on box is a file, not a folder.")
    #expect(parseFolders("final-nofolder denied\n", path: "/root", machine: "box")?.trouble == "box does not let you open /root.")
    let u = parseFolders("final-unmade mkdir: cannot create directory '/home/me/app': File exists\n", path: "/home/me/app", machine: "box")
    #expect(u?.nofolder == "unmade" && u?.trouble == "Could not create app on box: File exists.")
    let ok = parseFolders("final-folder\n/home/me/new\n", path: "/home/me/new", machine: "box")
    #expect(ok?.trouble == "" && ok?.nofolder == "" && ok?.at == "/home/me/new" && ok?.folders == [])
    #expect(newFolder("app") && !newFolder("a/b") && !newFolder("..") && !newFolder(""))
}

@Test func jobsLeftRunning() {
    let out = "100\n200\nfinal-ps\n  100   100 00:05 /bin/zsh -c x\n  101   100 01:02:03 /usr/bin/python3 -m http.server\n  201   200 00:10 node a.js\n"
    let jobs = leftRunning(out)
    #expect(jobs == [Job(pid: 201, group: 200, command: "node a.js", secs: 10)])
    #expect(etime("1-00:00:01") == 86401)
}

@Test func keysReadAndWrite() {
    let key = DeviceKey.make()
    let line = DeviceKey.authorizedLine(key, comment: "final@iphone")
    #expect(line.hasPrefix("ssh-ed25519 "))
    #expect(fingerprint(line).hasPrefix("SHA256:"))
}

@Test func forgettingAMachineForgetsItsKey() {
    let address = "ssh://qa@forget-test.local:2222"
    let id = Remote(address: address)!.hostID
    #expect(id == "[forget-test.local]:2222")
    Kept.machines = Kept.machines + [Kept.Machine(address: address, provider: .ssh)]
    KnownHosts.trust(id, "ssh-ed25519 AAAA")
    #expect(KnownHosts().known(id) == "ssh-ed25519 AAAA")
    Kept.forget(address)
    #expect(KnownHosts().known(id) == nil)
    #expect(!Kept.machines.contains { $0.address == address })
}
