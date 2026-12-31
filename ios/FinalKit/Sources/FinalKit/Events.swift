import Foundation

/// What the chat needs from an agent's stream (server/agents/claude.blood's `Event`): every agent's lines
/// reach the window as Claude Code's stream-json, so one reader serves them all.
public enum Event: Equatable, Sendable {
    case initialized(model: String, session: String)
    case thinkStart
    case thinkDelta(String)
    case thought(String)
    case textStart
    case textDelta(String)
    case text(String)
    case toolStart(id: String)
    case toolInput(String)
    /// `at` is when its line was written by the agent's clock (ms since 1970, 0 without a
    /// `timestamp`): a call's and its result's say how long it ran, as the log keeps it.
    case toolUse(id: String, description: String, command: String, at: Int)
    case toolResult(id: String, output: String, failed: Bool, at: Int)
    case toolTime(id: String, ms: Int)
    case ended(summary: String)
    /// The context's size, and the window it fills when the agent says it with it (0 when not).
    case context(tokens: Int, window: Int = 0)
    /// The agent compacted its context, which holds `tokens` now (0 when it does not say).
    case compacted(tokens: Int)
    case done(cost: Double, ms: Int, tokens: Int, cached: Int, window: Int, failed: Bool, detail: String, whole: Bool = false)
    case lost
    case taken(count: Int)
    /// A rate limit event (`rate_limit_event`, read in both casings): its status, its type, its
    /// reset (ns since 1970, 0 for none) and how much is used (0 to 100, -1 unknown).
    case limit(status: String, kind: String, until: Int64, used: Int)
    /// Why an assistant message was an error (its `error` code: "rate_limit", "billing_error"…).
    case cause(String)
    /// A failed result's HTTP status, and the stop and reset the server or a peer wrote in it.
    case stopped(status: Int, stop: String, until: Int64)
}

private typealias Obj = [String: Any]

private func str(_ o: Obj?, _ k: String, _ d: String = "") -> String { (o?[k] as? String) ?? d }
private func int(_ o: Obj?, _ k: String, _ d: Int = 0) -> Int { (o?[k] as? NSNumber)?.intValue ?? d }
private func dbl(_ o: Obj?, _ k: String) -> Double { (o?[k] as? NSNumber)?.doubleValue ?? 0 }
private func bool(_ o: Obj?, _ k: String) -> Bool { (o?[k] as? NSNumber)?.boolValue ?? false }

/// When a line was written, from its `timestamp` (RFC 3339), in ms since 1970; 0 without one.
private func stampMs(_ o: Obj) -> Int {
    let text = str(o, "timestamp")
    if text.isEmpty { return 0 }
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let d = f.date(from: text) ?? ISO8601DateFormatter().date(from: text) { return Int((d.timeIntervalSince1970 * 1000).rounded()) }
    return 0
}

/// The events in one line of Claude Code's stream-json output; a line it can't read gives none.
public func parseEvents(_ line: String) -> [Event] {
    guard let data = line.data(using: .utf8),
          let c = (try? JSONSerialization.jsonObject(with: data)) as? Obj else { return [] }
    var out: [Event] = []
    if c["parent_tool_use_id"] != nil, !(c["parent_tool_use_id"] is NSNull) { return [] }
    let kind = str(c, "type")
    switch kind {
    case "system":
        let sub = str(c, "subtype")
        if sub == "init" { out.append(.initialized(model: str(c, "model"), session: str(c, "session_id"))) }
        if sub == "compact_boundary" { out.append(.compacted(tokens: int(c["compact_metadata"] as? Obj, "post_tokens"))) }
        if sub == "task_notification" {
            out.append(.toolTime(id: str(c, "tool_use_id"), ms: int(c, "duration_ms")))
            let summary = str(c, "summary")
            if !summary.isEmpty { out.append(.ended(summary: summary)) }
        }
    case "stream_event":
        guard let e = c["event"] as? Obj else { return [] }
        let t = str(e, "type")
        if t == "content_block_start" {
            let block = e["content_block"] as? Obj
            switch str(block, "type") {
            case "thinking": out.append(.thinkStart)
            case "text": out.append(.textStart)
            case "tool_use": out.append(.toolStart(id: str(block, "id")))
            default: break
            }
        } else if t == "content_block_delta", let d = e["delta"] as? Obj {
            if let text = d["text"] as? String { out.append(.textDelta(text)) }
            if let text = d["thinking"] as? String, !text.isEmpty { out.append(.thinkDelta(text)) }
            if let json = d["partial_json"] as? String, !json.isEmpty { out.append(.toolInput(json)) }
        }
    case "rate_limit_event":
        guard let info = c["rate_limit_info"] as? Obj else { return [] }
        func any(_ a: String, _ b: String) -> Any? { info[a] ?? info[b] }
        let at = (any("resetsAt", "resets_at") as? NSNumber)?.int64Value ?? 0
        let until: Int64 = at <= 0 ? 0 : at > 100_000_000_000 ? at * 1_000_000 : at * 1_000_000_000
        var used = -1
        if let u = (any("utilization", "utilization") as? NSNumber)?.doubleValue { used = Int((u <= 1 ? u * 100 : u).rounded()) }
        return [.limit(status: str(info, "status"), kind: (any("rateLimitType", "rate_limit_type") as? String) ?? "", until: until, used: used)]
    case "assistant":
        if let code = c["error"] as? String, !code.isEmpty { out.append(.cause(code)) }
        guard let m = c["message"] as? Obj else { return out }
        if let u = m["usage"] as? Obj {
            out.append(.context(tokens: int(u, "input_tokens") + int(u, "cache_read_input_tokens") + int(u, "cache_creation_input_tokens") + int(u, "output_tokens") + int(u, "context_tokens"), window: int(u, "context_window")))
        }
        for b in (m["content"] as? [Obj]) ?? [] {
            switch str(b, "type") {
            case "thinking": out.append(.thought(str(b, "thinking")))
            case "text": out.append(.text(str(b, "text")))
            case "tool_use":
                let input = b["input"] as? Obj
                out.append(.toolUse(id: str(b, "id"), description: str(input, "description"), command: str(input, "command"), at: stampMs(c)))
            default: break
            }
        }
    case "user":
        let m = c["message"] as? Obj
        if bool(c, "isReplay") {
            var count = 0
            if let blocks = m?["content"] as? [Obj] { count = blocks.filter { str($0, "type") == "text" }.count }
            out.append(.taken(count: count == 0 ? 1 : count))
            return out
        }
        for b in (m?["content"] as? [Obj]) ?? [] where str(b, "type") == "tool_result" {
            out.append(.toolResult(id: str(b, "tool_use_id"), output: contentText(b), failed: bool(b, "is_error"), at: stampMs(c)))
        }
    case "result":
        var tokens = 0, cached = 0, window = 0, most = 0
        var cost: Double = c["total_cost_usd"] != nil ? 0 : -1
        if let models = c["model_usage_since_last_result"] as? Obj {
            // Keys in a stable order, so the window is picked the same way every time.
            for key in models.keys.sorted() {
                let m = models[key] as? Obj
                let used = int(m, "inputTokens") + int(m, "cacheReadInputTokens") + int(m, "cacheCreationInputTokens") + int(m, "outputTokens")
                cached += int(m, "cacheReadInputTokens")
                tokens += used
                if cost >= 0 { cost += dbl(m, "costUSD") }
                if used >= most {
                    most = used
                    window = int(m, "contextWindow", window)
                }
            }
        }
        if str(c, "startup_failure_reason") == "resume_target_not_found" { out.append(.lost) }
        if bool(c, "is_error") && (c["api_error_status"] != nil || c["stop"] != nil || c["until"] != nil) {
            out.append(.stopped(status: int(c, "api_error_status"), stop: str(c, "stop"), until: (c["until"] as? NSNumber)?.int64Value ?? 0))
        }
        out.append(.done(cost: cost, ms: int(c, "duration_ms"), tokens: tokens, cached: cached, window: window, failed: bool(c, "is_error"), detail: resultDetail(c), whole: str(c, "subtype") == "success"))
    default: break
    }
    return out
}

private func resultDetail(_ c: Obj) -> String {
    let text = str(c, "result")
    if !text.isEmpty { return text }
    let errors = ((c["errors"] as? [Any]) ?? []).compactMap { $0 as? String }
    return errors.isEmpty ? str(c, "subtype") : errors.joined(separator: "\n")
}

private func contentText(_ b: Obj) -> String {
    if let s = b["content"] as? String { return s }
    let parts = ((b["content"] as? [Obj]) ?? []).compactMap { $0["text"] as? String }
    return parts.joined(separator: "\n")
}
