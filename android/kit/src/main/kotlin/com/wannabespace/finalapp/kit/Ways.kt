package com.wannabespace.finalapp.kit

import java.time.Instant
import java.time.ZoneId

// The ways on from a limit (models/limits.blood's ways_among and server/bots/limited_subagents.blood; the twin of
// FinalKit's Ways.swift): another sign-in, another model or another CLI, none of them taken but by the person's press;
// and subagents that wait together.

/** A sign-in of CLI [agent] on a machine (Account): "" is the CLI's own. */
data class Account(val id: String, val name: String, val agent: Agent = Agent.Claude) {
    val title: String get() = name.ifEmpty { if (id.isEmpty()) "${agent.title}'s own" else "Account $id" }

    companion object {
        /** The sign-ins an "accounts" line's parts say (read_accounts). */
        fun list(p: List<String>): List<Account> = p.chunked(3).filter { it.size == 3 }.mapNotNull { x -> Agent.entries.firstOrNull { it.command == x[0] }?.let { Account(x[1], x[2], it) } }
    }
}

/** How a way on goes, as a "ways" line has it. */
enum class How(val word: String) { Go("try"), Stop("stop"), As("as"), On("on") }

/** A way on (GoOn): [how] and [what] as a "ways" line has them, and what its button says. */
data class GoOn(val how: How, val what: String, val label: String, val agent: Agent)

/** Subagents that wait for one limit, and their words (KidsWait). */
class KidsWait(val kids: List<Chat>, val words: String)

/** Claude's families that have a limit of their own (FAMILIES). */
internal val FAMILIES = listOf("Opus", "Sonnet", "Haiku", "Fable")

/** Another model of CLI [a] in [list], when the limit named [kind] is one model's or family's alone (other_of). */
fun otherOf(list: List<Model>, a: Agent, kind: String): Model? {
    val k = kind.lowercase()
    val alone = if (a == Agent.Claude) FAMILIES.any { it.lowercase() == k } else a == Agent.Codex && list.any { it.series == "codex:$k" || it.name.lowercase() == k }
    if (!alone) return null
    val first = if (k == "opus") "sonnet" else "opus"
    val mine = list.filter { it.agent == a && !it.older && it.series.isNotEmpty() && k !in "${it.series} ${it.name}".lowercase() }
    return mine.firstOrNull { first in it.series } ?: mine.firstOrNull()
}

/** Whether it refuses turns at [now] (Limits.state "out"). */
internal fun Limits.out(now: Long): Boolean = tightest(now)?.let { it.out || it.used >= 100 } ?: false

/** The error it ended on that another model, CLI or sign-in may go past (Chat.stuck). */
val Chat.stuck: Int?
    get() = limitItem ?: items.lastIndex.takeIf { it >= 0 && items[it].kind == Kind.Error && items[it].stop in listOf("credit", "spend", "overload", "other") }

private fun Instant.ns(): Long = epochSecond * 1_000_000_000 + nano

/** Whether agent [a] is known not to run on this machine (App.cannot_run). */
internal fun Project.cannotRun(a: Agent): Boolean {
    if (agentStates.getOrNull(a.ordinal) in listOf("missing", "signedout")) return true
    val last = chats.filter { it.count > 0 && it.agent == a }.maxByOrNull { it.active ?: Instant.MIN }?.items?.lastOrNull() ?: return false
    return last.kind == Kind.Error && signedOut(last.detail + " " + last.text)
}

/**
 * Whether it is a subagent on another machine than this server's (`Chat.far`): the sign-ins here are none of its,
 * and it moves to no other CLI.
 */
val Chat.far: Boolean get() = "://" in cwd

/** The ways chat [c], stopped at a limit or for a cause another CLI may not have, can go on now (ways_among). */
fun Project.waysOn(c: Chat, now: Instant = Instant.now()): List<GoOn> {
    val at = now.ns()
    val own = c.agent
    val k = c.stuck
    val kind = if (k != null) limitKind("", c.items[k].text).let { if (it == "usage") limitKind("", c.items[k].detail) else it } else c.hold?.kind ?: return emptyList()
    val out = mutableListOf<GoOn>()
    // A CLI's own with no address is signed out, or an API key's, which is no sign-in to go on as.
    if (!c.far) accountsFor(own).filter { it.id != c.account && !(it.id.isEmpty() && (it.name.isEmpty() || own.command in keys)) }
        .map { it to (limitsOf(own, it.id)?.leftFor("${c.pick} ${c.model}", at) ?: -1) }.filter { it.second != 0 }
        .maxByOrNull { it.second }?.first?.let { out += GoOn(How.As, it.id, "Continue as ${it.title}", own) }
    otherOf(models, own, kind)?.let { out += GoOn(How.On, it.series, "Continue on ${it.name}", own) }
    if (c.far) return out
    return out + Agent.entries.mapNotNull { a ->
        if (a == own || cannotRun(a) || spentUntil(a, at) != null) return@mapNotNull null
        models.firstOrNull { it.agent == a && !it.older }?.let { GoOn(How.On, it.series, "Continue on ${a.title}" + if (a.command in keys && accountsFor(a).isEmpty()) " with its API key" else "", a) }
    }.take(2)
}

/** Until when every sign-in of CLI [a] is at its limit (0 not known), null while one is not (spent_until). */
private fun Project.spentUntil(a: Agent, at: Long): Long? {
    val vias = accounts.filter { it.agent == a && !(it.id.isEmpty() && it.name.isEmpty()) }.map { it.id }.ifEmpty { listOf("") }
    val out = vias.mapNotNull { via -> limitsOf(a, via)?.takeIf { it.out(at) }?.let { it.tightest(at)?.resets ?: 0L } }
    return if (out.size < vias.size) null else out.filter { it > 0 }.minOrNull() ?: 0L
}

/** The sign-ins of CLI [a] to choose from, one an address; none where there is only one (App.accounts_for). */
fun Project.accountsFor(a: Agent): List<Account> {
    val seen = mutableSetOf<String>()
    val list = accounts.filter { x -> x.agent == a && x.name.trim().lowercase().let { it.isEmpty() || seen.add(it) } }
    return if (list.size < 2) emptyList() else list
}

/** The sign-in the next chat of CLI [a] takes (App.account_next): the one picked here last, else that of its chat last
 *  active; while that one is at its limit, the one of the others with most left, never the API key's. */
fun Project.nextAccount(a: Agent, now: Instant = Instant.now()): String {
    val list = accountsFor(a)
    val at = now.ns()
    val last = chats.filter { it.agent == a && !it.blank && !it.far }.maxByOrNull { it.active ?: Instant.MIN }
    val mine = (picked[a] ?: last?.account ?: "").takeIf { id -> list.any { it.id == id } } ?: ""
    fun left(id: String): Int = limitsOf(a, id)?.tightest(at)?.let { if (it.out) 0 else maxOf(100 - it.used, 0) } ?: -1
    if (left(mine) != 0) return mine
    return list.filter { it.name.isNotEmpty() && left(it.id) != 0 && !(it.id.isEmpty() && a.command in keys) }.maxByOrNull { left(it.id) }?.id ?: mine
}

/** The sign-in chat [id] runs on for CLI [a] (App.via_here): a started one's own, else the one its next chat takes. */
fun Project.accountOf(id: String, a: Agent): String {
    val c = chat(id)
    if (c == null || c.blank || c.agent != a) return nextAccount(a)
    return if (accountsFor(a).any { it.id == c.account }) c.account else ""
}

/** Puts new chats of CLI [a] on its sign-in [who], and chat [id] when it is a started one of that CLI, from its next
 *  message, its session going on (App.use_account). */
fun Project.useAccount(id: String, a: Agent, who: String) {
    picked = picked + (a to who)
    val i = chats.indexOfFirst { it.id == id }
    val c = chats.getOrNull(i) ?: return
    if (c.blank || c.agent != a || c.account == who) return
    change(i) { account = who }
    say(records("account\t$id\t${c.cwd}", listOf(who)))
}

/** What the machine knows of sign-in [via] of CLI [a]'s limits (App.limits_of). */
fun Project.limitsOf(a: Agent, via: String): Limits? = limits.firstOrNull { it.agent == a && it.via == via }

/** Why no other CLI is among them (App.no_ways): "Codex is at its limit until 16:00, Grok is signed out." */
fun Project.noWays(c: Chat, now: Instant = Instant.now(), zone: ZoneId = ZoneId.systemDefault()): String {
    if (c.far) return ""
    val at = now.ns()
    val said = Agent.entries.mapNotNull { a ->
        if (a == c.agent) return@mapNotNull null
        if (agentStates.getOrNull(a.ordinal) == "missing") return@mapNotNull "${a.title} is not installed"
        if (cannotRun(a)) return@mapNotNull "${a.title} is signed out"
        val resets = spentUntil(a, at)
            ?: return@mapNotNull if (models.any { it.agent == a && !it.older }) null else "${a.title} has not told its models"
        if (resets == 0L) return@mapNotNull "${a.title} is at its limit"
        val back = atShort(instantOf(resets), now, zone)
        "${a.title} is at its limit ${if (back.startsWith("in ")) "for ${back.drop(3)} more" else "until $back"}"
    }
    return if (said.isEmpty()) "" else said.joinToString(", ") + "."
}

/** The subagents of chat [id] that wait for a limit, those of one CLI's sign-in together (App.kids_waiting). */
fun Project.kidsWaiting(id: String, now: Instant = Instant.now(), zone: ZoneId = ZoneId.systemDefault()): List<KidsWait> {
    val groups = chats.filter { it.parent == id && !it.archived && it.hold != null }.groupBy { Triple(it.agent, it.account, Remote.of(it.cwd)?.host) }.values
    return groups.map { kids ->
        // The first to go on says when.
        val first = kids.minBy { it.hold?.until ?: 0L }
        val back = first.heldWords(now, zone).orEmpty().substringAfterLast(" · ")
        KidsWait(kids, "${kids.size} ${if (kids.size == 1) "waits" else "wait"} for ${if (groups.size == 1) "the" else "${first.agent.title}'s"} limit · $back")
    }
}

/** The waiting subagents that notice [it] of chat [id] shows the line of: each limit's in the newest notice that has one. */
fun Project.kidsWaiting(id: String, it: Item, now: Instant): List<KidsWait> {
    val items = chat(id)?.items ?: return emptyList()
    val at = items.indexOfFirst { x -> x.id == it.id }
    if (at < 0) return emptyList()
    val mine = it.callID.split(' ').toSet()
    val later = items.drop(at + 1).filter { x -> x.kind == Kind.Notice && x.detail == "spawn" }.flatMap { x -> x.callID.split(' ') }.toSet()
    return kidsWaiting(id, now).filter { g -> g.kids.any { k -> k.id in mine } && g.kids.none { k -> k.id in later } }
}

/** Whether way [w] of chat [c] is a new chat on another CLI, which the person's draft goes to: not for an agent, which
 *  moves itself, nor for a subagent, which its server moves. */
fun Project.opensNew(c: Chat, w: GoOn): Boolean = w.how == How.On && w.agent != c.agent && !c.isBot && chat(c.parent) == null

/** Takes way [how] for [chats], stopped at one limit, all at once: one line ("ways"). */
fun Project.go(chats: List<Chat>, how: How, what: String = "") {
    if (state != LinkState.Joined || chats.isEmpty()) return
    say("ways\t${chats[0].id}\t${how.word}\t${chats.joinToString(" ") { it.id }}\t$what")
}

/** The person goes on from chat [id] in another one: it waits no more. */
fun Project.leftLimit(id: String) { if (chat(id)?.hold != null) say("unhold\t$id\tswitched") }

/** The draft a new chat on another CLI starts with after this one stopped at a limit (App.limit_on): its last message,
 *  and where the work so far is when some was done. */
fun Chat.movedOn(draft: String): String {
    val text = draft.ifBlank { sentBack(1).orEmpty() }
    val turn = items.takeLastWhile { !it.opens && !it.compacts }
    if (turn.none { it.kind == Kind.Tool || it.kind == Kind.Thinking || (it.kind == Kind.Assistant && it.text.isNotBlank()) }) return text
    return "${if (text.isBlank()) "" else "$text\n\n"}The work so far is in ${chatsDir("~", cwd)}/$id.md."
}

/** What a limit's alert says is happening now (App.limit_now): while the chat waits, when it goes on by itself; once it
 *  went on, how. */
fun limitNow(c: Chat, it: Item, held: Boolean, now: Instant = Instant.now(), zone: ZoneId = ZoneId.systemDefault()): String {
    val h = c.hold
    if (held && h != null) {
        val back = atShort(h.instant, now, zone)
        return "${if (h.known) "Continues" else "Tries again"} by itself ${if (back.startsWith("in ")) back else "at $back"}."
    }
    val went = pastShort(it.went, zone)
    return when (it.waited) {
        "resumed" -> "Continued by itself at $went."
        "tried" -> "Tried again at $went."
        "stopped" -> "Stopped waiting at $went."
        "message" -> "Your message went on at $went."
        "switched" -> "Continued on another model at $went."
        else -> ""
    }
}
