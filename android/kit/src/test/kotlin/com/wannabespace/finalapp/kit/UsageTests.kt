package com.wannabespace.finalapp.kit

import java.io.File
import java.time.Instant
import kotlin.test.Test
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject

// Analytics (Usage.kt): nothing before the person agrees, a turn counted once, and no property that
// could hold what was said or where. The twin of FinalKit's UsageTests.
class UsageTests {
    init { Kept.shelf = MemoryShelf() }

    private fun usage(key: String = "phc_test", host: String = "http://127.0.0.1:9", agreed: Boolean? = true): Usage {
        val u = Usage(MemoryShelf(), File(folder("usage"), "queue"), CoroutineScope(Dispatchers.Default))
        u.post = { _, _ -> null }
        u.begin(key, host, "0.4.0", 12, 26 to 2, "uk")
        if (agreed != null) u.share(agreed, dark = true, still = false)
        return u
    }

    private fun project(u: Usage, path: String = "/Users/someone/secret-repo"): Project =
        Project(Machine(Remote.of("ssh://secretuser@secrethost")!!, Provider.Tailscale), path).also { it.usage = u; it.ready = true }

    private fun json(line: String): JsonObject = Json.parseToJsonElement(line).jsonObject
    private fun properties(line: String): JsonObject = json(line)["properties"]!!.jsonObject
    private fun JsonObject.text(key: String): String? = (this[key] as? JsonPrimitive)?.content
    private fun names(u: Usage): List<String?> = u.lines.map { json(it).text("event") }

    private val result = "claude\t" + """{"type":"result","subtype":"success","result":"SECRET REPLY","duration_ms":4200,"total_cost_usd":0.25,"is_error":false,"model_usage_since_last_result":{"claude-opus-4-5":{"inputTokens":100,"outputTokens":40,"cacheReadInputTokens":1000,"cacheCreationInputTokens":60,"costUSD":0.25,"contextWindow":200000}}}"""
    private val tool = "claude\t" + """{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t1","name":"Bash","input":{"command":"cat SECRET","description":"SECRET"}}]}}"""

    @Test fun nothingIsRecordedBeforeThePersonAgreesNorWithoutAKey() {
        for (u in listOf(usage(agreed = null), usage(agreed = false), usage(key = ""), usage(host = ""))) {
            val p = project(u)
            val id = p.newID()
            p.show(id)
            p.send(id, "hi", pick = "opus")
            u.front(dark = false, still = false)
            u.machineAdd(Provider.Ssh)
            expect(!u.on && u.lines.isEmpty() && u.id.isEmpty() && p.turns.isEmpty())
        }
        // With no key the person is not asked, and an answer is not kept.
        expect(!usage(key = "").available && usage(key = "").agreed == null)
    }

    @Test fun agreeingBeginsAndStoppingForgets() {
        val u = usage()
        val id = u.id
        expect(id.length == 36 && names(u) == listOf("app_launch") && properties(u.lines[0]).text("first") == "true")
        u.front(dark = true, still = false)
        u.back()
        u.front(dark = true, still = false)
        expect(names(u) == listOf("app_launch", "app_launch", "app_activate"))
        u.share(false, dark = true, still = false)
        expect(u.agreed == false && u.lines.isEmpty() && u.id.isEmpty())
        u.machineAdd(Provider.Ssh)
        expect(u.lines.isEmpty())
        u.share(true, dark = true, still = false)
        expect(u.id.length == 36 && u.id != id)
    }

    @Test fun anEventIsPostHogsShape() {
        val u = usage()
        val l = u.line(Usage.Name.AppLaunch, Usage.Props(first = true), Instant.ofEpochMilli(1766678400500))
        expect(json(l).text("event") == "app_launch" && json(l).text("distinct_id") == u.id && json(l).text("uuid")?.length == 36)
        expect(json(l).text("timestamp") == "2025-12-25T16:00:00.500Z")
        val p = properties(l)
        val set = p["\$set"]!!.jsonObject
        expect(p.text("\$lib") == "final-android" && p.text("\$lib_version") == "0.4.0" && p["\$geoip_disable"] == JsonPrimitive(true))
        expect(p.text("app_version") == "0.4.0" && p["app_build"] == JsonPrimitive(12) && p.text("os_major") == "26" && p.text("os_minor") == "2" && p.text("language") == "uk")
        expect(set.text("app_version") == "0.4.0" && set.size == 5)
        expect("\$set" !in properties(u.line(Usage.Name.ChatNew, Usage.Props(), Instant.now())))
        expect(Usage.body("phc_k", listOf("{}", "{}")) == """{"api_key":"phc_k","batch":[{},{}]}""")
    }

    @Test fun aTurnThisPhoneSentIsRecordedOnceWithWhatItTookAndNoWords() {
        val u = usage()
        val p = project(u)
        val all = project(u, "*")
        val id = p.newID()
        p.show(id)
        p.show(id)
        p.send(id, "SECRET PROMPT", pick = "opus@high")
        for (q in listOf(p, all)) {
            q.receive("$id\t" + record("pick", "opus@high"))
            q.receive("$id\t" + record("user", "SECRET PROMPT"))
            q.receive("$id\t$tool")
            q.receive("$id\t$result")
        }
        expect(names(u) == listOf("app_launch", "chat_new", "message_send", "turn_end"))
        val sent = properties(u.lines[2])
        val end = properties(u.lines[3])
        expect(sent.text("first") == "true" && sent.text("queued") == "false" && sent.text("agent") == "claude" && sent.text("model") == "opus" && sent.text("place") == "tailscale")
        expect(end.text("outcome") == "ok" && end.text("tokens") == "1200" && end.text("cached_tokens") == "1000" && end.text("cost_usd") == "0.25")
        expect(end.text("duration_ms") == "4200" && end.text("tools") == "1" && end.text("context_window") == "200000")
        // A turn another window began is not this phone's.
        p.receive("$id\t" + record("user", "from the Mac"))
        p.receive("$id\t$result")
        expect(names(u).count { it == "turn_end" } == 1)
        p.rename(id, "SECRET NAME")
        p.archive(id)
        for (l in u.lines) expect("secret" !in l.lowercase() && "/Users" !in l && id !in l)
    }

    @Test fun aFailedTurnIsAKindAndAQueuedMessageBeginsTheNext() {
        val u = usage()
        val p = project(u)
        p.receive("c1\t" + record("user", "from the Mac"))
        p.send("c1", "next")
        p.receive("c1\t" + record("queued", "next"))
        p.receive("c1\t$result")
        expect(names(u) == listOf("app_launch", "message_send"))
        p.receive("c1\t" + records("fail", listOf("Not signed in", "Invalid API key SECRET")))
        val end = properties(u.lines.last())
        expect(names(u).last() == "turn_end" && end.text("failure") == "signed_out" && end.text("outcome") == "failed")
        expect("SECRET" !in u.lines.last())
    }

    @Test fun aTurnThatEndedWhileTheLinkWasDownIsRecordedAfterTheReplay() {
        val u = usage()
        val p = project(u)
        p.receive("c1\t" + record("user", "earlier"))
        p.receive("c1\t$result")
        p.send("c1", "go on")
        // Written to the link, and echoed.
        p.outbox = emptyList()
        p.receive("c1\t" + record("user", "go on"))
        p.rejoin()
        p.receive("c1\tlist\t" + listOf("/w", "t", "opus", "claude-opus-4-5", "", "0", "", "", "1", "1", "", "yes", "yes", "4", "", "Done", "2", "5000", "200000", "2400", "2000", "9000", "0", "0", "0.5", "yes", "", "", "", "", "", "", "", "", "").joinToString("\t", transform = ::jsonString))
        expect(names(u).last() == "message_send")
        p.settle()
        val end = properties(u.lines.last())
        expect(names(u).last() == "turn_end" && end.text("tokens") == "1200" && end.text("duration_ms") == "4800" && "tools" !in end)
    }

    @Test fun aLogComingInAfterTheMessageWentEndsNoTurn() {
        val u = usage()
        val p = project(u)
        p.receive("c1\t" + record("user", "earlier"))
        p.receive("c1\t" + records("fail", listOf("Not signed in", "Invalid API key")))
        p.send("c1", "go on")
        // The log asked for before the message went, then what the server says of the message.
        for (r in listOf("open", record("user", "earlier"), records("fail", listOf("Not signed in", "Invalid API key")), "shown", record("pick", "opus"))) p.receive("c1\t$r")
        expect(names(u) == listOf("app_launch", "message_send"))
        p.receive("c1\t" + record("user", "go on"))
        p.receive("c1\t$result")
        expect(names(u) == listOf("app_launch", "message_send", "turn_end") && properties(u.lines[2]).text("outcome") == "ok")
    }

    @Test fun theDemoRecordsNothing() {
        val u = usage()
        val p = project(u)
        p.offline = { _, _ -> }
        p.show(p.newID())
        p.send("d", "hi")
        expect(names(u) == listOf("app_launch"))
    }

    @Test fun aSendTakesWhatIsKeptAndKeepsWhatIsNot() = runBlocking {
        val u = usage()
        repeat(149) { u.record(Usage.Name.ChatNew) }
        val sizes = mutableListOf<Int>()
        u.post = { url, body ->
            expect(url == "http://127.0.0.1:9/batch/")
            sizes += json(body)["batch"]!!.jsonArray.size
            200 to 0.0
        }
        expect(u.send() == Usage.FLUSH_EVERY && sizes == listOf(100, 50) && u.lines.isEmpty())
        u.record(Usage.Name.ChatNew)
        u.post = { _, _ -> 503 to 60.0 }
        expect(u.send() == 60.0 && u.lines.size == 1)
        u.post = { _, _ -> 403 to 0.0 }
        u.send()
        expect(u.lines.isEmpty())
        repeat(Usage.QUEUE_MOST + 5) { u.record(Usage.Name.ChatNew) }
        expect(u.lines.size == Usage.QUEUE_MOST)
        for (s in listOf(204, 400, 418)) expect(Usage.reply(s, 0.0) == Usage.Reply.Gone)
        for (s in listOf(404, 408, 429, 500, 302)) expect(Usage.reply(s, 7.0) == Usage.Reply.Again(7.0))
        expect(Usage.reply(null, 0.0) == Usage.Reply.Again(0.0))
        expect(Usage.backoff(1, 0.0, 0.0) == 15.0 && Usage.backoff(3, 1.0, 0.0) == 61.0 && Usage.backoff(30, 0.0, 0.0) == 1800.0 && Usage.backoff(1, 0.0, 90.0) == 90.0)
    }

    @Test fun aTokenIsAWordTheAppKnows() {
        expect(Token.model("opus@high", listOf("opus")).text == "opus" && Token.model("codex:gpt-9-secret-fork", listOf("opus")).text == "other" && Token.model("", listOf("opus")).text == "default")
        expect(Token.level("opus@high", listOf("high")).text == "high" && Token.level("opus", emptyList()).text == "default" && Token.level("opus@mine", listOf("high")).text == "other")
        expect(Token.ran("claude-opus-4-5-20251101").text == "claude-opus-4-5-20251101" && Token.ran("/Users/me/project").text == "other" && Token.ran("my-own-model").text == "other" && Token.ran("").text == "unknown")
        expect(Token.version("1.2.3").text == "1.2.3" && Token.version("1.2 beta").text == "other" && Token.language("uk").text == "uk" && Token.language("Ukrainian").text == "und")
        val long = "x".repeat(100)
        expect(Token.of(long, listOf(long)).text == "other")
        expect(Usage.local("http://127.0.0.1:47811") && !Usage.local("http://127.0.0.1.evil.com") && !Usage.local("https://us.i.posthog.com"))
    }

    @Test fun failuresAreAKind() {
        expect(Usage.failure("API Error: 429 rate limit reached for requests") == Usage.Failure.RateLimited)
        expect(Usage.failure("Overloaded") == Usage.Failure.Overloaded)
        expect(Usage.failure("Prompt is too long") == Usage.Failure.ContextFull)
        expect(Usage.failure("Invalid API key · Please run /login") == Usage.Failure.SignedOut)
        expect(Usage.failure("something odd") == Usage.Failure.Other)
    }

    /** The repository's file [path]: the tests run in android/kit. */
    private fun source(path: String): String = File("../../$path").readText()

    @Test fun noPropertyCanHoldFreeTextAndTheDocHasEveryEvent() {
        val src = source("android/kit/src/main/kotlin/com/wannabespace/finalapp/kit/Usage.kt")
        val types = src.substringAfter("data class Props(").substringBefore("\n    )").lines().filter { ": " in it }.map { it.substringAfter(": ").substringBefore(" =") }
        expect(types.size == 29)
        for (t in types) expect(t in listOf("Int?", "Long?", "Double?", "Boolean?", "Token?", "AgentKind?", "Place?", "Outcome?", "Failure?", "Theme?", "ShownKind?"), t)
        expect("class Token private constructor(" in src)
        val rows = source("docs/ANALYTICS.md").substringAfter("\n## Phones\n").substringBefore("\n## ").lines().filter { it.startsWith("| `") }.map { it.split('`')[1] }.toSet()
        expect(rows == Usage.Name.entries.map(Usage::wire).toSet())
    }
}
