import Testing
import Foundation
@testable import FinalKit

@Test func diffFiles() {
    let text = """
    diff --git a/x.txt b/x.txt
    index 1..2 100644
    --- a/x.txt
    +++ b/x.txt
    @@ -1,2 +1,2 @@
     same
    -old
    +new
    diff --git a/bin.png b/bin.png
    Binary files a/bin.png and b/bin.png differ
    """ + Script.untracked + """
    diff --git a/n.txt b/n.txt
    new file mode 100644
    --- /dev/null
    +++ b/n.txt
    @@ -0,0 +1 @@
    +hi
    """
    let files = takeDiff(text)
    #expect(files.map(\.path) == ["x.txt", "bin.png", "n.txt"])
    #expect(files[0].added == 1 && files[0].removed == 1)
    #expect(files[0].lines.map(\.mark) == [.hunk, .same, .removed, .added])
    #expect(files[0].lines[3].new == 2)
    #expect(files[1].binary)
    #expect(files[2].change == .untracked)
    #expect(diffCounts(files) == "3 files +2 −1")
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
    let p = parseProjects("cwd\t/a\n\ncwd\t/b\n\ncwd\t/a.worktrees/x\n")
    #expect(p.map(\.path) == ["/a", "/b"])
    #expect(p[0].chats == 2)
    // The server's database first (`final projects`), the logs of an older store after.
    #expect(Script.projects.hasPrefix(#"f="$HOME/.local/bin/final"; if [ -x "$f" ] && "$f" projects"#) && Script.projects.contains(".final/logs"))
    let f = parseFolders("/home/u\nsrc/\nnotes.txt\napp/\n")
    #expect(f?.at == "/home/u" && f?.folders == ["src", "app"])
    #expect(Script.output("motd\nfinal-out\nhello") == "hello")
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

@Test func aWorktreesNameIsRefusedAsTheMacRefusesIt() {
    let b = ["main", "dev"], w = ["fix"]
    #expect(treeNameTrouble("calm-juno", branches: b, trees: w) == "" && treeNameTrouble("fix/login", branches: b, trees: w) == "" && treeNameTrouble("", branches: b, trees: w) == "")
    #expect(treeNameTrouble("dev", branches: b, trees: w) == "A branch named dev exists.")
    #expect(treeNameTrouble("fix", branches: b, trees: w) == "A worktree named fix exists.")
    for n in ["fix login", "a~b", "a^b", "a:b", "a?b", "a*b", "a[b", "a\\b", "tab\there"] { #expect(treeNameTrouble(n, branches: b, trees: w) == "A branch name cannot have spaces or any of ~ ^ : ? * [ \\") }
    for n in ["-x", "/x", "x/", "x.", "x.lock", "a..b", "a//b", "a@{b"] { #expect(treeNameTrouble(n, branches: b, trees: w) == "A branch name cannot start with - or /, end with / or . or .lock, or have .. or // or @{ in it.") }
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
