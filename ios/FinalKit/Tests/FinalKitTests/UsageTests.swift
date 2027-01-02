import Testing
import Foundation
@testable import FinalKit

// Analytics (Usage.swift): nothing before the person agrees, a turn counted once, and no property
// that could hold what was said or where.

@MainActor private func usage(key: String = "phc_test", host: String = "http://127.0.0.1:9", agreed: Bool? = true) -> Usage {
    let name = "usage.\(UUID().uuidString)"
    let u = Usage(defaults: UserDefaults(suiteName: name)!, file: FileManager.default.temporaryDirectory.appendingPathComponent(name))
    u.post = { _, _ in nil }
    u.begin(key: key, host: host, version: "0.4.0", build: 12, os: (26, 2), language: "uk")
    if let agreed { u.share(agreed, dark: true, still: false) }
    return u
}

@MainActor private func project(_ u: Usage, path: String = "/Users/someone/secret-repo") -> Project {
    let p = Project(machine: Machine(remote: Remote(address: "ssh://secretuser@secrethost")!, provider: .tailscale), path: path)
    p.usage = u
    p.ready = true
    return p
}

private func properties(_ line: String) -> [String: Any] { json(line)["properties"] as? [String: Any] ?? [:] }
private func json(_ line: String) -> [String: Any] { (try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]) ?? [:] }
@MainActor private func names(_ u: Usage) -> [String] { u.lines.map { json($0)["event"] as? String ?? "" } }

private let result = "claude\t" + #"{"type":"result","subtype":"success","result":"SECRET REPLY","duration_ms":4200,"total_cost_usd":0.25,"is_error":false,"model_usage_since_last_result":{"claude-opus-4-5":{"inputTokens":100,"outputTokens":40,"cacheReadInputTokens":1000,"cacheCreationInputTokens":60,"costUSD":0.25,"contextWindow":200000}}}"#
private let tool = "claude\t" + #"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t1","name":"Bash","input":{"command":"cat SECRET","description":"SECRET"}}]}}"#

@MainActor @Test func nothingIsRecordedBeforeThePersonAgreesNorWithoutAKey() {
    for u in [usage(agreed: nil), usage(agreed: false), usage(key: ""), usage(host: "")] {
        let p = project(u)
        let id = p.newID()
        p.show(id)
        p.send(id, text: "hi", pick: "opus")
        u.front(dark: false, still: false)
        u.machineAdd(.ssh)
        #expect(!u.on && u.lines.isEmpty && u.id.isEmpty && p.turns.isEmpty)
    }
    // With no key the person is not asked, and an answer is not kept.
    #expect(!usage(key: "").available && usage(key: "").agreed == nil)
}

@MainActor @Test func agreeingBeginsAndStoppingForgets() {
    let u = usage()
    let id = u.id
    #expect(id.count == 36 && names(u) == ["app_launch"] && properties(u.lines[0])["first"] as? Bool == true)
    u.front(dark: true, still: false)
    u.back()
    u.front(dark: true, still: false)
    #expect(names(u) == ["app_launch", "app_launch", "app_activate"])
    u.share(false, dark: true, still: false)
    #expect(u.agreed == false && u.lines.isEmpty && u.id.isEmpty)
    u.machineAdd(.ssh)
    #expect(u.lines.isEmpty)
    u.share(true, dark: true, still: false)
    #expect(u.id.count == 36 && u.id != id)
}

@MainActor @Test func anEventIsPostHogsShape() {
    let u = usage()
    let l = u.line(.appLaunch, Usage.Props(first: true), at: Date(timeIntervalSince1970: 1766678400.5))
    #expect(json(l)["event"] as? String == "app_launch" && json(l)["distinct_id"] as? String == u.id && (json(l)["uuid"] as? String)?.count == 36)
    #expect(json(l)["timestamp"] as? String == "2025-12-25T16:00:00.500Z")
    let p = properties(l), set = p["$set"] as? [String: Any]
    #expect(p["$lib"] as? String == "final-ios" && p["$lib_version"] as? String == "0.4.0" && p["$geoip_disable"] as? Bool == true)
    #expect(p["app_version"] as? String == "0.4.0" && p["app_build"] as? Int == 12 && p["os_major"] as? Int == 26 && p["os_minor"] as? Int == 2 && p["language"] as? String == "uk")
    #expect(set?["app_version"] as? String == "0.4.0" && set?.count == 5)
    #expect(properties(u.line(.chatNew, Usage.Props(), at: Date()))["$set"] == nil)
    #expect(String(decoding: Usage.body("phc_k", ["{}", "{}"]), as: UTF8.self) == #"{"api_key":"phc_k","batch":[{},{}]}"#)
}

@MainActor @Test func aTurnThisPhoneSentIsRecordedOnceWithWhatItTookAndNoWords() {
    let u = usage()
    let p = project(u), all = project(u, path: "*")
    let id = p.newID()
    p.show(id)
    p.show(id)
    p.send(id, text: "SECRET PROMPT", images: [], pick: "opus@high")
    for q in [p, all] {
        q.receive("\(id)\t" + record("pick", "opus@high"))
        q.receive("\(id)\t" + record("user", "SECRET PROMPT"))
        q.receive("\(id)\t" + tool)
        q.receive("\(id)\t" + result)
    }
    #expect(names(u) == ["app_launch", "chat_new", "message_send", "turn_end"])
    let sent = properties(u.lines[2]), end = properties(u.lines[3])
    #expect(sent["first"] as? Bool == true && sent["queued"] as? Bool == false && sent["agent"] as? String == "claude" && sent["model"] as? String == "opus" && sent["place"] as? String == "tailscale")
    #expect(end["outcome"] as? String == "ok" && end["tokens"] as? Int == 1200 && end["cached_tokens"] as? Int == 1000 && end["cost_usd"] as? Double == 0.25)
    #expect(end["duration_ms"] as? Int == 4200 && end["tools"] as? Int == 1 && end["context_window"] as? Int == 200000)
    // A turn another window began is not this phone's.
    p.receive("\(id)\t" + record("user", "from the Mac"))
    p.receive("\(id)\t" + result)
    #expect(names(u).filter { $0 == "turn_end" }.count == 1)
    p.rename(id, "SECRET NAME")
    p.archive(id)
    for l in u.lines { #expect(!l.lowercased().contains("secret") && !l.contains("/Users") && !l.contains(id)) }
}

@MainActor @Test func aFailedTurnIsAKindAndAQueuedMessageBeginsTheNext() {
    let u = usage()
    let p = project(u)
    p.receive("c1\t" + record("user", "from the Mac"))
    p.send("c1", text: "next")
    p.receive("c1\t" + record("queued", "next"))
    p.receive("c1\t" + result)
    #expect(names(u) == ["app_launch", "message_send"])
    p.receive("c1\t" + records("fail", ["Not signed in", "Invalid API key SECRET"]))
    #expect(names(u).last == "turn_end" && properties(u.lines[2])["failure"] as? String == "signed_out" && properties(u.lines[2])["outcome"] as? String == "failed")
    #expect(!u.lines[2].contains("SECRET"))
}

@MainActor @Test func aTurnThatEndedWhileTheLinkWasDownIsRecordedAfterTheReplay() {
    let u = usage()
    let p = project(u)
    p.receive("c1\t" + record("user", "earlier"))
    p.receive("c1\t" + result)
    p.send("c1", text: "go on")
    // Written to the link, and echoed.
    p.outbox = []
    p.receive("c1\t" + record("user", "go on"))
    p.rejoin()
    p.receive("c1\tlist\t" + ["/w", "t", "opus", "claude-opus-4-5", "", "0", "", "", "1", "1", "", "yes", "yes", "4", "", "Done", "2", "5000", "200000", "2400", "2000", "9000", "0", "0", "0.5", "yes", "", "", "", "", "", "", "", "", ""].map(jsonString).joined(separator: "\t"))
    #expect(names(u).last == "message_send")
    p.settle()
    let end = properties(u.lines.last!)
    #expect(names(u).last == "turn_end" && end["tokens"] as? Int == 1200 && end["duration_ms"] as? Int == 4800 && end["tools"] == nil)
}

@MainActor @Test func aLogComingInAfterTheMessageWentEndsNoTurn() {
    let u = usage()
    let p = project(u)
    p.receive("c1\t" + record("user", "earlier"))
    p.receive("c1\t" + records("fail", ["Not signed in", "Invalid API key"]))
    p.send("c1", text: "go on")
    // The log asked for before the message went, then what the server says of the message.
    for r in ["open", record("user", "earlier"), records("fail", ["Not signed in", "Invalid API key"]), "shown", record("pick", "opus")] { p.receive("c1\t" + r) }
    #expect(names(u) == ["app_launch", "message_send"])
    p.receive("c1\t" + record("user", "go on"))
    p.receive("c1\t" + result)
    #expect(names(u) == ["app_launch", "message_send", "turn_end"] && properties(u.lines[2])["outcome"] as? String == "ok")
}

@MainActor @Test func theDemoRecordsNothing() {
    let u = usage()
    let p = project(u)
    p.offline = { _, _ in }
    p.show(p.newID())
    p.send("d", text: "hi")
    #expect(names(u) == ["app_launch"])
}

@MainActor @Test func aSendTakesWhatIsKeptAndKeepsWhatIsNot() async {
    let u = usage()
    for _ in 0..<149 { u.record(.chatNew) }
    var sizes: [Int] = []
    u.post = { url, body in
        #expect(url.absoluteString == "http://127.0.0.1:9/batch/")
        sizes.append(((try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["batch"] as? [Any])?.count ?? 0)
        return (200, 0)
    }
    #expect(await u.send() == Usage.flushEvery && sizes == [100, 50] && u.lines.isEmpty)
    u.record(.chatNew)
    u.post = { _, _ in (503, 60) }
    #expect(await u.send() == 60 && u.lines.count == 1)
    u.post = { _, _ in (403, 0) }
    _ = await u.send()
    #expect(u.lines.isEmpty)
    for _ in 0..<(Usage.queueMost + 5) { u.record(.chatNew) }
    #expect(u.lines.count == Usage.queueMost)
    #expect(Usage.reply(204, after: 0) == .gone && Usage.reply(400, after: 0) == .gone && Usage.reply(418, after: 0) == .gone)
    for s in [404, 408, 429, 500, 302] { #expect(Usage.reply(s, after: 7) == .again(7)) }
    #expect(Usage.reply(nil, after: 0) == .again(0))
    #expect(Usage.backoff(1, jitter: 0, after: 0) == 15 && Usage.backoff(3, jitter: 1, after: 0) == 61 && Usage.backoff(30, jitter: 0, after: 0) == 1800 && Usage.backoff(1, jitter: 0, after: 90) == 90)
}

@Test func aTokenIsAWordTheAppKnows() {
    #expect(Token.model("opus@high", ["opus"]).text == "opus" && Token.model("codex:gpt-9-secret-fork", ["opus"]).text == "other" && Token.model("", ["opus"]).text == "default")
    #expect(Token.level("opus@high", ["high"]).text == "high" && Token.level("opus", []).text == "default" && Token.level("opus@mine", ["high"]).text == "other")
    #expect(Token.ran("claude-opus-4-5-20251101").text == "claude-opus-4-5-20251101" && Token.ran("/Users/me/project").text == "other" && Token.ran("my-own-model").text == "other" && Token.ran("").text == "unknown")
    #expect(Token.version("1.2.3").text == "1.2.3" && Token.version("1.2 beta").text == "other" && Token.language("uk").text == "uk" && Token.language("Ukrainian").text == "und")
    let long = String(repeating: "x", count: 100)
    #expect(Token.of(long, [long]).text == "other")
    #expect(Usage.local("http://127.0.0.1:47811") && !Usage.local("http://127.0.0.1.evil.com") && !Usage.local("https://us.i.posthog.com"))
}

@MainActor @Test func failuresAreAKind() {
    #expect(Usage.failure("API Error: 429 rate limit reached for requests") == .rateLimited)
    #expect(Usage.failure("Overloaded") == .overloaded)
    #expect(Usage.failure("Prompt is too long") == .contextFull)
    #expect(Usage.failure("Invalid API key · Please run /login") == .signedOut)
    #expect(Usage.failure("something odd") == .other)
}

/// The repository's file `path`, found from this test's own.
private func source(_ path: String) -> String {
    var u = URL(filePath: #filePath)
    for _ in 0..<5 { u.deleteLastPathComponent() }
    return (try? String(contentsOf: u.appending(path: path), encoding: .utf8)) ?? ""
}

@Test func noPropertyCanHoldFreeTextAndTheDocHasEveryEvent() {
    let src = source("ios/FinalKit/Sources/FinalKit/Usage.swift")
    let props = src.components(separatedBy: "struct Props: Encodable {")[1].components(separatedBy: "\n    }")[0]
    let types = props.split(separator: "\n").compactMap { $0.components(separatedBy: ": ").last }
    #expect(types.count == 29)
    for t in types { #expect(["Int?", "Double?", "Bool?", "Token?", "AgentKind?", "Place?", "Outcome?", "Failure?", "Theme?", "ShownKind?"].contains(t), "\(t)") }
    #expect(src.contains("fileprivate init(_ word: String)"))
    let doc = source("docs/ANALYTICS.md").components(separatedBy: "\n## Phones\n").last ?? ""
    let rows = Set(doc.components(separatedBy: "\n## ")[0].split(separator: "\n").filter { $0.hasPrefix("| `") }.map { String($0.split(separator: "`")[1]) })
    #expect(rows == Set(Usage.Name.allCases.map(\.rawValue)))
}
