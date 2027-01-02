import Foundation

/// A folder on another machine, written where a folder's path goes, as the Mac writes it
/// (server/remote.blood): `ssh://[user@]host[:port]/path`; a subagent's may be `through://<machine>!<host>/path`, a host
/// only that machine reaches. The phone has no folders of its own, so every
/// project it opens is one of these.
public struct Remote: Equatable, Hashable, Sendable, Codable {
    public var via: String
    /// The machine as ssh takes it: `[user@]host[:port]`.
    public var host: String
    public var path: String

    public init(via: String = "ssh", host: String, path: String = "") { self.via = via; self.host = host; self.path = path }

    /// The machine and path in address `cwd`, or nil for a plain path.
    public init?(address cwd: String) {
        for via in ["ssh", "boat", "through"] {
            let head = via + "://"
            guard cwd.hasPrefix(head) else { continue }
            let rest = cwd.dropFirst(head.count)
            let cut = rest.firstIndex(of: "/") ?? rest.endIndex
            let host = String(rest[..<cut])
            if host.isEmpty || host.hasPrefix("-") { return nil }
            self.init(via: via, host: host, path: String(rest[cut...]))
            return
        }
        return nil
    }

    public func at(_ path: String) -> String { "\(via)://\(host)\(path)" }
    public var address: String { at(path) }
    public var machine: Remote { Remote(via: via, host: host, path: "") }

    /// The user before the host, "" when none is given.
    public var user: String {
        guard let at = host.lastIndex(of: "@") else { return "" }
        return String(host[..<at])
    }

    /// The host alone, without its user and port.
    public var bare: String {
        var h = host
        if let at = h.lastIndex(of: "@") { h = String(h[h.index(after: at)...]) }
        if hasPort(h), let c = h.lastIndex(of: ":") { h = String(h[..<c]) }
        return h
    }

    public var port: Int {
        guard hasPort(host), let c = host.lastIndex(of: ":") else { return 22 }
        return Int(host[host.index(after: c)...]) ?? 22
    }

    /// The name its key is trusted under, as ssh's known_hosts writes it.
    public var hostID: String { port == 22 ? bare : "[\(bare)]:\(port)" }

    /// The machine as the app names it: a tailnet's device without the tailnet, an OrbStack machine without its `@orb`.
    public var name: String {
        if via == "through", let cut = host.firstIndex(of: "!") { return Remote(host: String(host[host.index(after: cut)...])).name }
        if host.hasSuffix("@orb") { return host.dropLast(4).split(separator: "@").last.map(String.init) ?? host }
        let b = bare
        if b.hasSuffix(".ts.net"), let dot = b.firstIndex(of: ".") { return String(b[..<dot]) }
        return b
    }
}

/// What the app runs on, as its sentences call it: "iPhone" or "iPad", set once as it starts.
public nonisolated(unsafe) var thisDevice = "iPhone"

/// Where machines come from on a phone. The Mac's providers list their machines by running a
/// command on the Mac (`tailscale status`, `orb list`, `boat list`); a phone has none of those,
/// so here a provider is what the address of a machine you name says.
public enum Provider: String, CaseIterable, Sendable, Codable {
    case ssh, tailscale

    public var title: String { self == .ssh ? "SSH" : "Tailscale" }
}

public func hasPort(_ host: String) -> Bool {
    guard let c = host.lastIndex(of: ":") else { return false }
    return digits(host[host.index(after: c)...])
}

public func digits<S: StringProtocol>(_ s: S) -> Bool { !s.isEmpty && s.allSatisfy { $0.isASCII && $0.isNumber } }

/// `s` as one word of a shell command.
public func quoted(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

/// What is typed for a machine (server/remote.blood's `typed_of`): `[user@]host[:port][:/path]`, an
/// address, or an `ssh` command line, with what of the command line the phone cannot pass on.
public struct Typed: Equatable, Sendable {
    public var place = ""
    public var key = ""
    public var jump = ""
    public var opts = false

    public init(_ text: String) {
        let words = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !words.isEmpty else { return }
        var dest = "", port = "", user = ""
        if words[0] == "ssh" {
            var i = 1
            while i < words.count {
                let w = words[i]
                i += 1
                if !dest.isEmpty { break }
                if !w.hasPrefix("-") || w.count < 2 { dest = w; continue }
                let flag = String(w.prefix(2))
                if !"bcDEeFIiJLlmOopQRSWw".contains(flag.last!) { continue }
                let value = w.count > 2 ? String(w.dropFirst(2)) : i < words.count ? words[i] : ""
                if w.count == 2 { i += 1 }
                switch flag {
                case "-p": port = value
                case "-l": user = value
                case "-i": key = value
                case "-J": jump = value
                default: opts = true
                }
            }
        } else if words.count == 1 { dest = words[0] }
        guard !dest.isEmpty else { return }
        if !user.isEmpty && !dest.contains("@") && !dest.contains("://") { dest = "\(user)@\(dest)" }
        var at = ""
        if dest.contains("://") { at = dest } else if let c = dest.firstIndex(of: ":") {
            let rest = dest[dest.index(after: c)...]
            let cut = rest.firstIndex(of: "/") ?? rest.endIndex
            if rest.hasPrefix("/") { at = "ssh://\(dest[..<c])\(rest)" } else if digits(rest[..<cut]) { at = "ssh://\(dest)" } else { return }
        } else if dest.contains("/") { return } else { at = "ssh://\(dest)" }
        if !port.isEmpty, let r = Remote(address: at), !hasPort(r.host) { at = "ssh://\(r.host):\(port)\(r.path)" }
        if let r = Remote(address: at), r.via == "ssh" { place = at }
    }

    /// What to do with what an `ssh` command line gave that the phone does not take.
    public var hint: String {
        guard let r = Remote(address: place) else { return "" }
        var add: [String] = []
        if !key.isEmpty { add.append("its key") }
        if !jump.isEmpty { add.append("a jump host") }
        if add.isEmpty && !opts { return "" }
        let what = add.isEmpty ? "its options" : add.joined(separator: " and ")
        return "This \(thisDevice) connects with its own key and no ssh config: \(r.name) is reached without \(what)."
    }
}

/// Why a connection to machine `name` failed, said as what to do about it.
public func trouble(_ out: String, _ name: String) -> String {
    let s = out.lowercased()
    // Boat's own words, through a Mac, are JSON.
    if s.contains("\"code\":\"not_found\"") { return "\(name) is gone from Boat." }
    if s.contains("final-asleep") || s.contains("machine_not_running") { return "\(name) is stopped: start it from the Mac." }
    if s.contains("host key has changed") || s.contains("identification has changed") { return "\(name)'s host key has changed: check why before trusting it again." }
    if s.contains("permission denied") || s.contains("refused this \(thisDevice.lowercased())") || s.contains("allauthenticationoptionsfailed") { return "\(name) refused this \(thisDevice)'s key: add it to ~/.ssh/authorized_keys there." }
    if s.contains("could not resolve") || s.contains("nodename nor servname") || s.contains("no address") || s.contains("unknown host") { return "No machine is named \(name)." }
    if s.contains("timed out") || s.contains("timeout") || s.contains("no route to host") || s.contains("network is unreachable") || s.contains("connection refused") || s.contains("connection reset") || s.contains("closed") || s.contains("eof") { return "\(name) does not answer; trying again." }
    if s.contains("glibc_") { return "\(name)'s Linux is too old for Final (it needs glibc 2.34)." }
    let last = lastLine(out)
    return last.isEmpty ? "\(name) did not answer." : "\(name): \(last)"
}

/// Whether a failure will not mend by trying again: only a person can fix it.
public func lasting(_ trouble: String) -> Bool {
    trouble.contains("refused this \(thisDevice)") || trouble.contains("host key has changed") || trouble.contains("is new to this \(thisDevice)") || trouble.contains("No machine is named") || trouble.contains("Final is not on") || trouble.contains("is stopped: start it") || trouble.contains("is gone from Boat")
}

public func lastLine(_ out: String) -> String {
    out.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.last { !$0.isEmpty } ?? ""
}

/// The scripts the phone runs on a machine. The Mac runs most of them on its own folders; the
/// phone runs them over a second ssh channel, so the server needs no new requests.
public enum Script {
    /// What `final --attach` prints once it is joined to the server.
    public static let attached = "final-attached"
    public static let need = "final-need "

    /// Joins the server, or says Final is not there (the phone cannot put it there: the Mac app
    /// does, the first time it opens a folder on that machine). A Mac's Final is the app, linked
    /// at ~/.local/bin/final.
    public static let attach = #"""
    export PATH="$HOME/.local/bin:$PATH:/opt/homebrew/bin:/usr/local/bin"
    f="$HOME/.final/bin/final"
    [ -x "$f" ] || f="$HOME/.local/bin/final"
    [ -x "$f" ] || { echo "final-need $(uname -sm)"; exit 0; }
    exec "$f" --attach

    """#

    static let mark = "final-out"

    /// `script` run by sh with `args`, its words after a mark the reader finds past any login noise.
    public static func command(_ script: String, _ args: [String] = []) -> String {
        let body = "PATH=\"$PATH:/opt/homebrew/bin:/usr/local/bin:/home/linuxbrew/.linuxbrew/bin:$HOME/.local/bin\"; printf '\(mark)\\n'; " + script
        return "sh -c " + quoted(body) + " sh " + args.map(quoted).joined(separator: " ")
    }

    /// What a `command` printed after its mark.
    public static func output(_ raw: String) -> String? {
        guard let r = raw.range(of: mark + "\n") else { return nil }
        return String(raw[r.upperBound...])
    }

    /// The folders in `$1` (the home folder when empty): a mark, where it is, then one a line, a
    /// repository's with a tab and `git` after it; with `$2`, it makes `$1` first (never over
    /// anything there: plain `mkdir`). A folder that is not there says why in one word, one it
    /// could not make in mkdir's (`folders_script`).
    public static let folders = #"if [ -n "$2" ]; then m=$(mkdir -- "$1" 2>&1) || { printf 'final-unmade %s\n' "$m"; exit 0; }; fi; if [ -n "$1" ]; then cd "$1" 2>/dev/null || { if [ -d "$1" ]; then w=denied; elif [ -e "$1" ]; then w=file; else w=missing; fi; echo "final-nofolder $w"; exit 0; }; else cd || exit 1; fi; shift 2; for k do [ "$k" -ef . ] && cd "$k" && break; done; printf 'final-folder\n%s\n' "$PWD"; ls -1pL 2>/dev/null | grep '/$' | while IFS= read -r d; do if [ -e "$d.git" ]; then printf '%s\tgit\n' "$d"; else printf '%s\n' "$d"; fi; done; exit 0"#

    /// The folders the server has chats in, the latest active first, as each log's first line:
    /// what `final projects` prints (`projects_main` in `cli/commands.blood`).
    public static let projects = #"f="$HOME/.local/bin/final"; [ -x "$f" ] || exit 0; "$f" projects 2>&1 || :"#

    /// The files of `$1` for the @ list (worktrees/folder_scripts.blood's `LIST_SCRIPT`).
    public static let files = #"cd "$1" || exit 0; if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then git ls-files -co --exclude-standard; else find . -type f -not -path '*/.*' -not -path '*/node_modules/*' 2>/dev/null; fi | head -20000"#

    /// The folder's branch, what is uncommitted (files, lines added, lines removed: `changesNote`),
    /// its local branches and its worktrees (`SCAN_SCRIPT`).
    public static let scan = #"""
    exec </dev/null 2>/dev/null
    cd "$1" || exit 0
    note() { (cd "$1" && cd "$(git rev-parse --show-toplevel)" || exit 0; s=$(git -c core.quotePath=false status --porcelain --untracked-files=all); { git diff --numstat --no-ext-diff --no-textconv "$(git rev-parse --verify -q HEAD || echo 4b825dc642cb6eb9a060e54bf8d69288fbee4904)"; printf '%s\n' "$s" | sed -n 's/^?? //p' | head -n 200 | tr '\n' '\0' | xargs -0 grep -Ihc -m 10000 ''; } | awk -v n="$(printf '%s' "$s" | grep -c .)" '{a+=$1; d+=$2} END {printf "%d\t%d\t%d", n, a, d}'); }
    b=$(git symbolic-ref --short -q HEAD || git rev-parse --short HEAD)
    printf 'branch\t%s\n' "$b"
    [ -n "$b" ] && printf 'here\t%s\n' "$(note .)"
    [ "$(git rev-parse --show-toplevel 2>/dev/null)" = "$(pwd -P)" ] && printf 'top\n'
    git rev-parse --verify -q HEAD >/dev/null && printf 'born\n'
    git for-each-ref --sort=-committerdate --format='head%09%(refname:short)' refs/heads
    git worktree list --porcelain | sed '1,/^$/d' | while IFS= read -r l; do
    case "$l" in
    'worktree '*) p=${l#worktree }; if [ ! -e "$p/.git" ] || [ "$p" -ef . ]; then while IFS= read -r l && [ -n "$l" ]; do :; done; fi ;;
    'HEAD '*) h=${l#HEAD } ;;
    detached) printf 'loose\t%s\t%.7s\t%s\n' "$p" "$h" "$(note "$p")" ;;
    'branch refs/heads/'*) b=${l#branch refs/heads/}; m=0; log=$(git reflog show --format=%H "refs/heads/$b"); [ "$(git rev-list --count "HEAD..refs/heads/$b")" = 0 ] && [ "$(printf '%s\n' "$log" | wc -l)" -gt 1 ] && [ "$(printf '%s\n' "$log" | head -1)" != "$(printf '%s\n' "$log" | tail -1)" ] && m=1; printf 'tree\t%s\t%s\t%s\t%s\n' "$p" "$b" "$m" "$(note "$p")" ;;
    esac
    done
    """#

    /// Makes a worktree in folder `$2` of `$1` on a new branch `$3` from `$4` (`TREE_SCRIPT`).
    public static let tree = #"""
    exec </dev/null 2>&1
    git -C "$1" worktree add -b "$3" "$2" ${4:+"$4"} && : > "$(git -C "$2" rev-parse --absolute-git-dir)/final" && printf 'final-made\t%s\n' "$2"
    """#

    /// What chat `$1`'s commands left running: its process groups, a mark, then `ps`.
    public static let jobs = #"cat "$HOME/.final/procs/$1" 2>/dev/null; echo final-ps; ps -axo pid=,pgid=,etime=,command= 2>/dev/null"#

    /// Stops process `$1`, as the Mac's stop button does.
    public static let kill = #"kill "$1""#}

/// Why the folders could not be read, as `Script.projects` printed it (`STORE_UNREAD` in cli/commands.blood).
public func unreadChats(_ out: String) -> String? {
    out.components(separatedBy: "\n").first { $0.hasPrefix("final: could not read the chats here") }.map { String($0.dropFirst(7)) }
}

/// The folders the server has chats in, from what `Script.projects` printed: each project's
/// folder once (a worktree's chats count for its repository), newest first.
public func parseProjects(_ out: String) -> [(path: String, chats: Int)] {
    var order: [String] = []
    var counts: [String: Int] = [:]
    for l in out.components(separatedBy: "\n") where l.hasPrefix("cwd\t") {
        var p = String(l.dropFirst(4))
        if let r = p.range(of: worktrees) { p = String(p[..<r.lowerBound]) }
        if counts[p] == nil { order.append(p) }
        counts[p, default: 0] += 1
    }
    return order.map { ($0, counts[$0] ?? 0) }
}

/// What `Script.folders` printed (`take_folders`): where it is, the folders in it and those of
/// them that are repositories; or, for folder `path` on `machine` not there or not made, why
/// (`nofolder`: `missing`, `file`, `denied` or `unmade`) in a plain sentence (`folder_trouble`).
public struct Folders: Equatable, Sendable {
    public var at = ""
    public var folders: [String] = []
    public var repos: [String] = []
    public var nofolder = ""
    public var trouble = ""
    public init(at: String = "", nofolder: String = "", trouble: String = "") { self.at = at; self.nofolder = nofolder; self.trouble = trouble }
}

/// Reads `Script.folders`' output past any login noise; nil when it printed neither its mark nor
/// why the folder is not there: the connection's trouble.
public func parseFolders(_ out: String, path: String = "", machine: String = "") -> Folders? {
    let lines = out.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
    for l in lines {
        if l.hasPrefix("final-unmade ") {
            let said = l.dropFirst(13).trimmingCharacters(in: .whitespaces)
            let why = said.range(of: ": ", options: .backwards).map { String(said[$0.upperBound...]).trimmingCharacters(in: .whitespaces) } ?? said
            let name = (path as NSString).lastPathComponent
            return Folders(nofolder: "unmade", trouble: "Could not create \(name) on \(machine)" + (why.isEmpty ? "." : ": \(why)."))
        }
        if l.hasPrefix("final-nofolder ") {
            let w = String(l.dropFirst(15))
            let trouble = w == "file" ? "\(path) on \(machine) is a file, not a folder." : w == "denied" ? "\(machine) does not let you open \(path)." : "There is no folder \(path) on \(machine)."
            return Folders(nofolder: w, trouble: trouble)
        }
    }
    guard let mark = lines.firstIndex(of: "final-folder"), mark + 1 < lines.count, lines[mark + 1].hasPrefix("/") else { return nil }
    var f = Folders(at: lines[mark + 1])
    for l in lines.dropFirst(mark + 2) {
        var t = l
        let repo = t.hasSuffix("/\tgit")
        if repo { t = String(t.dropLast(4)) }
        guard t.count >= 2, t.hasSuffix("/") else { continue }
        f.folders.append(String(t.dropLast()))
        if repo { f.repos.append(String(t.dropLast())) }
    }
    return f
}

/// Whether `typed` over a machine's folders could name a new folder in it: one name, not a path
/// (`new_folder`).
public func newFolder(_ typed: String) -> Bool { !typed.isEmpty && !typed.contains("/") && typed != "." && typed != ".." }

/// What is uncommitted in short, from the three numbers `Script.scan` prints (worktrees/places.blood's
/// `changes_note`): the lines added and removed ("+128 −14", a side with none left out), else,
/// when files changed with no line of them, how many ("1 file"); "" when clean.
public func changesNote(_ files: String, _ plus: String, _ minus: String) -> String {
    let n = Int(files.trimmingCharacters(in: .whitespaces)) ?? 0, p = Int(plus.trimmingCharacters(in: .whitespaces)) ?? 0, m = Int(minus.trimmingCharacters(in: .whitespaces)) ?? 0
    if n == 0 { return "" }
    if p + m == 0 { return n == 1 ? "1 file" : "\(n) files" }
    return m == 0 ? "+\(p)" : p == 0 ? "−\(m)" : "+\(p) −\(m)"
}

/// The branch and what is uncommitted (`changesNote`) in the folder `Script.scan` was run in,
/// from its `branch` and `here` lines; "" for each it does not say.
public func scanChanges(_ out: String) -> (branch: String, changes: String) {
    var branch = "", changes = ""
    for l in out.split(separator: "\n") {
        let f = l.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        if f.first == "branch", f.count > 1 { branch = f[1] }
        if f.first == "here", f.count > 3 { changes = changesNote(f[1], f[2], f[3]) }
    }
    return (branch, changes)
}

/// The worktrees of the repository at `root` that `Script.scan` lists, each with its name, its branch (a short commit
/// on none) and what is uncommitted in it (`changesNote`), as worktrees/places.blood's `take_scan` reads them.
public func scanTrees(_ out: String, of root: String) -> [(path: String, name: String, branch: String, changes: String)] {
    let lines = out.split(separator: "\n").map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
        .filter { ($0[0] == "tree" || $0[0] == "loose") && $0.count > 2 && $0[1] != root }
    return lines.map { f in
        (f[1], treeName(f[1], of: root, among: lines.map { $0[1] }), f[2], f.count > 5 ? changesNote(f[f.count - 3], f[f.count - 2], f[f.count - 1]) : "")
    }
}

/// What the worktree at `path` is called in the list of `root`'s (`App.tree_name`).
public func treeName(_ path: String, of root: String, among all: [String]) -> String {
    if path.hasPrefix(root + worktrees) { return String(path.dropFirst(root.count + worktrees.count)) }
    let parts = path.split(separator: "/")
    var n = 1
    for o in all + [root] where o != path {
        while n < parts.count, parts.suffix(n).elementsEqual(o.split(separator: "/").suffix(n)) { n += 1 }
    }
    return parts.suffix(n).joined(separator: "/")
}

/// What a screen reader hears for `changesNote`'s `note` (`changes_said`): "128 lines added, 14
/// removed, uncommitted", "1 file uncommitted".
public func changesSaid(_ note: String) -> String {
    func lines(_ n: String) -> String { n == "1" ? "1 line" : "\(n) lines" }
    var said: [String] = []
    for w in note.split(separator: " ").map(String.init) {
        if w.hasPrefix("+") { said.append("\(lines(String(w.dropFirst()))) added") }
        if w.hasPrefix("−") { let n = String(w.dropFirst()); said.append(said.isEmpty ? "\(lines(n)) removed" : "\(n) removed") }
    }
    return said.isEmpty ? "\(note) uncommitted" : said.joined(separator: ", ") + ", uncommitted"
}
