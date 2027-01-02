import SwiftUI
import FinalKit

/// A machine with no link, seeded with chats, for App Review and screenshots: only final://demo
/// and -demo YES open it. Sending in it plays a short canned turn.
@MainActor
enum Demo {
    static let address = "ssh://demo@final.demo"
    static let path = "/home/demo/final"

    static func open(_ model: AppModel) {
        let machine = model.machine(address)
        machine.canned = canned
        machine.projects = [(path, 4)]
        let key = Remote(address: address)!.at(path)
        let p = model.projects[key] ?? Project(machine: machine, path: path)
        if model.projects[key] == nil {
            model.projects[key] = p
            p.models = [
                Model(series: "claude-opus-4-5", name: "Claude Opus 4.5", about: "Most capable", levels: []),
                Model(series: "claude-sonnet-4-5", name: "Claude Sonnet 4.5", about: "Fast and capable"),
                Model(series: "codex:gpt-5.2-codex", name: "GPT-5.2 Codex", about: "Codex", levels: ["low", "medium", "high"]),
                Model(series: "grok:grok-code-fast", name: "Grok Code Fast", about: "Grok"),
            ]
            p.chats = chats().map { var c = $0; c.machine = machine.id; return c }
            p.state = .joined
            p.ready = true
            p.offline = { [weak p] id, text in
                guard let p else { return }
                Task {
                    await reply(p, id, text)
                    // Its row in the every-chat list, which has no link to hear of it.
                    model.everywhere[address]?.chats = p.chats
                }
            }
            // Its every-chat list: the same chats, no link.
            let all = Project(machine: machine, path: "*")
            all.chats = p.chats
            all.models = p.models
            all.state = .joined
            all.ready = true
            model.everywhere[address] = all
        }
        if !model.kept.contains(where: { $0.address == address }) {
            model.kept.append(Kept.Machine(address: address, provider: .ssh, projects: [path]))
        }
        model.path = [.machine(address), .project(key)]
    }

    private static func claude(_ json: String) -> String { "claude\t" + json }

    private static func chat(_ id: String, _ lines: [String], busy: Bool = false, ago: Double) -> Chat {
        var c = Chat(id: id, cwd: path)
        for l in lines { c.apply(record: l) }
        c.active = Date().addingTimeInterval(-ago)
        c.busy = busy
        if busy { c.since = Date().addingTimeInterval(-74) }
        return c
    }

    static func chats() -> [Chat] {
        let tool = { (id: String, cmd: String, desc: String, out: String, err: Bool) -> [String] in [
            claude(#"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"\#(id)","name":"Bash","input":{"command":"\#(cmd)","description":"\#(desc)"}}]}}"#),
            claude(#"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"\#(id)","content":"\#(out)","is_error":\#(err)}]}}"#),
        ] }
        let done = claude(#"{"type":"result","subtype":"success","total_cost_usd":0.42,"duration_ms":134000,"model_usage_since_last_result":{"claude-opus-4-5":{"inputTokens":1200,"cacheReadInputTokens":38000,"cacheCreationInputTokens":4000,"outputTokens":2100,"costUSD":0.42,"contextWindow":200000}}}"#)
        let a = chat("demo-1", [
            record("pick", "claude-opus-4-5"),
            record("user", "Why does the login test fail on CI but not locally?"),
            claude(#"{"type":"system","subtype":"init","model":"claude-opus-4-5","session_id":"s1"}"#),
            claude(#"{"type":"assistant","message":{"content":[{"type":"thinking","thinking":"CI runs in UTC; the test builds a date at local midnight."}]}}"#),
        ] + tool("t1", "npm test -- login", "Run the login tests", "FAIL test/login.test.ts\\n  expired session\\n    expected 401, got 200\\nexit 1", true)
          + tool("t2", "grep -rn \\\"setHours\\\" src/session.ts", "", "42:  end.setHours(24, 0, 0, 0)", false)
          + tool("t3", "TZ=UTC npm test -- login", "Run them in UTC as CI does", "FAIL expired session", true)
          + tool("t4", "npm test -- login", "", "PASS test/login.test.ts (12 tests)", false) + [
            claude(#"{"type":"assistant","message":{"usage":{"input_tokens":1200,"cache_read_input_tokens":38000,"cache_creation_input_tokens":4000,"output_tokens":2100},"content":[{"type":"text","text":"The session's expiry is computed at **local midnight** (`setHours(24, 0, 0, 0)` in `src/session.ts`), so on CI, which runs in UTC, a session made late in the day expires early.\n\nI changed it to `setUTCHours`:\n\n```ts\nend.setUTCHours(24, 0, 0, 0)\n```\n\n| Where | Before | After |\n|---|---|---|\n| Local (UTC+2) | pass | pass |\n| CI (UTC) | **fail** | pass |\n\nAll 12 login tests pass both ways."}]}}"#),
            done,
        ], ago: 300)
        let b = chat("demo-2", [
            record("pick", "codex:gpt-5.2-codex@high"),
            record("user", "Add a dark mode toggle to the settings page"),
            claude(#"{"type":"system","subtype":"init","model":"gpt-5.2-codex","session_id":"s2"}"#),
        ] + tool("t5", "ls src/settings", "", "Page.tsx\\nTheme.ts", false) + [
            claude(#"{"type":"assistant","message":{"content":[{"type":"text","text":"Reading the settings page and the theme store first."}]}}"#),
            claude(#"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t6","name":"Bash","input":{"command":"sed -n 1,80p src/settings/Page.tsx","description":"Read the settings page"}}]}}"#),
        ], busy: true, ago: 10)
        var c = chat("demo-3", [
            record("pick", "claude-sonnet-4-5"),
            record("user", "Deploy the preview branch"),
            records("fail", ["Claude Code is not signed in on this machine", "Invalid API key · Please run /login"]),
        ], ago: 3600)
        c.unread = false
        var d = chat("demo-4", [
            record("user", "Summarise what changed in the API this week"),
            claude(#"{"type":"assistant","message":{"content":[{"type":"text","text":"Three endpoints changed: `/v2/users` gained paging, `/v2/orders` lost the `legacy` field, and `/v2/auth/refresh` now rotates tokens."}]}}"#),
            done,
        ], ago: 86400 * 2)
        d.unread = true
        var e = chat("demo-5", [record("user", "Tidy up the old migration scripts"), record("archive", "yes")], ago: 86400 * 9)
        e.archived = true
        // A bot, and the agents it started: the login fix, dark mode at work, a failed deploy and
        // four small ones done, so its board shows "2 earlier".
        let small = ["Bump the lockfile", "Write the changelog entry", "Check the API docs build", "Rename the theme tokens"].enumerated().map { i, task in
            chat("demo-k\(i)", [record("pick", "claude-sonnet-4-5"), record("parent", "demo-bot"), record("user", task),
                claude(#"{"type":"assistant","message":{"content":[{"type":"text","text":"Done: \#(task.lowercased()), nothing else touched."}]}}"#),
                claude(#"{"type":"result","subtype":"success","total_cost_usd":0.02,"duration_ms":21000,"model_usage_since_last_result":{"claude-sonnet-4-5":{"inputTokens":200,"cacheReadInputTokens":9000,"cacheCreationInputTokens":0,"outputTokens":300,"costUSD":0.02,"contextWindow":200000}}}"#)],
                ago: Double(4000 - i * 600))
        }
        var kidA = a, kidB = b, kidC = c
        kidA.apply(record: record("parent", "demo-bot"))
        kidB.apply(record: record("parent", "demo-bot"))
        kidC.apply(record: record("parent", "demo-bot"))
        let bot = chat("demo-bot", [
            records("bot", ["Miso", "42"]),
            record("pick", "claude-opus-4-5"),
            record("user", "Get the release ready: the CI login test, dark mode in settings, and a preview deploy."),
            claude(#"{"type":"assistant","message":{"content":[{"type":"text","text":"I split it into three subagents: the login test, dark mode, and the preview deploy, plus four small chores. I'll check each as it ends."}]}}"#),
            done,
            record("wake", "Ended: Why does the login test fail on CI"),
            claude(#"{"type":"assistant","message":{"content":[{"type":"text","text":"The login fix is in: expiry now uses `setUTCHours`, and all 12 tests pass in UTC. The preview deploy failed because Claude Code is signed out on that machine; it needs you to sign in there. Dark mode is still working."}]}}"#),
            done,
        ], ago: 120)
        return small + [e, d, kidC, kidB, kidA, bot]
    }

    private static func canned(_ script: String) -> String {
        if script == Script.scan { return "branch\tmain\nhere\t1\t1\t1\ntop\nborn\nhead\tmain\ntree\t\(path)\tmain\t0\t\ntree\t\(path).worktrees/dark-mode\tdark-mode\t0\t3\t42\t7\n" }
        if script == Script.files { return "src/session.ts\nsrc/settings/Page.tsx\nsrc/settings/Theme.ts\ntest/login.test.ts\npackage.json\nREADME.md\n" }
        if script == Script.folders { return "final-folder\n\(path)\nsrc/\ntest/\n" }
        return ""
    }

    /// A canned turn: the message lands, a command runs, the reply streams in.
    private static func reply(_ p: Project, _ id: String, _ text: String) async {
        func say(_ r: String) { p.receive(id + "\t" + r) }
        try? await Task.sleep(for: .milliseconds(400))
        say(record("user", text))
        say(claude(#"{"type":"system","subtype":"init","model":"claude-opus-4-5","session_id":"d"}"#))
        try? await Task.sleep(for: .milliseconds(600))
        say(claude(#"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"x1","name":"Bash","input":{"command":"git status --short","description":"See what changed"}}]}}"#))
        try? await Task.sleep(for: .milliseconds(900))
        say(claude(#"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"x1","content":" M src/session.ts","is_error":false}]}}"#))
        let words = "This is the demo: on your own machine Claude Code would work on this now. One file has changed, src/session.ts: its lines show beside the composer's chips.".split(separator: " ")
        say(claude(#"{"type":"stream_event","event":{"type":"content_block_start","content_block":{"type":"text"}}}"#))
        for w in words {
            try? await Task.sleep(for: .milliseconds(60))
            say(claude(#"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"text":"\#(w) "}}}"#))
        }
        say(claude(#"{"type":"assistant","message":{"content":[{"type":"text","text":"\#(words.joined(separator: " "))"}]}}"#))
        say(claude(#"{"type":"result","subtype":"success","total_cost_usd":0.03,"duration_ms":3200,"model_usage_since_last_result":{"claude-opus-4-5":{"inputTokens":300,"cacheReadInputTokens":12000,"cacheCreationInputTokens":0,"outputTokens":120,"costUSD":0.03,"contextWindow":200000}}}"#))
    }
}

/// Launch arguments and the final:// link, to open screens with seeded state (as the Mac app's
/// inject file): -demo YES, -open <address>, -chat <id>, -sheet models|place|meter, -hello NO,
/// -list all (All Chats).
@MainActor
enum Debug {
    static func launch(_ model: AppModel) {
        let d = UserDefaults.standard
        if d.string(forKey: "hello") == "NO" { model.hello = false }
        if d.bool(forKey: "demo") { Demo.open(model) }
        if let a = d.string(forKey: "open"), let key = model.add(a, provider: .ssh) {
            model.path = [.machine(key)]
            if let r = Remote(address: a), !r.path.isEmpty { model.path.append(.project(r.address)) }
        }
        if let c = d.string(forKey: "chat"), case let .project(a)? = model.path.last {
            // "newbot" opens a new bot being made, as the + in the Bots section does.
            model.path.append(.chat(a, c == "newbot" ? model.project(a).newBot(freshSeed()) : c))
            if let p = d.string(forKey: "pick") { model.picks[a + "#" + c] = p }
        }
        if let s = d.string(forKey: "sheet") { pendingSheet = s }
        if d.string(forKey: "list") == "all" { model.path = [.everywhere] }
    }

    static var pendingSheet: String?

    /// -window 951x669: the app laid out in that many points, as on a screen or in a window of that size (debug builds).
    struct Window: ViewModifier {
        func body(content: Content) -> some View {
            #if DEBUG
            let w = (UserDefaults.standard.string(forKey: "window") ?? "").split(separator: "x").compactMap { Double($0) }
            if w.count == 2 { content.frame(width: w[0], height: w[1]).clipped() } else { content }
            #else
            content
            #endif
        }
    }

    #if DEBUG
    /// The last line of the debug inject file (`Documents/inject` in the app's container, as the
    /// Mac's `~/.final/inject`), and how many have come: views that answer one watch `count`.
    /// `top` and `end` scroll the transcript, `sheet <name>` opens one of a chat's sheets; `back` pops a screen; `chat <id>` opens one in the
    /// project on screen; `search <text>` types into the chat list's search.
    @MainActor @Observable final class Inject {
        static let shared = Inject()
        var line = ""
        var count = 0
    }

    /// What a shown file's card or its player says, a line of `Documents/shown` as it changes.
    @MainActor static func shown(_ path: String, _ words: String) {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("shown")
        let line = "\((path as NSString).lastPathComponent)\t\(words)\n"
        if line == lastShown { return }
        lastShown = line
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() } else { try? line.write(to: url, atomically: true, encoding: .utf8) }
    }
    private static var lastShown = ""

    @MainActor static func poll(_ model: AppModel) async {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("inject")
        // What was there before this launch is not for it.
        var seen = ((try? String(contentsOf: url, encoding: .utf8)) ?? "").split(separator: "\n").count
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(300))
            let lines = ((try? String(contentsOf: url, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
            guard lines.count > seen else { if lines.count < seen { seen = lines.count }; continue }
            for l in lines[seen...] {
                if l == "back", !model.path.isEmpty { model.path.removeLast() }
                // `url <link>`: a link opened in the app, as the Camera's `final://pair?…`.
                if l.hasPrefix("url "), let u = URL(string: String(l.dropFirst(4))) { if let p = PairLink(url: u) { model.pairing = p } else { open(u, model) } }
                if l.hasPrefix("chat "), case let .project(a)? = model.path.last {
                    // "new" and "newbot" open a new chat or a new bot being made, as the list's buttons do.
                    let c = String(l.dropFirst(5)), p = model.project(a)
                    model.path.append(.chat(a, c == "new" ? p.newID() : c == "newbot" ? p.newBot(freshSeed()) : c))
                }
                // `catchup`: what a background check does, now. `notetap <project> <chat>`: a tap
                // on a chat's banner, wherever the app is.
                // `share yes|no`: the consent sheet's answer, or the toggle's.
                if l.hasPrefix("share ") { model.share(l == "share yes") }
                if l == "catchup" { Task { await model.catchUp() } }
                if l.hasPrefix("notetap ") {
                    let w = l.split(separator: " ").map(String.init)
                    if w.count == 3 { model.open(project: w[1], chat: w[2]) }
                }
                Inject.shared.line = l
                Inject.shared.count += 1
                try? await Task.sleep(for: .milliseconds(200))
            }
            seen = lines.count
        }
    }
    #endif
    /// -send <text>: sends it once in the chat opened with -chat, when the link is up.
    static var pendingSend = UserDefaults.standard.string(forKey: "send")

    /// -trust YES (debug builds): trusts a new machine's key without the tap, for a scripted run.
    static func trustOnce(_ m: Machine, _ retry: @escaping () -> Void) {
        #if DEBUG
        guard UserDefaults.standard.bool(forKey: "trust") else { return }
        Task { @MainActor in m.trust(); retry() }
        #endif
    }

    /// final://demo, final://open?address=<address>&chat=<id>
    static func open(_ url: URL, _ model: AppModel) {
        guard url.scheme == "final" else { return }
        let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let v = { (k: String) in q.first { $0.name == k }?.value }
        switch url.host() {
        case "demo": Demo.open(model)
        case "open":
            guard let a = v("address"), let key = model.add(a, provider: .ssh) else { return }
            model.path = [.machine(key)]
            if let r = Remote(address: a), !r.path.isEmpty {
                model.path.append(.project(r.address))
                if let c = v("chat") { model.path.append(.chat(r.address, c)) }
            }
        default: break
        }
    }
}
