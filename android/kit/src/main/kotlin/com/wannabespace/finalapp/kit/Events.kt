package com.wannabespace.finalapp.kit

import java.time.OffsetDateTime
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.longOrNull

/** What the chat needs from an agent's stream (server/agents/claude.blood's Event): every agent's lines
 *  reach the window as Claude Code's stream-json, so one reader serves them all. */
sealed interface Event {
    data class Initialized(val model: String, val session: String) : Event
    data object ThinkStart : Event
    data class ThinkDelta(val text: String) : Event
    data class Thought(val text: String) : Event
    data object TextStart : Event
    data class TextDelta(val text: String) : Event
    data class Text(val text: String) : Event
    data class ToolStart(val id: String) : Event
    data class ToolInput(val json: String) : Event
    /** [at] is when its line was written by the agent's clock (ms since 1970, 0 without a
     *  timestamp): a call's and its result's say how long it ran, as the log keeps it. */
    data class ToolUse(val id: String, val description: String, val command: String, val at: Long) : Event
    data class ToolResult(val id: String, val output: String, val failed: Boolean, val at: Long) : Event
    data class ToolTime(val id: String, val ms: Long) : Event
    data class Ended(val summary: String) : Event
    /** The context's size, and the window it fills when the agent says it with it (0 when not). */
    data class Context(val tokens: Long, val window: Long = 0) : Event
    /** The agent compacted its context, which holds [tokens] now (0 when it does not say). */
    data class Compacted(val tokens: Long) : Event
    data class Done(val cost: Double, val ms: Long, val tokens: Long, val cached: Long, val window: Long, val failed: Boolean, val detail: String, val whole: Boolean = false) : Event
    data object Lost : Event
    data class Taken(val count: Int) : Event
    /** A rate limit event (rate_limit_event, read in both casings): its status, its type, its reset
     *  (ns since 1970, 0 for none) and how much is used (0 to 100, -1 unknown). */
    data class Limit(val status: String, val kind: String, val until: Long, val used: Int) : Event
    /** Why an assistant message was an error (its error code: "rate_limit", "billing_error"…). */
    data class Cause(val code: String) : Event
    /** A failed result's HTTP status, and the stop and reset the server or a peer wrote in it. */
    data class Stopped(val status: Int, val stop: String, val until: Long) : Event
}

private fun JsonObject?.obj(k: String) = this?.get(k) as? JsonObject
private fun JsonObject?.text(k: String) = (this?.get(k) as? JsonPrimitive)?.takeIf { it.isString }?.content
private fun JsonObject?.str(k: String) = text(k) ?: ""
private fun JsonObject?.num(k: String) = (this?.get(k) as? JsonPrimitive)?.takeIf { !it.isString }
private fun JsonObject?.int(k: String, d: Long = 0): Long = num(k)?.let { it.longOrNull ?: it.doubleOrNull?.toLong() } ?: d
private fun JsonObject?.dbl(k: String): Double = num(k)?.doubleOrNull ?: 0.0
private fun JsonObject?.bool(k: String): Boolean = num(k)?.booleanOrNull ?: false
private fun JsonObject?.objects(k: String): List<JsonObject> = (this?.get(k) as? JsonArray)?.filterIsInstance<JsonObject>() ?: emptyList()

/** When a line was written, from its timestamp (RFC 3339), in ms since 1970; 0 without one. */
private fun stampMs(o: JsonObject): Long {
    val text = o.str("timestamp")
    return if (text.isEmpty()) 0L else runCatching { OffsetDateTime.parse(text).toInstant().toEpochMilli() }.getOrDefault(0L)
}

/** The events in one line of Claude Code's stream-json output; a line it can't read gives none. */
fun parseEvents(line: String): List<Event> {
    val c = runCatching { Json.parseToJsonElement(line) }.getOrNull() as? JsonObject ?: return emptyList()
    val out = mutableListOf<Event>()
    if ((c["parent_tool_use_id"] ?: JsonNull) !is JsonNull) return emptyList()
    when (c.str("type")) {
        "system" -> when (c.str("subtype")) {
            "init" -> out += Event.Initialized(c.str("model"), c.str("session_id"))
            "compact_boundary" -> out += Event.Compacted(c.obj("compact_metadata").int("post_tokens"))
            "task_notification" -> {
                out += Event.ToolTime(c.str("tool_use_id"), c.int("duration_ms"))
                val summary = c.str("summary")
                if (summary.isNotEmpty()) out += Event.Ended(summary)
            }
        }
        "stream_event" -> {
            val e = c.obj("event") ?: return emptyList()
            val t = e.str("type")
            if (t == "content_block_start") {
                val block = e.obj("content_block")
                when (block.str("type")) {
                    "thinking" -> out += Event.ThinkStart
                    "text" -> out += Event.TextStart
                    "tool_use" -> out += Event.ToolStart(block.str("id"))
                }
            } else if (t == "content_block_delta") {
                val d = e.obj("delta")
                val text = d.text("text")
                if (text != null) out += Event.TextDelta(text)
                if (d.str("thinking").isNotEmpty()) out += Event.ThinkDelta(d.str("thinking"))
                if (d.str("partial_json").isNotEmpty()) out += Event.ToolInput(d.str("partial_json"))
            }
        }
        "rate_limit_event" -> {
            val info = c.obj("rate_limit_info") ?: return emptyList()
            val at = if (info["resetsAt"] != null) info.int("resetsAt") else info.int("resets_at")
            val until = if (at <= 0) 0L else if (at > 100_000_000_000) at * 1_000_000 else at * 1_000_000_000
            val u = info.num("utilization")?.doubleOrNull
            val used = if (u == null) -1 else Math.round(if (u <= 1) u * 100 else u).toInt()
            out += Event.Limit(info.str("status"), info.text("rateLimitType") ?: info.str("rate_limit_type"), until, used)
        }
        "assistant" -> {
            val code = c.str("error")
            if (code.isNotEmpty()) out += Event.Cause(code)
            val m = c.obj("message") ?: return out
            m.obj("usage")?.let { u ->
                out += Event.Context(u.int("input_tokens") + u.int("cache_read_input_tokens") + u.int("cache_creation_input_tokens") + u.int("output_tokens") + u.int("context_tokens"), u.int("context_window"))
            }
            for (b in m.objects("content")) when (b.str("type")) {
                "thinking" -> out += Event.Thought(b.str("thinking"))
                "text" -> out += Event.Text(b.str("text"))
                "tool_use" -> {
                    val input = b.obj("input")
                    out += Event.ToolUse(b.str("id"), input.str("description"), input.str("command"), stampMs(c))
                }
            }
        }
        "user" -> {
            val m = c.obj("message")
            if (c.bool("isReplay")) {
                val count = m.objects("content").count { it.str("type") == "text" }
                return listOf(Event.Taken(if (count == 0) 1 else count))
            }
            for (b in m.objects("content")) if (b.str("type") == "tool_result") {
                out += Event.ToolResult(b.str("tool_use_id"), contentText(b), b.bool("is_error"), stampMs(c))
            }
        }
        "result" -> {
            var tokens = 0L
            var cached = 0L
            var window = 0L
            var most = 0L
            var cost = if (c["total_cost_usd"] != null) 0.0 else -1.0
            c.obj("model_usage_since_last_result")?.let { models ->
                // Keys in a stable order, so the window is picked the same way every time.
                for (key in models.keys.sorted()) {
                    val m = models.obj(key)
                    val used = m.int("inputTokens") + m.int("cacheReadInputTokens") + m.int("cacheCreationInputTokens") + m.int("outputTokens")
                    cached += m.int("cacheReadInputTokens")
                    tokens += used
                    if (cost >= 0) cost += m.dbl("costUSD")
                    if (used >= most) {
                        most = used
                        window = m.int("contextWindow", window)
                    }
                }
            }
            if (c.str("startup_failure_reason") == "resume_target_not_found") out += Event.Lost
            if (c.bool("is_error") && (c["api_error_status"] != null || c["stop"] != null || c["until"] != null)) {
                out += Event.Stopped(c.int("api_error_status").toInt(), c.str("stop"), c.int("until"))
            }
            out += Event.Done(cost, c.int("duration_ms"), tokens, cached, window, c.bool("is_error"), resultDetail(c), c.str("subtype") == "success")
        }
    }
    return out
}

private fun strings(a: JsonArray?): List<String> = a?.mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content } ?: emptyList()

private fun resultDetail(c: JsonObject): String {
    val text = c.str("result")
    if (text.isNotEmpty()) return text
    val errors = strings(c["errors"] as? JsonArray)
    return if (errors.isEmpty()) c.str("subtype") else errors.joinToString("\n")
}

private fun contentText(b: JsonObject): String = b.text("content") ?: b.objects("content").mapNotNull { it.text("text") }.joinToString("\n")
