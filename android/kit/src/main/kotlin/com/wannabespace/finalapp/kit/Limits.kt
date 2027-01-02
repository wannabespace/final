package com.wannabespace.finalapp.kit

import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

// Limits (server/agents/limits.blood and the Mac's models/limits.blood; the twin of FinalKit's Limits.swift): why a
// turn stopped, read from the CLI's own words and codes; a chat held at its limit until it resets,
// which its server resumes by its clock; and what each CLI says is left of its limits on a machine
// ("limits" lines).

/** Why a turn stopped (Stop): a usage limit, a throttle, no credit, a spend cap, an overload, a
 *  sign-out, a full context, or anything else. Only a limit and a throttle wait and go on by themselves. */
enum class Stop(val word: String) {
    None(""), Limit("limit"), Throttle("throttle"), Credit("credit"), Spend("spend"), Overload("overload"), Auth("auth"), Full("full"), Foreign("foreign"), Cut("cut"), Other("other");

    val waits: Boolean get() = this == Limit || this == Throttle

    companion object {
        fun of(word: String): Stop = entries.firstOrNull { it.word == word } ?: Other
    }
}

/** The command it runs as (Agent.command). */
val Agent.command: String get() = if (this == Agent.Antigravity) "agy" else name.lowercase()

/** Who makes its models, as a throttle or an overload names them (Agent.maker). */
val Agent.maker: String get() = when (this) {
    Agent.Claude -> "Anthropic"
    Agent.Codex -> "OpenAI"
    Agent.Antigravity -> "Google"
    Agent.Grok -> "xAI"
}

/** What the makers' APIs say of a request larger than their model's window (FULL_WORDS). */
private val FULL_WORDS = arrayOf("prompt is too long", "input is too long", "exceeds the context window", "exceed context limit", "maximum context length", "context_length_exceeded", "maximum prompt length", "exceeds the maximum number of tokens", "ran out of room in the model's context window")

/** What says that a session made under another sign-in is not taken up (FOREIGN_WORDS). */
private val FOREIGN_WORDS = arrayOf("encrypted content", "encrypted_content", "history is incompatible with the current model", "signed in to a different account")

private fun String.holdsAny(vararg parts: String) = parts.any { contains(it) }

/** Why a turn of agent [a] failed (stop_of): from what it said, its HTTP status (0 for none) and its
 *  own code (Claude Code's assistant error, "rejected" for a rate limit event that refused the turn,
 *  Codex's codexErrorInfo, an ACP error's number). */
fun stopOf(a: Agent, detail: String, status: Int, code: String): Stop {
    val w = detail.lowercase()
    if (code == "contextWindowExceeded" || w.holdsAny(*FULL_WORDS)) return Stop.Full
    if (w.holdsAny(*FOREIGN_WORDS)) return Stop.Foreign
    if (a == Agent.Codex && code.isNotEmpty()) {
        if (code == "usageLimitExceeded") return if (w.contains("spend cap")) Stop.Spend else if (!w.contains("hit your usage limit") && w.holdsAny("quota exceeded", "billing", "credit")) Stop.Credit else Stop.Limit
        if (code == "rateLimitExceeded") return Stop.Throttle
        if (code == "responseTooManyFailedAttempts") return if (status == 429) Stop.Throttle else if (status >= 500) Stop.Overload else Stop.Other
        if (code.endsWith("SpendLimitExceeded") || code == "sessionBudgetExceeded") return Stop.Spend
        if (code == "serverOverloaded" || code == "internalServerError") return Stop.Overload
        if (code == "unauthorized") return Stop.Auth
    }
    if (w.holdsAny("temporarily limiting requests", "not your usage limit")) return Stop.Throttle
    if (w.holdsAny("capacity_exhausted", "capacity exhausted", "at capacity")) return Stop.Overload
    if (w.holdsAny("credit limit", "spend cap", "limit is set to \$0")) return Stop.Spend
    if (code == "rejected" || code == "-32003" || (w.contains("hit your") && w.contains("limit")) || w.holdsAny("usage limit reached", "resource_exhausted", "quota reached", "out of extra usage")) {
        return if (w.holdsAny("spend limit", "usage credits")) Stop.Spend else Stop.Limit
    }
    if (code == "billing_error" || w.holdsAny("credit balance is too low", "quota exceeded", "insufficient_quota", "out of credit")) return Stop.Credit
    if (w.holdsAny("spend limit", "usage credits", "budget")) return Stop.Spend
    if (status == 529 || code == "overloaded" || w.holdsAny("overloaded", "high load")) return Stop.Overload
    if (code == "authentication_failed" || status == 401 || w.holdsAny("failed to authenticate", "not logged in", "please run /login", "invalid authentication")) return Stop.Auth
    if (status == 429 || code == "rate_limit" || w.holdsAny("rate limit", "too many requests", "429")) return Stop.Throttle
    if (w.holdsAny("usage limit", "quota")) return Stop.Limit
    return Stop.Other
}

/** Which limit a turn hit, as its head names it (limit_kind). */
fun limitKind(kind: String, detail: String): String {
    val k = kind.lowercase()
    if (k == "five_hour" || k == "session") return "session"
    if (k == "seven_day" || k == "weekly") return "weekly"
    for (f in FAMILIES) if (k == f.lowercase() || k == "seven_day_${f.lowercase()}") return f
    val w = detail.lowercase()
    if (w.contains("session limit")) return "session"
    if (w.contains("weekly limit")) return "weekly"
    for (f in FAMILIES) if (w.contains("${f.lowercase()} limit")) return f
    // "You've hit your usage limit for <model>. Switch to another model now, …"
    val model = detail.substringAfter("usage limit for ", "").let { if (". " in it) it.substringBefore(". ").trim() else "" }
    if (model.isNotEmpty() && model.length <= 40) return model
    if (kind.isNotEmpty() && k != "overage" && !k.contains("_")) return kind
    return "usage"
}

/** What a turn that failed with [stop] says first (stop_head); "" keeps its own words. */
fun stopHead(a: Agent, stop: Stop, kind: String): String = when (stop) {
    Stop.Limit -> "${a.title}'s $kind limit is reached."
    Stop.Throttle -> "${a.maker} is limiting requests for now."
    Stop.Credit -> "The API key's account is out of credit."
    Stop.Spend -> "A spend limit on the account is reached."
    Stop.Overload -> "${a.maker}'s servers are overloaded right now."
    Stop.Full -> "The context is full."
    Stop.Foreign -> "${a.title} cannot go on with this session."
    else -> ""
}

/** A chat held at its limit (Hold): when it goes on (ns since 1970), which limit, whether its reset
 *  is known (else it tries again after a wait), and since when it waits. */
data class Hold(val until: Long, val kind: String = "", val known: Boolean = false, val since: Long = 0) {
    val instant: Instant get() = Instant.ofEpochSecond(until / 1_000_000_000, until % 1_000_000_000)
}

/** One window of a CLI's limits as it reported it (Window): its name, how much is used (0 to 100, -1
 *  unknown), when it resets (ns, 0 unknown), and whether it refuses turns now. */
data class LimitWindow(val name: String, val used: Int = -1, val resets: Long = 0, val out: Boolean = false) {
    /** Its name as people say it (window_name). */
    val title: String get() = windowName(name)
}

/** A window's name as people say it (window_name): "Session", "Week", "Opus week". */
fun windowName(name: String): String = when (name) {
    "five_hour" -> "Session"
    "seven_day" -> "Week"
    "seven_day_opus" -> "Opus week"
    "seven_day_sonnet" -> "Sonnet week"
    "" -> "Limit"
    else -> if (name.startsWith("seven_day_")) "${windowName(name.removePrefix("seven_day_"))} week"
        else minutesName(name) ?: name.replace('_', ' ').replaceFirstChar { it.uppercase() }
}

/** Codex's windows of any other length, named in minutes: "43200m" is its plans' of a month. */
private fun minutesName(name: String): String? {
    val n = if (name.endsWith("m")) name.dropLast(1).toIntOrNull() ?: 0 else 0
    if (n <= 0) return null
    val (k, unit) = if (n % 1440 == 0) n / 1440 to "day" else if (n % 60 == 0) n / 60 to "hour" else n to "minute"
    return if (k == 1) unit.replaceFirstChar { it.uppercase() } else "$k ${unit}s"
}

/** What a machine knows of one CLI's limits (Limits), as a "limits" line says it. */
data class Limits(val agent: Agent, val via: String = "", val windows: List<LimitWindow> = emptyList(), val asOf: Long = 0, val why: String = "") {
    /** Its tightest window still applying at [now] (ns): one refusing turns first, then the most used. */
    fun tightest(now: Long): LimitWindow? =
        windows.filter { (it.used >= 0 || it.out) && (it.resets == 0L || it.resets > now) }.maxByOrNull { if (it.out) 1000 else it.used }

    /** How much is left for a model (Limits.left_for), 0 to 100, -1 not known: another family's limit does not count. */
    fun leftFor(model: String, now: Long): Int = windows.filter { w ->
        val f = FAMILIES.firstOrNull { w.name.contains(it, ignoreCase = true) }
        (w.used >= 0 || w.out) && (w.resets == 0L || w.resets > now) && (f == null || model.isBlank() || model.contains(f, ignoreCase = true))
    }.maxOfOrNull { if (it.out) 100 else it.used }?.let { maxOf(100 - it, 0) } ?: -1

    companion object {
        /** The parts of a "limits" line (read_limits), or none for one that does not read. */
        fun of(p: List<String>): Limits? {
            if (p.size < 6) return null
            val a = Agent.entries.firstOrNull { it.command == p[0] } ?: return null
            val windows = mutableListOf<LimitWindow>()
            var i = 6
            while (i + 4 <= p.size) {
                windows.add(LimitWindow(p[i], p[i + 1].toIntOrNull() ?: -1, p[i + 2].toLongOrNull() ?: 0, p[i + 3] == "out"))
                i += 4
            }
            return Limits(a, p[1], windows, p[3].toLongOrNull() ?: 0, p[4])
        }
    }
}

/** Why nothing is known of agent [a]'s limits, as the Mac says it (unknown_left). */
fun unknownLeft(a: Agent, why: String): String = when (why) {
    "key" -> "Left: unknown. ${a.maker} does not tell an API key's balance or limits."
    "signedout" -> "Left: unknown while ${a.title} is signed out."
    "plan" -> "Left: unknown. ${a.title} tells it only for a subscription's sign-in."
    "unread" -> "Left: unknown. ${a.title} could not read it just now."
    "failed" -> "Left: unknown. ${a.title}'s usage command did not answer."
    else -> if (a == Agent.Codex) "Left: not heard yet. Codex says it after each turn." else "Left: not read yet."
}

internal fun instantOf(ns: Long): Instant = Instant.ofEpochSecond(ns / 1_000_000_000, ns % 1_000_000_000)

/** When a limit resets, short ([atShort]), "" when that is not known. */
private fun resetShort(ns: Long, now: Long, zone: ZoneId): String = if (ns <= 0) "" else atShort(instantOf(ns), instantOf(now), zone)

/** What a model sheet's section says of agent [a]'s limits (App.head_left): "38% left · 15:45", "Limit
 *  reached · 15:45"; one family's alone by its name; a reading over an hour old by its time; "" when nothing is known. */
fun headLeft(l: Limits?, now: Long, zone: ZoneId = ZoneId.systemDefault()): String {
    val w = l?.tightest(now) ?: return ""
    val back = resetShort(w.resets, now, zone)
    val tail = if (back.isEmpty()) "" else " · $back"
    if (w.out || w.used >= 100) return (if (w.name.startsWith("seven_day_")) "${windowName(w.name.removePrefix("seven_day_"))} limit" else "Limit") + " reached$tail"
    return "${100 - w.used}% left" + if (l.asOf > 0 && now - l.asOf > 3_600_000_000_000) " as of ${pastShort(l.asOf, zone)}" else tail
}

/** What the context sheet says of agent [a]'s limits (App.limit_lines), a name and its words: each window known, the
 *  tightest first, three at most, and when they were read once that is ten minutes ago; or one sentence, with no
 *  name, of why nothing is known. */
fun limitLines(a: Agent, l: Limits?, now: Long, zone: ZoneId = ZoneId.systemDefault()): List<Pair<String, String>> {
    val live = l?.windows.orEmpty().filter { (it.used >= 0 || it.out) && (it.resets == 0L || it.resets > now) }.sortedByDescending { if (it.out) 1000 else it.used }
    if (l == null || live.isEmpty()) return listOf("" to unknownLeft(a, l?.why ?: ""))
    val out = live.take(3).map { w ->
        val back = resetShort(w.resets, now, zone)
        w.title to if (w.out || w.used >= 100) "Limit reached" + (if (back.isEmpty()) "" else " · back ${if (back.startsWith("in ")) "" else "at "}$back")
            else "${100 - w.used}% left" + if (back.isEmpty()) "" else " · resets $back"
    }
    return if (l.asOf > 0 && now - l.asOf > 600_000_000_000) out + ("" to "As of ${pastShort(l.asOf, zone)}.") else out
}

/** A moment past, short: "14:02". */
internal fun pastShort(ns: Long, zone: ZoneId): String = instantOf(ns).let { atShort(it, it.minusSeconds(7200), zone) }

/** When a held chat goes on, short (App.at_short): "in 12 min" within the hour, else "15:45" today,
 *  else "Dec 28 at 09:00", on the phone's clock. */
fun atShort(at: Instant, now: Instant, zone: ZoneId = ZoneId.systemDefault()): String {
    val left = Duration.between(now, at).toMillis()
    if (left < 3_600_000) return "in ${maxOf(((left + 59_999) / 60_000).toInt(), 1)} min"
    val day = at.atZone(zone).toLocalDate() == now.atZone(zone).toLocalDate()
    val f = DateTimeFormatter.ofPattern(if (day) "HH:mm" else "MMM d 'at' HH:mm", Locale.US).withZone(zone)
    return f.format(at)
}

/** What a held chat's row says (App.held_words): "Waiting for the limit · back at 15:45", or with no
 *  reset known "… · trying again at 14:20"; null while it is not held. */
fun Chat.heldWords(now: Instant, zone: ZoneId = ZoneId.systemDefault()): String? {
    val h = hold ?: return null
    val whenAt = atShort(h.instant, now, zone)
    val at = if (whenAt.startsWith("in ")) whenAt else "at $whenAt"
    return "Waiting for the limit · ${if (h.known) "back" else "trying again"} $at"
}
