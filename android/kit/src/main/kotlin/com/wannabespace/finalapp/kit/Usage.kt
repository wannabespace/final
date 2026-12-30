package com.wannabespace.finalapp.kit

import java.io.File
import java.net.HttpURLConnection
import java.net.URI
import java.time.Instant
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.UUID
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.round
import kotlin.random.Random
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

// Usage analytics (usage/usage.blood's twin on the phone; docs/ANALYTICS.md, Phones): which features are used
// and how much each turn used, as events of one fixed catalogue (Usage.Name) whose properties are typed
// (Usage.Props), sent in batches to the developer's PostHog project (usage/posthog.blood, through gen.swift)
// only once the person has agreed. What was said or where is never a property: no field of Props is a
// string but a Token, which only this file makes, from a word of a fixed shape that a list the app knows
// has, or else "other".

/** The one property type that holds text. */
class Token private constructor(val text: String) {
    internal companion object {
        /** The most a token's word can be. */
        const val MOST = 64
        private val families = listOf("claude-", "gpt-", "o1", "o3", "o4", "codex", "gemini-", "grok-")

        /** [word] when it is one of [known] and of a token's shape, else "other". */
        fun of(word: String, known: List<String>): Token = Token(if (word in known && shaped(word)) word else "other")

        /** Lowercase letters, digits and . _ - : [ ], at most [MOST]. */
        private fun shaped(word: String): Boolean = word.length in 1..MOST && word.all { it in 'a'..'z' || it in '0'..'9' || it in "._-:[]" }

        /** A pick's model as the model list names it, "default" for an agent's own. */
        fun model(pick: String, known: List<String>): Token = splitLevel(pick).first.let { if (it.isEmpty()) Token("default") else of(it, known) }

        /** A pick's reasoning level, "default" for none. */
        fun level(pick: String, known: List<String>): Token = if ('@' in pick) of(splitLevel(pick).second, known) else Token("default")

        /** The model an agent said it ran, kept when it starts as the agents' own ids do; "unknown" before
         *  any turn says. */
        fun ran(id: String): Token = Token(if (id.isEmpty()) "unknown" else if (shaped(id) && families.any { id.startsWith(it) }) id else "other")

        /** The app's version ("0.1.0"), "dev" for none. */
        fun version(v: String): Token = Token(if (v.isEmpty()) "dev" else if (v.length <= 16 && v.all { it in '0'..'9' || it == '.' }) v else "other")

        /** The device's language as its two or three letters, "und" when unknown. */
        fun language(code: String): Token = Token(if (code.length in 2..3 && code.all { it in 'a'..'z' }) code else "und")
    }
}

/** The app's analytics: whether the person agreed and the install's id (in [shelf]), the events waiting
 *  (kept in the small [file]) and their sending. Silent with no key or host, and until share(true). */
class Usage(private val shelf: Shelf, private val file: File, private val scope: CoroutineScope = MainScope()) {
    /** The phone's catalogue: names the Mac's has (usage/catalogue.blood's Name), for the same acts. */
    internal enum class Name {
        AppLaunch, AppActivate,
        MachineAdd, MachineForget, MachineLink, ProjectOpen, FileOpen,
        ChatNew, ChatOpen, ChatArchive, ChatUnarchive, ChatRename,
        MessageSend, TurnStop, TurnContinue, TurnEnd, ModelPick, AnswerPick, QueueInterrupt, QueueEdit, QueueRemove,
        BotNew, BotCreate,
    }

    internal enum class Outcome { Ok, Failed, Stopped }
    internal enum class Failure { SignedOut, RateLimited, Overloaded, ContextFull, SessionLost, AgentMissing, Network, Refused, Timeout, Other }
    internal enum class Theme { Light, Dark }
    internal enum class AgentKind { Claude, Codex, Antigravity, Grok }
    internal enum class Place { Ssh, Tailscale }

    /** Every property an event can have; one sets those it has and the rest are left out. Only numbers,
     *  booleans, the enums above and Token: UsageTests reads this to prove it. */
    internal data class Props(
        val agent: AgentKind? = null,
        val model: Token? = null,
        val modelRan: Token? = null,
        val level: Token? = null,
        val place: Place? = null,
        val bot: Boolean? = null,
        val kid: Boolean? = null,
        val outcome: Outcome? = null,
        val failure: Failure? = null,
        val tokens: Long? = null,
        val cachedTokens: Long? = null,
        val costUsd: Double? = null,
        val contextTokens: Long? = null,
        val contextWindow: Long? = null,
        val durationMs: Long? = null,
        val tools: Int? = null,
        val asks: Boolean? = null,
        val first: Boolean? = null,
        val queued: Boolean? = null,
        val images: Int? = null,
        val archived: Boolean? = null,
        val folders: Int? = null,
        val machines: Int? = null,
        val index: Int? = null,
        val count: Int? = null,
        val question: Int? = null,
        val kind: ShownKind? = null,
        val theme: Theme? = null,
        val reduceMotion: Boolean? = null,
    ) {
        fun json(): Map<String, JsonElement> = fields(
            "agent" to agent, "model" to model, "model_ran" to modelRan, "level" to level, "place" to place, "bot" to bot, "kid" to kid,
            "outcome" to outcome, "failure" to failure, "tokens" to tokens, "cached_tokens" to cachedTokens, "cost_usd" to costUsd,
            "context_tokens" to contextTokens, "context_window" to contextWindow, "duration_ms" to durationMs, "tools" to tools, "asks" to asks,
            "first" to first, "queued" to queued, "images" to images, "archived" to archived, "folders" to folders, "machines" to machines,
            "index" to index, "count" to count, "question" to question, "theme" to theme, "reduce_motion" to reduceMotion,
        )
    }

    /** What every event carries, and app_launch sets on the install (PostHog's person). */
    private class Common(val version: Token, val build: Int, val osMajor: Int, val osMinor: Int, val language: Token) {
        fun json(): Map<String, JsonElement> = fields("app_version" to version, "app_build" to build, "os_major" to osMajor, "os_minor" to osMinor, "language" to language)
    }

    /** What an answer means for the events sent: kept or refused for good, they go; else they are tried
     *  again, after the seconds the server asked for. */
    internal sealed interface Reply {
        data object Gone : Reply
        data class Again(val after: Double) : Reply
    }

    private var key = ""
    private var host = ""
    private var common = Common(Token.version(""), 0, 0, 0, Token.language(""))

    /** Posts a body to an address: the answer's status and its Retry-After, null for no answer. */
    internal var post: suspend (String, String) -> Pair<Int, Double>? = ::http
    internal var lines: List<String> = emptyList()
        private set
    private var job: Job? = null
    private var sending = false
    private var fails = 0

    /** Whether this launch was seen in front yet, and whether the app has been away since. */
    private var launched = false
    private var away = false

    /** Whether this build can send at all: it has a project key and a host. */
    val available: Boolean get() = key.isNotEmpty() && host.isNotEmpty()

    /** What the person said: null until asked. */
    val agreed: Boolean? get() = shelf["usage.agreed"]?.let { it == "yes" }

    /** Whether events are recorded. */
    val on: Boolean get() = available && agreed == true

    /** The random id of this install, made as the person agrees and gone as they stop. */
    internal val id: String get() = shelf["usage.id"] ?: ""

    /** Sets it up as the app starts: where events go (nowhere with either empty) and what each carries. */
    fun begin(key: String, host: String, version: String, build: Int, os: Pair<Int, Int>, language: String) {
        this.key = key.trim()
        this.host = host.trim()
        common = Common(Token.version(version), build, os.first, os.second, Token.language(language))
        if (!on) return
        lines = runCatching { file.readLines() }.getOrDefault(emptyList()).filter { it.isNotEmpty() }
        if (lines.isNotEmpty()) schedule(FLUSH_EVERY)
    }

    /** The person's answer, given or taken back at any time: no empties what waits and forgets the id. */
    fun share(yes: Boolean, dark: Boolean, still: Boolean) {
        if (!available || yes == agreed) return
        job?.cancel()
        job = null
        lines = emptyList()
        fails = 0
        file.delete()
        shelf["usage.agreed"] = if (yes) "yes" else "no"
        shelf["usage.id"] = if (yes) UUID.randomUUID().toString() else null
        if (yes) launch(true, dark, still)
    }

    // What the app says

    /** The app came in front: its launch the first time, a return after being away. */
    fun front(dark: Boolean, still: Boolean) {
        if (!launched) launch(false, dark, still) else if (away) record(Name.AppActivate)
        launched = true
        away = false
    }

    /** The app went away: what waits is kept, and sent now while Android still lets it run. */
    fun back() {
        away = true
        if (lines.isEmpty()) return
        save()
        if (fails == 0 && !sending) {
            job?.cancel()
            job = null
            schedule(0.0)
        }
    }

    private fun launch(first: Boolean, dark: Boolean, still: Boolean) {
        if (on) record(Name.AppLaunch, Props(first = first, machines = Kept.machines.size, theme = if (dark) Theme.Dark else Theme.Light, reduceMotion = still))
    }

    fun machineAdd(p: Provider) { if (on) record(Name.MachineAdd, Props(place = place(p), machines = Kept.machines.size)) }
    fun machineForget(p: Provider) = record(Name.MachineForget, Props(place = place(p)))
    fun projectOpen(p: Provider) = record(Name.ProjectOpen, Props(place = place(p)))

    /** A file a reply shows, or names, was asked for: whether this phone shows it, never its name. */
    fun fileOpen(k: ShownKind, shown: Boolean) = record(Name.FileOpen, Props(outcome = if (shown) Outcome.Ok else Outcome.Failed, kind = k))

    // Recording and sending

    internal fun record(name: Name, props: Props = Props()) {
        if (!on) return
        lines = (lines + line(name, props, Instant.now())).takeLast(QUEUE_MOST)
        schedule(FLUSH_EVERY)
    }

    internal fun line(name: Name, props: Props, at: Instant): String {
        val said = props.json() + common.json() + fields("\$lib_version" to common.version, "\$geoip_disable" to true) + ("\$lib" to JsonPrimitive("final-android")) +
            if (name == Name.AppLaunch) mapOf("\$set" to JsonObject(common.json())) else emptyMap()
        return JsonObject(mapOf(
            "event" to JsonPrimitive(wire(name)), "distinct_id" to JsonPrimitive(id), "uuid" to JsonPrimitive(UUID.randomUUID().toString()),
            "timestamp" to JsonPrimitive(stamp.format(at)), "properties" to JsonObject(said),
        )).toString()
    }

    private fun save() { runCatching { file.writeText(lines.joinToString("\n")) } }

    /** Keeps what waits and sends it, in [seconds]; one at a time. */
    private fun schedule(seconds: Double) {
        if (job != null) return
        job = scope.launch {
            delay((seconds * 1000).toLong())
            save()
            val next = send()
            job = null
            if (lines.isNotEmpty()) schedule(next)
        }
    }

    /** Sends what waits, a batch at a time, and gives how long to wait before the next send. */
    internal suspend fun send(): Double {
        if (!on) return FLUSH_EVERY
        sending = true
        try {
            while (lines.isNotEmpty()) {
                val batch = lines.take(BATCH_MOST)
                // Taken back meanwhile, this is cancelled here: nothing more goes.
                val answer = post("$host/batch/", body(key, batch))
                val r = reply(answer?.first, answer?.second ?: 0.0)
                if (r is Reply.Again) return backoff(++fails, Random.nextDouble(5.0), r.after)
                fails = 0
                lines = lines - batch.toSet()
                save()
            }
        } finally {
            sending = false
        }
        return FLUSH_EVERY
    }

    companion object {
        /** The app's, for each project's own events; null in a test that sets none. */
        var shared: Usage? = null

        /** The most events kept waiting (the oldest go) and in one request; how long events wait to go
         *  together; a failed send's first wait and its longest (seconds). */
        internal const val QUEUE_MOST = 500
        internal const val BATCH_MOST = 100
        internal const val FLUSH_EVERY = 10.0
        private const val BACKOFF_FIRST = 15.0
        private const val BACKOFF_MOST = 1800.0

        private val stamp = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'").withZone(ZoneOffset.UTC)

        /** Whether [host] is a listener on this device's own loopback: all a debug build may send to. */
        fun local(host: String): Boolean = host.startsWith("http://127.0.0.1:") || host.startsWith("http://localhost:")

        internal fun place(p: Provider): Place = if (p == Provider.Tailscale) Place.Tailscale else Place.Ssh

        /** An enum's value as it is sent: turn_end. */
        internal fun wire(e: Enum<*>): String = e.name.replace(Regex("(?<!^)([A-Z])"), "_$1").lowercase()

        /** The properties that are set. Their types are the ones Props has. */
        private fun fields(vararg all: Pair<String, Any?>): Map<String, JsonElement> = all.mapNotNull { (k, v) ->
            when (v) {
                is Token -> k to JsonPrimitive(v.text)
                is Enum<*> -> k to JsonPrimitive(wire(v))
                is Boolean -> k to JsonPrimitive(v)
                is Number -> k to JsonPrimitive(v)
                else -> null
            }
        }.toMap()

        internal fun body(key: String, lines: List<String>): String = "{\"api_key\":${jsonString(key)},\"batch\":[${lines.joinToString(",")}]}"

        /** 2xx is kept; no answer, 404, 408, 429 and 5xx are tried again; any other 4xx never will be kept. */
        internal fun reply(status: Int?, after: Double): Reply = when {
            status == null -> Reply.Again(0.0)
            status in 200..299 -> Reply.Gone
            status in 400..499 && status !in listOf(404, 408, 429) -> Reply.Gone
            else -> Reply.Again(after)
        }

        /** The wait after the [fails]th failure in a row: doubling up to BACKOFF_MOST, with [jitter], and
         *  never less than the server asked for (a day at most). */
        internal fun backoff(fails: Int, jitter: Double, after: Double): Double =
            max(min(BACKOFF_FIRST * 2.0.pow(min(fails, 20) - 1), BACKOFF_MOST) + jitter, min(after, 86400.0))

        private suspend fun http(url: String, body: String): Pair<Int, Double>? = withContext(Dispatchers.IO) {
            runCatching {
                val c = URI(url).toURL().openConnection() as HttpURLConnection
                try {
                    c.requestMethod = "POST"
                    c.connectTimeout = 10_000
                    c.readTimeout = 20_000
                    c.doOutput = true
                    c.setRequestProperty("Content-Type", "application/json")
                    c.setRequestProperty("User-Agent", "Final")
                    c.outputStream.use { it.write(body.toByteArray()) }
                    c.responseCode to (c.getHeaderField("Retry-After")?.toDoubleOrNull() ?: 0.0)
                } finally {
                    c.disconnect()
                }
            }.getOrNull()
        }

        /** The kind of a failure from its words, which are never sent themselves (usage/usage.blood's failure_of). */
        internal fun failure(words: String): Failure {
            val w = words.lowercase()
            fun any(vararg xs: String) = xs.any { it in w }
            return when {
                any("rate limit", "rate_limit", "429", "usage limit", "quota") -> Failure.RateLimited
                any("overloaded", "529", "503", "capacity") -> Failure.Overloaded
                any("prompt is too long", "context window", "context length", "too many tokens", "maximum context") -> Failure.ContextFull
                any("log in", "login", "sign in", "signed out", "unauthorized", "401", "authentication", "api key", "credential") -> Failure.SignedOut
                any("command not found", "not installed", "no such file", "is missing") -> Failure.AgentMissing
                any("session", "resume") -> Failure.SessionLost
                any("timed out", "timeout") -> Failure.Timeout
                any("network", "connection", "econn", "dns", "unreachable", "ssh") -> Failure.Network
                any("refus", "denied", "forbidden", "403", "policy") -> Failure.Refused
                else -> Failure.Other
            }
        }
    }
}

/** A turn of a chat this phone sent to: whether one of its messages began it (else one of them waits for
 *  the next), whether the server echoed it (until then what is heard
 *  of the chat, its log coming in, is of before), how many of its messages wait, and what the chat's meter and transcript said as it began,
 *  for the install that was sharing then. [after] is the transcript's last item then; null once a new link
 *  replayed it, its ids with it. */
internal data class Turn(val mine: Boolean, val heard: Boolean, val queued: Int, val meter: Meter, val after: Int?, val install: String, val at: Instant = Instant.now())

// What a project records: the demo's, and one with no agreement, nothing.

private val Project.tracks: Boolean get() = usage?.on == true && offline == null && machine.canned == null

/** What every event about a chat says of it (App.chat_props). */
private fun Project.props(c: Chat): Usage.Props {
    val known = models + startingModels
    return Usage.Props(
        agent = Usage.AgentKind.valueOf(c.agent.name), model = Token.model(c.pick, known.map { it.series }), modelRan = Token.ran(c.model),
        level = Token.level(c.pick, known.flatMap { it.levels }), place = Usage.place(machine.provider), bot = c.isBot, kid = c.parent.isNotEmpty(),
    )
}

internal fun Project.track(name: Usage.Name, props: Usage.Props = Usage.Props()) { if (tracks) usage?.record(name, props) }

/** An event about chat [c] with the chat props. */
internal fun Project.trackChat(name: Usage.Name, c: Chat) = track(name, props(c))

/** This link's every chat came whole. */
internal fun Project.trackLink() { if (tracks) track(Usage.Name.MachineLink, Usage.Props(place = Usage.place(machine.provider), machines = Kept.machines.size)) }

/** Chat [id] came on screen: a new chat or bot the first time, else one opened. */
internal fun Project.opened(id: String) {
    val c = chat(id)
    if (isNew(id) && c?.blank != false) {
        if (begun.add(id)) track(if (c?.isBot == true) Usage.Name.BotNew else Usage.Name.ChatNew)
    } else track(Usage.Name.ChatOpen, Usage.Props(place = Usage.place(machine.provider), bot = c?.isBot ?: false, archived = c?.archived ?: false))
}

/** Chat [id] is one already said, moved to this folder before its first message. */
fun Project.moved(id: String) { begun.add(id) }

/** A model picked for a chat not started yet, which only the app holds. */
fun Project.picked(pick: String, id: String) = trackChat(Usage.Name.ModelPick, (chat(id) ?: Chat(id, path)).copy(pick = pick))

/** Choice [index] of [count] was taken, for question [question] of those a reply asked. */
fun Project.answered(index: Int, count: Int, question: Int) = track(Usage.Name.AnswerPick, Usage.Props(index = index, count = count, question = question))

/** A message goes in chat [c], as it was before. */
internal fun Project.sent(c: Chat, images: Int) {
    if (!tracks) return
    track(Usage.Name.MessageSend, props(c).copy(first = c.blank, queued = c.busy, images = images))
    if (c.blank && c.isBot) track(Usage.Name.BotCreate, props(c).copy(folders = c.places.size))
    if (c.busy) {
        val t = turns[c.id] ?: Turn(false, true, 0, c.meter, null, usage?.id ?: "")
        turns[c.id] = t.copy(queued = t.queued + 1)
    } else begin(c, false, 0)
}

private fun Project.begin(c: Chat, heard: Boolean, queued: Int) { turns[c.id] = Turn(true, heard, queued, c.meter, c.items.lastOrNull()?.id ?: -1, usage?.id ?: "") }

/** Chat [c] changed: a turn this phone began in it that has ended is recorded, by the link it was sent on
 *  alone, so once; a message of its that waited begins the next. */
internal fun Project.ended(c: Chat) {
    val t = turns[c.id] ?: return
    if (!t.heard || c.busy && c.meter.turns <= t.meter.turns) return
    turns.remove(c.id)
    if (t.mine && t.install == usage?.id) track(Usage.Name.TurnEnd, took(c, t))
    if (c.busy && t.queued > 0) begin(c, true, t.queued - 1)
}

/** What a turn took, by the meter since it began. */
private fun Project.took(c: Chat, t: Turn): Usage.Props {
    val end = c.endMark
    val m = c.meter
    val ms = m.ms - t.meter.ms
    return props(c).copy(
        outcome = if (end == "error") Usage.Outcome.Failed else if (end == "stopped") Usage.Outcome.Stopped else Usage.Outcome.Ok,
        failure = if (end != "error") null else Usage.failure(if (c.whole) c.items.last().let { it.text + " " + it.detail } else c.endedAs),
        tokens = max(0, m.tokens - t.meter.tokens),
        cachedTokens = max(0, m.cached - t.meter.cached),
        costUsd = if (m.priced) round(max(0.0, m.cost - t.meter.cost) * 1e8) / 1e8 else null,
        contextTokens = m.context,
        contextWindow = if (m.window > 0) m.window else null,
        durationMs = if (ms > 0) ms else max(0, Instant.now().toEpochMilli() - t.at.toEpochMilli()),
        tools = if (c.whole && t.after != null) c.items.count { it.kind == Kind.Tool && it.id > t.after } else null,
        asks = end.isEmpty() && c.asksAs.isNotEmpty(),
    )
}

/** The transcript of chat [id] (every one for null) is replayed: its items' ids are new. */
internal fun Project.replayed(id: String?) { for (k in turns.keys.toList()) if (id == null || k == id) turns[k] = turns.getValue(k).copy(after = null) }

/** The server has the message that began chat [id]'s turn. */
internal fun Project.heard(id: String) { turns[id]?.let { turns[id] = it.copy(heard = true) } }

/** After a replay: the turns that ended while the link was down, but those of chats in [waiting], whose
 *  message is still on its way. */
internal fun Project.caughtUp(waiting: Set<String>) {
    for (id in turns.keys - waiting) {
        heard(id)
        val c = chat(id)
        if (c != null) ended(c) else turns.remove(id)
    }
}
