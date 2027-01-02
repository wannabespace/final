package com.wannabespace.finalapp.kit

import java.time.Duration
import java.time.Instant

/** What an item of the transcript is (server/chats/chat.blood's Kind). Wake begins a turn the agent
 *  started on its own; its text is why. */
enum class Kind { User, Thinking, Assistant, Tool, Notice, Error, Wake, Carry }

/** One entry of the transcript. A tool keeps its description in [text], its command in [detail],
 *  its output in [output] and, until the call is whole, its streamed input in [input]; an error
 *  keeps its title in [text] and raw cause in [detail]. */
data class Item(
    val kind: Kind,
    val text: String = "",
    val detail: String = "",
    val callID: String = "",
    val done: Boolean = false,
    val images: List<String> = emptyList(),
    val output: String = "",
    /** The runs of [output] a terminal draws in colour or marks (termTinted). */
    val tints: List<Tint> = emptyList(),
    val failed: Boolean = false,
    val input: String = "",
    val ms: Long = 0,
    val exit: Int = 0,
    /** Window side: when a running tool call was first seen, for its live timer. */
    val started: Instant? = null,
    /** When the call was whole by the agent's clock (ms), from its line in the log: with its
     *  result's, how long it ran, the same every time the log is read. */
    val at: Long = 0,
    /** An error's stop (Stop's word, "" before the server read one) and the reset it said (ns); how
     *  its wait ended ("resumed", "tried", "stopped", "message", "switched") and when. */
    val stop: String = "",
    val until: Long = 0,
    val waited: String = "",
    val went: Long = 0,
    /** A stopped turn's notice: when the person stopped it (ns), 0 when they did not (Chat.pausedAt). */
    val `when`: Long = 0,
    /** A message sent while a turn ran or others waited ("queued"), which begins no turn of its log's. */
    val mid: Boolean = false,
    /** Where a message stands in its chat's log, and in the queue how it stands and whether it was asked for now. */
    val spot: Spot = Spot(),
    val lot: Lot = Lot.Waits,
    val now: Boolean = false,
    /** Position in its chat, stable for the life of the chat (items are only appended). */
    val id: Int = 0,
)

/** How a message in the queue stands (Lot in server/chats/chat.blood): it waits, Final's own; its CLI was given it and
 *  has not said it took it in; or the CLI went before it said so. */
enum class Lot { Waits, Given, Doubt }

/** Freehand's meter: context, tokens with the cached share, cost and working time. */
data class Meter(
    val turns: Int = 0,
    val context: Long = 0,
    val window: Long = 0,
    val tokens: Long = 0,
    val cached: Long = 0,
    val cost: Double = 0.0,
    val priced: Boolean = false,
    val ms: Long = 0,
    val base: Long = 0,
    val baseAt: Int = 0,
) {
    /** The meter as one line: only the context before the first turn ends, "" before that is known. */
    val line: String
        get() {
            if (turns == 0 || tokens == 0L) return if (context > 0) "context ${count(context)}" else ""
            if (context == 0L) return totals
            return "context " + count(context) + (if (window > 0) " / " + count(window) else "") + " · " + totals
        }

    /** This meter's totals with another's added: a bot's own turns and its agents', the total. */
    fun plus(m: Meter): Meter = copy(
        turns = turns + m.turns, tokens = tokens + m.tokens, cached = cached + m.cached,
        cost = cost + m.cost, priced = priced || m.priced, ms = ms + m.ms,
    )

    /** The totals alone, as a bot's board and meter say what its agents used. */
    val totals: String
        get() {
            if (tokens <= 0) return ""
            val said = mutableListOf("${count(tokens)} tokens (${cached * 100 / tokens}% cached)")
            if (priced) said += money(cost)
            said += duration(ms)
            return said.joinToString(" · ")
        }

    /** How full the context is: 0 under 80%, 1 from 80%, 2 from 95%. */
    val fill: Int
        get() {
            if (window <= 0) return 0
            val p = context * 100 / window
            return if (p >= 95) 2 else if (p >= 80) 1 else 0
        }

    val share: Double get() = if (window > 0) minOf(1.0, context.toDouble() / window) else 0.0
}

/** 999, 1.2K, 12.3K, 475K, 1M, 2.5M: a tenth only under a hundred and only when it is not 0. */
fun count(n: Long): String {
    fun short(whole: Long, tenth: Long, unit: String) = if (whole >= 100 || tenth == 0L) "$whole$unit" else "$whole.$tenth$unit"
    if (n >= 1_000_000) return short(n / 1_000_000, n % 1_000_000 / 100_000, "M")
    if (n >= 1000) return short(n / 1000, n % 1000 / 100, "K")
    return "$n"
}

/** [part] of [whole] in whole percent, "<1%" for a sliver (chat/meter_view.blood's share). */
fun share(part: Long, whole: Long): String {
    if (whole <= 0) return ""
    val p = part * 100 / whole
    return if (p == 0L && part > 0) "<1%" else "$p%"
}

/** $0.41, <$0.01 for a sliver. */
fun money(cost: Double): String {
    val cents = (cost * 100 + 0.5).toLong()
    if (cents == 0L && cost > 0) return "<\$0.01"
    return "\$${cents / 100}." + (cents % 100).toString().padStart(2, '0')
}

/** 9s, 2m 13s, 1h 5m. */
fun duration(ms: Long): String {
    val s = ms / 1000
    if (s >= 3600) return "${s / 3600}h ${s % 3600 / 60}m"
    if (s >= 60) return "${s / 60}m ${s % 60}s"
    return "${s}s"
}

/** How long ago, as the chat list says it: "now", "5m", "3h", "2d", "3w", "4mo", "1y". */
fun ago(then: Instant, now: Instant = Instant.now()): String {
    val s = maxOf(0L, Duration.between(then, now).seconds)
    val day = 86400
    return when {
        s < 60 -> "now"
        s < 3600 -> "${s / 60}m"
        s < day -> "${s / 3600}h"
        s < 7 * day -> "${s / day}d"
        s < 30 * day -> "${s / (7 * day)}w"
        s < 365 * day -> "${s / (30 * day)}mo"
        else -> "${s / (365 * day)}y"
    }
}

/** Bytes of a title shown in the chat list. */
const val TITLE_MAX = 120

/** [line] cut to fit the chat list. */
fun fitTitle(line: String): String = if (line.bytes <= TITLE_MAX) line else cutBytes(line, TITLE_MAX).trim() + "…"

/** [line] up to its first ": " or ". " when what comes before reads as a title on its own. */
fun firstClause(line: String): String =
    line.substring(0, listOf(": ", ". ").map { line.indexOf(it) }.filter { it >= 12 }.minOrNull() ?: line.length).trim()

/** A command's exit code and its output, without the notes Claude Code adds. */
fun toolOutput(raw: String): Pair<Int, String> {
    var text = raw
    var exit = 0
    if (text.startsWith("Exit code ")) {
        exit = text.substringBefore('\n').drop(10).trim().toIntOrNull() ?: 0
        text = text.substringAfter('\n', "")
    }
    val lines = text.trimEnd().split('\n')
    if (lines.last().startsWith("Shell cwd was reset to ")) text = lines.dropLast(1).joinToString("\n")
    return exit to text
}

private val assigns = Regex("^[\\p{L}_][\\p{L}\\p{N}_]*=")

/** A command as its line shows it: its first line with its "cd …&&" / "export …;" set-up cut. */
fun commandLabel(command: String): String {
    val lines = command.trim().split('\n')
    var line = lines[0].trim()
    while (line.startsWith("cd ") || line.startsWith("export ") || assigns.containsMatchIn(line)) {
        val amp = line.indexOf("&&").let { if (it < 0) line.length else it }
        val semi = line.indexOf(';').let { if (it < 0) line.length else it }
        val at = minOf(amp, semi)
        if (at >= line.length) break
        val rest = line.substring(at + if (at == amp) 2 else 1).trim()
        if (rest.isEmpty()) break
        line = rest
    }
    if ("<<" in line && lines.size > 2) return line.substringBefore("<<").trim().removeSuffix(" -").trim() + " script · ${lines.size - 2} lines"
    return line
}

/** What follows a project's folder in the folder holding the worktrees Final makes. */
const val WORKTREES = ".worktrees/"

private fun instant(ns: String): Instant? {
    val n = ns.toLongOrNull() ?: ns.toDoubleOrNull()?.toLong() ?: return null
    return if (n > 0) Instant.ofEpochSecond(n / 1_000_000_000, n % 1_000_000_000) else null
}

/** One chat as the window sees it: the server's log replayed (server/chats/chat.blood's Chat, window
 *  side). Its lists are never changed in place, so a [copy] is a chat of its own: Project changes a
 *  copy and puts it where the chat was, and a screen that holds one holds what it was. */
data class Chat(
    val id: String,
    var cwd: String,
    var items: List<Item> = emptyList(),
    var name: String = "",
    var model: String = "",
    var session: String = "",
    /** The main folder of the repository its folder is a worktree of, where the path does not say it (Chat.repo). */
    var repo: String = "",
    /** Where Final's own compaction of the chat stands (Chat.carry, server/chats/compaction.blood). */
    var carry: Carry = Carry.None,
    /** How long the running turn worked before Final cut it, in ms (Chat.before_ms). */
    var beforeMs: Long = 0,
    var meter: Meter = Meter(),
    /** The messages waiting, those given to the CLI first, then those asked for now (Chat.queue). */
    var queue: List<Item> = emptyList(),
    /** This device's: its messages that have not gone to the server yet (Unsent.kt). */
    var unsent: List<Item> = emptyList(),
    /** Those taken back out of it, which did arrive, and where the log's last message stands. */
    var gone: List<Item> = emptyList(),
    var spot: Spot = Spot(),
    /** Whether no turn runs: busy too while one that waits is about to start the next. */
    var rest: Boolean = true,
    var pick: String = "",
    /** The model of another agent picked for a bot, which its next turn moves to ("next" record), "" for none. */
    var next: String = "",
    var archived: Boolean = false,
    /** When it was last active, by the server's clock. */
    var active: Instant? = null,
    /** When its first message went: the first "at" record, or for a chat started here, its first echo. */
    var started: Instant? = null,
    var busy: Boolean = false,
    var waiting: Boolean = false,
    var stopping: Boolean = false,
    /** When the person asked to stop the running turn ("stop" record, ns), 0 while none did; and when its
     *  "list" record says they stopped the last one, for a chat not opened. */
    var halted: Long = 0,
    var pausedAs: Long = 0,
    /** This device's: when a turn of it was last seen to end. */
    var rested: Instant? = null,
    var worked: Boolean = false,
    var woke: String = "",
    var echo: Boolean = false,
    /** Window side: when the running turn was first seen. */
    var since: Instant? = null,
    /** A turn ended (a record took [busy] from true to false) and no window has read it since
     *  ("read"): the server's, so the phone and the Mac agree. */
    var unread: Boolean = false,
    /** A bot's name and the seed of its avatar ("bot" record), and for a chat a bot (or another
     *  chat) started, that chat's id ("parent" record). */
    var bot: String = "",
    var seed: ULong = 0uL,
    var parent: String = "",
    /** The chat this one was forked from, its title then and how it goes on from it ("origin"
     *  record: "transcript" or "session"), the twin of Chat.origin in server/chats/chat.blood. */
    var origin: String = "",
    /** The questions of its subagents it was told of since the person last wrote to it (Chat.kid_asks), and
     *  what those its transcript names ask and how each stands ("asks" lines). */
    var kidAsks: List<String> = emptyList(),
    var asks: List<KidAsk> = emptyList(),
    var originTitle: String = "",
    var originKind: String = "",
    /** A bot's schedules, as the server keeps them ("schedules" record). */
    var schedules: List<Schedule> = emptyList(),
    /** A bot's folders past its first, its [cwd], where its turns run ("folders" record). */
    var folders: List<String> = emptyList(),
    /** What a bot keeps in its folder: how many files and their bytes ("kept" record). */
    var keptFiles: Int = 0,
    var keptBytes: Long = 0,
    /** The machine it is on, as an address with no path (ssh://mini), "" until its link says: with
     *  [cwd], where it is from ([address]), as the Mac's rows carry it. */
    var machine: String = "",
    /** Whether [items] holds the whole transcript (server/chats/chat.blood's Chat.whole): a chat listed by
     *  its "list" record keeps only what its row needs until it is opened and its server sends its
     *  log, between "open" and "shown". */
    var whole: Boolean = true,
    /** How many turns of its log come before those it holds ("earlier", then "paged"). */
    var earlier: Int = 0,
    /** What its "list" record says of the transcript it does not hold: whether the person sent a
     *  message, how many items there are, how the last one ends and how the last turn ended. */
    var asked: Boolean = false,
    var size: Int = 0,
    var ends: String = "",
    var endedAs: String = "",
    /** The question its last turn ended asking the person, or "" (Chat.question, read by the server
     *  as the turn ends). */
    var asksAs: String = "",
    /** What a subagent does now, as its "list" record has it, and what it last wrote to another agent this turn. */
    var nowAs: String = "",
    var wrote: String = "",
    /** Held at its limit until it goes on by itself ("held" records, a "list" record's part after
     *  the question). */
    var hold: Hold? = null,
    /** The sign-in of Claude Code it runs on (Chat.account), "" its own. */
    var account: String = "",
) {
    /** What the running turn heard of its limits (Chat.refused): a rate limit event that refused
     *  it, an assistant error's code, and a failed result's status, stop and reset. */
    private var refused = ""
    private var refusedUntil = 0L
    private var cause = ""
    private var stoppedStatus = 0
    private var stoppedStop = ""
    private var stoppedUntil = 0L

    /** Where it is from: its folder as an address on its machine, or the folder alone before the
     *  machine is known. */
    val address: String get() = Remote.of(machine)?.at(cwd) ?: cwd

    /** Whether the person sent it a message (Chat.has_asked). */
    val hasAsked: Boolean get() = if (whole) items.any { it.kind == Kind.User } else asked

    /** How many items the whole transcript has (Chat.count). */
    val count: Int get() = if (whole) toldTo else size

    /** Where the last turn's own items end, a compaction after it apart (Chat.told_to). */
    private val toldTo: Int
        get() {
            val k = items.indexOfLast { it.opens || it.kind == Kind.Carry }
            var n = if (k >= 0 && items[k].kind == Kind.Carry) k else items.size
            while (n > 0 && items[n - 1].compacts) n -= 1
            return n
        }

    /** How the transcript's last item ends it: "error", "stopped", or "" (Chat.end_mark). */
    val endMark: String
        get() {
            if (!whole) return ends
            val last = items.lastOrNull { it.kind != Kind.Notice || it.detail != "set" } ?: return ""
            return if (last.kind == Kind.Error) "error" else if (last.stopped) "stopped" else ""
        }

    /** Whether its user or assistant text holds [part], ASCII case folded (Chat.says). */
    fun says(q: Wanted): Boolean = items.any { (it.kind == Kind.User || it.kind == Kind.Assistant) && q.within(it.text) != null }

    /** The line of its newest message or reply that says [q] (Chat.said), "" when none does. */
    fun said(q: Wanted): String =
        items.lastOrNull { (it.kind == Kind.User || it.kind == Kind.Assistant) && q.within(it.text) != null }?.let { foundLine(it.text, q) } ?: ""

    /** Takes a "list" record's parts (Chat.take_list): the chat as its row shows it, its transcript
     *  not here. */
    private fun takeList(p: List<String>) {
        if (p.size < LIST_FIELDS) return
        fun n(k: Int) = p[k].toLongOrNull() ?: 0L
        fun yes(k: Int) = p[k] == "yes"
        cwd = p[0]; name = p[1]; pick = p[2]; model = p[3]; bot = p[4]
        seed = p[5].toULongOrNull() ?: 0uL
        parent = p[6]
        archived = yes(7)
        active = instant(p[8]); started = instant(p[9])
        busy = yes(10); stopping = stopping && busy; unread = yes(11); asked = yes(12)
        size = n(13).toInt(); ends = p[14]; endedAs = p[15]
        meter = Meter(
            turns = n(16).toInt(), context = n(17), window = n(18), tokens = n(19), cached = n(20), ms = n(21),
            base = n(22), baseAt = n(23).toInt(), cost = p[24].toDoubleOrNull() ?: 0.0, priced = yes(25),
        )
        asksAs = p[26]
        // "<until> <kind> <yes|>", or "" while it is not held.
        val h = p[27].split(" ")
        val until = h[0].toLongOrNull() ?: 0L
        hold = if (until > 0) Hold(until, h.getOrElse(1) { "" }, h.getOrElse(2) { "" } == "yes") else null
        account = p[28]
        next = p[29]
        pausedAs = p[30].toLongOrNull() ?: 0L
        kidAsks = askKeys(p[31])
        nowAs = p[32]; wrote = p[33]; repo = p[34]
        items = emptyList()
        queue = emptyList()
        whole = false
    }

    /** The chat begun again for the log its server sends as it opens (Chat.restart): what only this
     *  device holds stays, and it is whole only at "shown", keeping what its row said. */
    fun restart(): Chat = Chat(id, cwd, repo = repo, machine = machine, since = since, whole = false, size = size, asked = asked, unsent = unsent)

    /** Puts the earlier turns a page brought (App.prepend) before those it holds; [first] of its
     *  turns are still before them. Those it held keep their ids, so the screen keeps them. */
    fun prepend(before: List<Item>, first: Int) {
        earlier = first
        val base = (items.firstOrNull()?.id ?: 0) - before.size
        items = before.mapIndexed { j, it -> it.copy(id = base + j, spot = it.spot.copy(turn = it.spot.turn + first)) } + items
    }

    /** A bot's folders, the first where its turns run (Chat.places in server/chats/chat.blood). */
    val places: List<String> get() = (listOf(cwd) + folders).distinct()

    val agent: Agent get() = Agent.of(pick)

    /** The model the chat shows as its own (Chat.chosen): the one picked, though a turn has yet to move it there. */
    val chosen: String get() = next.ifEmpty { pick.ifEmpty { model } }

    /** A message has just gone and the server has not begun its turn: nothing of it is in the log yet, so the working
     *  line waits with it, as on the Mac, and both come in together. */
    val setsOut: Boolean get() = busy && waiting && rest

    /** Whether it has nothing yet: a new chat (Chat.blank). */
    val blank: Boolean get() = count == 0 && queue.isEmpty() && unsent.isEmpty() && !busy

    /** The name, else its first message's first clause, cut to fit the chat list. */
    val title: String
        get() {
            if (bot.isNotEmpty()) return fitTitle(bot)
            if (name.isNotEmpty()) return fitTitle(name)
            if (origin.isNotEmpty()) return fitTitle("Fork of $originTitle")
            val first = items.firstOrNull { it.kind == Kind.User } ?: unsent.firstOrNull() ?: return "New chat"
            val text = untagged(first.text, first.images.size).trim()
            return if (text.isEmpty()) "Image" else fitTitle(firstClause(text.substringBefore('\n').trim()))
        }

    /** Whether the last thing in it is an error: a failed chat. */
    val failed: Boolean get() = !busy && endMark == "error"

    /** Whether its last turn was stopped, by the person (who can go on with it) or, unseen yet, by its agent (Chat.status). */
    val stoppedShort: Boolean get() = !busy && (paused > 0 || unread && endMark == "stopped")

    /** How its last turn ended, as a banner says it (ended in window/app.blood): the reply's first line, cut
     *  at 120 characters; "Failed: " and the failure's title; "Stopped"; else "Finished". */
    val ended: String
        get() {
            if (!whole) return endedAs
            for (it in items.take(toldTo).asReversed()) {
                if (it.kind == Kind.Error) return "Failed: ${it.text}"
                if (it.stopped) return "Stopped"
                if (it.opens) break
                if (it.kind != Kind.Assistant) continue
                val line = it.text.split('\n').map { l -> l.trim() }.firstOrNull { l -> l.isNotEmpty() } ?: continue
                return if (line.length <= 120) line else line.take(120).trim() + "…"
            }
            return "Finished"
        }

    /** Its messages, sent, waiting or taken back, each with where it stands (Chat.spot_of). */
    internal val spots: List<Pair<Spot, String>>
        get() = (items.filter { it.kind == Kind.User } + queue + gone).map { it.spot to it.text }.sortedBy { it.first }

    /** The log held begins after [n] turns it does not hold: every place in it moves with that (Chat.begins_at). */
    fun beginsAt(n: Int) {
        val by = n - earlier
        fun moved(it: Item) = if (it.kind == Kind.User) it.copy(spot = it.spot.copy(turn = it.spot.turn + by)) else it
        earlier = n
        spot = spot.copy(turn = spot.turn + by)
        items = items.map(::moved)
        queue = queue.map(::moved)
        gone = gone.map(::moved)
    }

    /** A turn starts, with a message or a wake (Chat.begin_turn). */
    private fun beginTurn() {
        refused = ""; refusedUntil = 0; cause = ""; stoppedStatus = 0; stoppedStop = ""; stoppedUntil = 0
        busy = true; waiting = true; rest = false; woke = ""
        queue = queue.map { it.copy(now = false) }
    }

    /** The queued message "<place> <text>" names: the one there, else the first of those words not given; -1 for none. */
    private fun queuedAt(p: List<String>): Int {
        if (p.size < 2) return -1
        val n = p[0].toIntOrNull() ?: queue.size
        return if (queue.getOrNull(n)?.text == p[1]) n else queue.indexOfFirst { it.text == p[1] && it.lot != Lot.Given }
    }

    /** Those given first, then those asked for now, each as they stood. */
    private fun orderQueue() { queue = queue.sortedBy { if (it.lot == Lot.Given) 0 else if (it.now) 1 else 2 } }

    /** The CLI is gone with what it had not said it took in. */
    private fun doubtGiven() { queue = queue.map { if (it.lot == Lot.Given) it.copy(lot = Lot.Doubt) else it } }

    /** How queued message [k] stands, in a word, as the Mac's row says it. */
    fun standsAs(k: Int): String = when (queue[k].lot) {
        Lot.Given -> "Going in"
        Lot.Doubt -> "Maybe not read"
        Lot.Waits -> if (!busy && hold == null) "Not sent" else if (queue.indexOfFirst { it.lot == Lot.Waits } == k) "Next" else "Then"
    }

    /** The folder of its project: the repository's whose worktree it works in, else its own (Chat.home). */
    val home: String get() = repo.ifEmpty { cwd.substringBefore(WORKTREES) }

    /** The worktree branch it runs in, or "" for the folder itself. */
    val branch: String get() {
        if (repo.isEmpty()) return cwd.substringAfter(WORKTREES, "")
        val parts = cwd.split('/').filter { it.isNotEmpty() }
        return parts.takeLast(if (parts.lastOrNull() == folderName(repo)) 2 else 1).joinToString("/")
    }

    private fun push(item: Item) { items = items + item.copy(id = (items.lastOrNull()?.id ?: -1) + 1) }

    /** Subagent [id], titled [title], started now: one notice holds every one started since the turn began (Chat.spawned). */
    private fun spawned(id: String, title: String) {
        val at = items.indexOfLast { it.opens || (it.kind == Kind.Notice && it.detail == "spawn") }
        if (at >= 0 && !items[at].opens) return change(at) { it.copy(callID = "${it.callID} $id", text = "${it.text}, $title") }
        push(Item(Kind.Notice, "Started: $title", detail = "spawn", callID = id))
    }

    private inline fun change(i: Int, f: (Item) -> Item) { items = items.toMutableList().also { it[i] = f(it[i]) } }

    /** Applies one entry of the chat's log (server/chats/records.blood's apply_record): a turn's end is
     *  unseen until a "read" record. */
    fun applyRecord(line: String) {
        val was = busy
        applyOne(line)
        if (was && !busy) rested = Instant.now()
        if (was && !busy && !line.startsWith("list\t") && !line.startsWith("carried\t") && !line.startsWith("uncut\t")) unread = true
    }

    private fun applyOne(line: String) {
        val f = fields(line, 2)
        if (f.size < 2) return
        val rest = f[1]
        when (f[0]) {
            "claude" -> { for (e in parseEvents(rest)) applyEvent(e); return }
            "stop" -> { stopping = true; halted = rest.toLongOrNull() ?: 0L; return }
            "cut" -> { carry = if (handing) Carry.Closing else if (busy) Carry.Cutting else carry; return }
            "gave" -> {
                var n = rest.toIntOrNull() ?: 1
                queue = queue.map { if (n > 0 && it.lot == Lot.Waits) { n -= 1; it.copy(lot = Lot.Given) } else it }
                orderQueue()
                busy = true
                return
            }
            "back" -> {
                val last = queue.count { it.lot == Lot.Given }
                val k = rest.toIntOrNull() ?: 0
                if (k >= last) return
                queue = queue.mapIndexed { i, it -> if (i == last - 1 - k) it.copy(lot = Lot.Waits) else it }
                orderQueue()
                if (this.rest && stopping) {
                    halt()
                    busy = queue.any { it.lot == Lot.Given || it.now }
                }
                return
            }
            "stopped" -> {
                doubtGiven()
                if (carryEnded("", gone = true)) return
                push(Item(Kind.Notice, "Stopped", `when` = halted))
                if (!woken) asksAs = ""
                return halt()
            }
            "took" -> return take(rest.toIntOrNull() ?: 0)
            "read" -> { unread = false; return }
            "schedules" -> { schedules = parseSchedules(decodeAll(rest)); return }
            "folders" -> { folders = decodeAll(rest); return }
            "list" -> return takeList(decodeAll(rest))
            "kept" -> {
                val p = decodeAll(rest)
                if (p.size == 2) { keptFiles = p[0].toIntOrNull() ?: 0; keptBytes = p[1].toLongOrNull() ?: 0 }
                return
            }
            "at" -> {
                instant(rest)?.let {
                    active = it
                    if (started == null) started = it
                }
                return
            }
        }
        val parts = decodeAll(rest)
        val first = parts.firstOrNull() ?: return
        when (f[0]) {
            "pick" -> {
                // An account is its CLI's: on another the chat takes that one's own, or the one a record after this says.
                if (Agent.of(first) != agent) account = ""
                pick = first
                if (next == pick) next = ""
            }
            "account" -> account = first
            "next" -> next = if (first == pick) "" else first
            "origin" -> if (parts.size >= 3) {
                origin = first
                originTitle = parts[1]
                originKind = parts[2]
                // A copy begins an agent session of its own, and what the origin used is not its use.
                if (items.isNotEmpty()) {
                    kidAsks = emptyList()
                    // Nor is the origin's stopped turn its to go on with.
                    items = items.map { if (it.`when` > 0) it.copy(`when` = 0) else it }
                    session = ""
                    name = ""
                    meter = Meter(context = if (originKind == "session") meter.context else 0, window = meter.window)
                }
            }
            "place" -> { cwd = first; repo = parts.getOrElse(1) { "" } }
            "archive" -> {
                archived = first != "no"
                if (archived) unread = false
            }
            "name", "title" -> name = fitTitle(first)
            "bot" -> if (parts.size >= 2) {
                bot = first
                parts[1].toULongOrNull()?.let { seed = it }
            }
            "parent" -> parent = first
            "asks" -> kidAskOf(parts)?.let { a -> asks = asks.filter { it.key != a.key } + a }
            "missed" -> push(Item(Kind.Notice, "Missed: $first"))
            // What an agent did to a chat it started, or was done to this one by it (server/bots/subagents.blood's
            // `noted`): what, the chat it is about, the words.
            "noted" -> if (parts.size >= 3) {
                if (parts[0] == "spawn") return spawned(parts[1], parts[2])
                if (parts.size > 3 && parts[0] != "stop") wrote = parts[3]
                push(Item(Kind.Notice, parts[2], detail = parts[0], callID = parts[1]))
            }
            "wake", "user" -> {
                wrote = ""
                // A wake is a turn the server started for a bot: chats it started ended.
                val handover = f[0] == "wake" && parts.getOrNull(1) == "handover"
                if (f[0] == "user") spot = spot.next(false)
                // A turn the server's end cut goes on: what was cut is over.
                if (f[0] == "wake" && parts.getOrNull(1) == "restart") {
                    doubtGiven()
                    halt()
                }
                val keys = if (f[0] == "wake") parts.getOrElse(4) { "" } else ""
                for (k in askKeys(keys)) kidAsks = kidAsks.filter { askedKid(it) != askedKid(k) } + k
                push(if (handover) Item(Kind.Carry, callID = parts.getOrElse(2) { "line" }, input = parts.getOrElse(3) { "" }, at = meter.context, mid = true)
                    else if (f[0] == "wake") Item(Kind.Wake, first, detail = parts.getOrElse(1) { "" }, callID = keys) else Item(Kind.User, first, images = parts.drop(1), spot = spot))
                // A turn the server starts keeps the question the person has not answered. The person's message
                // hands back what its subagents ask too, unless it answers the chat's own question.
                if (f[0] == "user" && asksAs.isEmpty()) kidAsks = emptyList()
                if (handover) carry = Carry.Handing else if (f[0] == "user") asksAs = ""
                if (!handover && (f[0] == "user" || parts.getOrNull(1) != "carried")) beforeMs = 0
                echo = true
                beginTurn()
            }
            "queued" -> {
                spot = spot.next(true)
                queue = queue + Item(Kind.User, first, images = parts.drop(1), mid = true, spot = spot)
                busy = true
            }
            "unqueued" -> {
                val k = queuedAt(parts)
                if (k >= 0) {
                    gone = gone + queue[k]
                    queue = queue.filterIndexed { i, _ -> i != k }
                }
            }
            "now" -> {
                val k = queuedAt(parts)
                if (k >= 0) {
                    // Behind those asked for before it.
                    val q = queue[k]
                    queue = queue.filterIndexed { i, _ -> i != k } + q.copy(now = true, lot = if (q.lot == Lot.Doubt) Lot.Waits else q.lot)
                    orderQueue()
                }
            }
            "fail" -> {
                fail(first, parts.getOrElse(1) { "" })
                // Why, where the server knows: its end cut it, or its limit is still there.
                val last = items.lastOrNull()
                if (parts.size > 4 && last?.kind == Kind.Error) items = items.dropLast(1) + last.copy(stop = parts[2])
            }
            "held" -> takeHeld(parts)
            "carried" -> takeCarried(parts)
            "uncut" -> takeUncut(first)
        }
    }

    /** The alert of the limit it last stopped at (Chat.limit_item): its last error since its last
     *  message, wake or compaction, when that waits. */
    val limitItem: Int?
        get() {
            for (i in items.indices.reversed()) {
                if (items[i].kind == Kind.Error) return if (Stop.of(items[i].stop).waits) i else null
                if (items[i].opens || items[i].compacts) return null
            }
            return null
        }

    /** Takes a "held" record's parts (Chat.take_held): a hold, or its end, which the limit's alert
     *  keeps as its record. */
    fun takeHeld(p: List<String>) {
        val until = p.firstOrNull()?.toLongOrNull() ?: 0L
        val k = limitItem
        if (until > 0 && p.size >= 6) {
            if (k != null) change(k) { it.copy(waited = "") }
            unread = false
            hold = Hold(until, p[1], p.getOrElse(6) { "" } == "yes", p[5].toLongOrNull() ?: 0L)
            return
        }
        val was = hold != null
        hold = null
        if (!was || k == null) return
        change(k) { it.copy(waited = p.getOrElse(1) { "stopped" }, went = p.getOrElse(2) { "" }.toLongOrNull() ?: 0L) }
    }

    /** Whether the hand-over turn runs, or just ended (Chat.handing). */
    val handing: Boolean get() = carry == Carry.Handing || carry == Carry.Closing || carry == Carry.Handed

    /** Takes the end of a turn Final cut, or of the hand-over turn (Chat.carry_ended): true for such
     *  a turn, whose end says nothing. */
    private fun carryEnded(why: String, gone: Boolean = false, whole: Boolean = false): Boolean {
        if (handing) {
            val k = items.indexOfLast { it.kind == Kind.Carry }
            if (k >= 0) change(k) { it.copy(detail = if (stopping) "Stopped" else if (it.stop == "lost") "The session could not be loaded." else why) }
            waiting = false
            carry = Carry.Handed
            return true
        }
        if (carry != Carry.Cutting || stopping) return false
        // It came to its own end before the interrupt did.
        if (whole && items.lastOrNull()?.kind == Kind.Assistant) { carry = Carry.None; return false }
        halt()
        busy = true
        carry = Carry.Cut
        return true
    }

    /** Whether the running or last turn is one the server started (Chat.woken). */
    val woken: Boolean get() = items.lastOrNull { it.kind == Kind.User || it.kind == Kind.Wake }?.kind == Kind.Wake

    /** Whether its last turn was refused because its context is full: Final cuts its session and the turn
     *  goes on, unless nothing is left to leave out, so its end is news only once it stays. */
    val full: Boolean get() = !busy && items.lastOrNull()?.let { it.kind == Kind.Error && (it.stop == Stop.Full.word || it.stop == Stop.Foreign.word) } == true

    /** Takes an "uncut" record (Chat.take_uncut): the hand-over failed and the chat stays in its session,
     *  which a notice says in the row's place. */
    private fun takeUncut(then: String) {
        val k = items.indexOfLast { it.kind == Kind.Carry }
        if (!handing || k < 0) return
        val why = items[k].detail
        items = items.take(k) + items.drop(k + 1).filter { it.kind != Kind.Assistant && it.kind != Kind.Thinking }
        push(Item(Kind.Notice, "Not compacted: $why", failed = true))
        halt()
        busy = then == "next"
        waiting = busy
    }

    /** Takes a "carried" record (Chat.take_carried): the row keeps the hand-over, and a new session begins. */
    private fun takeCarried(p: List<String>) {
        if (p.size < 7) return
        var row = Item(Kind.Carry)
        var kept = listOf<Item>()
        var said = listOf<String>()
        var to = ""
        val k = if (handing) items.indexOfLast { it.kind == Kind.Carry } else -1
        if (k >= 0) {
            row = items[k]
            to = row.input
            val after = items.drop(k + 1)
            said = after.filter { it.kind == Kind.Assistant && it.text.isNotBlank() }.map { it.text.trim() }
            kept = after.filter { it.kind != Kind.Assistant && it.kind != Kind.Thinking }
            items = items.take(k)
        } else if ((p[0] == "full" || p[0] == "foreign") && items.lastOrNull()?.kind == Kind.Error) {
            row = row.copy(detail = items.last().detail)
            items = items.dropLast(1)
        }
        row = row.copy(input = "", text = said.joinToString("\n\n"), callID = p[0], at = p[1].toLongOrNull() ?: 0, exit = p[4].toIntOrNull() ?: 0, done = true)
        if (row.mid) items = items + row else push(row)
        items = items + kept
        doubtGiven()
        halt()
        session = ""
        meter = meter.copy(context = 0, base = 0, baseAt = 0)
        busy = p[3] == "go" || p[3] == "next"
        waiting = busy
        // Where it moves, asked for before its hand-over.
        for (l in to.lines()) applyRecord(l)
    }

    fun fail(title: String, detail: String) {
        doubtGiven()
        if (handing && carryEnded(title, gone = true)) return
        push(Item(Kind.Error, title, detail))
        if (!woken) asksAs = ""
        halt()
    }

    private fun halt() {
        busy = false; rest = true; waiting = false; stopping = false; halted = 0; worked = false; echo = false; carry = Carry.None
    }

    /** The notice of the turn the person stopped, while nothing began after it: that turn can go on
     *  (Chat.paused_at). */
    val pausedAt: Item?
        get() {
            if (busy || archived || hold != null) return null
            for (it in items.asReversed()) {
                if (it.kind == Kind.Carry) continue
                if (it.kind != Kind.Notice) return null
                if (it.`when` > 0) return it
                if (it.detail.isEmpty() && it.stopped) return null
            }
            return null
        }

    /** When the person stopped its last turn (ns), 0 when there is none to go on with (Chat.paused). */
    val paused: Long get() = if (whole) pausedAt?.`when` ?: 0L else if (busy || archived || hold != null) 0L else pausedAs

    private fun stream(kind: Kind, text: String) {
        waiting = false
        val last = items.lastOrNull()
        if (last != null && last.kind == kind && !last.done) change(items.lastIndex) { it.copy(text = it.text + text) } else push(Item(kind, text))
    }

    private fun close(kind: Kind, text: String) {
        waiting = false
        val last = items.lastOrNull()
        if (last != null && last.kind == kind && !last.done) change(items.lastIndex) { it.copy(text = text, done = true) } else push(Item(kind, text, done = true))
    }

    private fun findTool(id: String): Int = items.indexOfLast { it.kind == Kind.Tool && it.callID == id }

    fun applyEvent(e: Event) {
        when (e) {
            is Event.Initialized -> {
                model = e.model
                session = e.session
                if (!busy && woke.isNotEmpty()) {
                    push(Item(Kind.Wake, woke))
                    beginTurn()
                }
            }
            Event.ThinkStart -> { waiting = false; push(Item(Kind.Thinking)) }
            is Event.ThinkDelta -> stream(Kind.Thinking, e.text)
            is Event.Thought -> close(Kind.Thinking, e.text)
            Event.TextStart -> { waiting = false; push(Item(Kind.Assistant)) }
            is Event.TextDelta -> stream(Kind.Assistant, e.text)
            is Event.Text -> close(Kind.Assistant, e.text)
            is Event.ToolStart -> { waiting = false; push(Item(Kind.Tool, callID = e.id)) }
            is Event.ToolInput -> {
                val last = items.lastOrNull()
                if (last != null && last.kind == Kind.Tool && last.detail.isEmpty()) change(items.lastIndex) { it.copy(input = it.input + e.json) }
            }
            is Event.ToolUse -> {
                waiting = false
                worked = true
                val i = findTool(e.id)
                if (i >= 0) change(i) { it.copy(text = e.description, detail = e.command, input = "", at = e.at) }
                else push(Item(Kind.Tool, e.description, e.command, e.id, at = e.at))
            }
            is Event.ToolTime -> {
                val i = findTool(e.id)
                if (i >= 0) change(i) { it.copy(ms = e.ms) }
            }
            is Event.Ended -> { if (!busy) woke = e.summary }
            is Event.ToolResult -> {
                val i = findTool(e.id)
                if (i >= 0) {
                    val (exit, raw) = toolOutput(e.output)
                    val (text, tints) = termTinted(raw)
                    change(i) {
                        it.copy(
                            output = text, tints = tints, done = true, exit = exit, failed = e.failed && exit == 0 && !stopping,
                            // How long it ran is the log's to say, never the window's clock.
                            ms = if (it.ms == 0L && it.at > 0 && e.at >= it.at) e.at - it.at else it.ms,
                        )
                    }
                }
            }
            // A failed request tells no size.
            is Event.Context -> if (e.tokens > 0) meter = (if (meter.base == 0L) meter.copy(base = e.tokens, baseAt = items.size) else meter).copy(context = e.tokens, window = if (e.window > 0) e.window else meter.window)
            is Event.Compacted -> {
                push(Item(Kind.Notice, "Context compacted by ${agent.title}"))
                if (e.tokens > 0) meter = meter.copy(context = e.tokens)
            }
            is Event.Done -> done(e)
            is Event.Limit -> if (e.status == "rejected") { refused = e.kind.ifEmpty { "five_hour" }; refusedUntil = e.until }
            is Event.Cause -> cause = e.code
            is Event.Stopped -> { stoppedStatus = e.status; stoppedStop = e.stop; stoppedUntil = e.until }
            Event.Lost -> {
                session = ""
                val k = items.indexOfLast { it.kind == Kind.Carry }
                if (handing && k >= 0) change(k) { it.copy(stop = "lost") }
            }
            is Event.Taken -> take(e.count)
        }
    }

    /** The head a failed turn's alert says it with (Chat.failure). */
    private fun failure(detail: String): String = stopHead(agent, whyStopped(detail), limitKind(refused, detail)).ifEmpty { "The turn ended with an error." }

    private fun whyStopped(detail: String): Stop =
        if (stoppedStop.isNotEmpty()) Stop.of(stoppedStop) else stopOf(agent, detail, stoppedStatus, if (refused.isNotEmpty()) "rejected" else cause)

    private fun done(e: Event.Done) {
        meter = meter.copy(
            // A hand-over is no turn of the chat's (Chat.apply).
            turns = meter.turns + if (handing) 0 else 1, cost = meter.cost + maxOf(0.0, e.cost), priced = meter.priced || e.cost >= 0,
            ms = meter.ms + e.ms, tokens = meter.tokens + e.tokens, cached = meter.cached + e.cached,
            window = if (e.window > 0) e.window else meter.window,
        )
        if (carryEnded(if (e.failed) failure(e.detail) else "", whole = e.whole)) {
            if (!handing) beforeMs += e.ms
            return
        }
        val ms = e.ms + beforeMs
        beforeMs = 0
        if (stopping) {
            push(Item(Kind.Notice, if (ms < 1000) "Stopped" else "Stopped after ${duration(ms)}", `when` = halted))
        } else if (e.failed) {
            val last = items.lastOrNull()
            if (last != null && last.kind == Kind.Assistant && last.text.trim() == e.detail.trim()) items = items.dropLast(1)
            // Why it stopped, said plainly, as the server reads it (Chat.apply).
            push(Item(Kind.Error, failure(e.detail), e.detail, stop = whyStopped(e.detail).word, until = if (stoppedUntil > 0) stoppedUntil else refusedUntil))
        } else if (worked) {
            push(Item(Kind.Notice, "Worked for ${duration(ms)}"))
        }
        // What waits goes on, but not after a turn that failed: that is the person's to send.
        // One it failed before it began on was not taken in. An agent's alone wakes no chat the person stopped (goes_past).
        val unread = e.failed && rest && queue.any { it.lot == Lot.Given }
        if (unread) queue = queue.map { if (it.lot == Lot.Given) it.copy(lot = Lot.Waits) else it }
        val goes = !unread && (queue.any { it.lot == Lot.Given } || ((stopping || !e.failed) && queue.any { it.lot == Lot.Waits && (!stopping || halted == 0L || it.now || saidFrom(it.text) == null) }))
        halt()
        val q = endsAsking()
        if (q.isNotEmpty() || !woken) asksAs = q
        busy = goes
    }

    /** Moves the [count] oldest messages given into the transcript once the agent took them in (in a log from
     *  before "gave", the oldest queued). */
    fun take(count: Int) {
        var n = count
        if (echo && n > 0) { echo = false; n -= 1 }
        repeat(minOf(n, queue.size)) {
            val k = maxOf(0, queue.indexOfFirst { it.lot == Lot.Given })
            push(queue[k].copy(lot = Lot.Waits, now = false))
            queue = queue.filterIndexed { i, _ -> i != k }
            if (rest) {
                asksAs = ""
                beforeMs = 0
                beginTurn()
            }
            busy = true
            waiting = true
        }
    }

    /** Window side: notes when the newest item, a running tool call, was first seen, for its live
     *  timer. Once it ends, how long it ran is the log's (Item.ms). */
    fun stamp(now: Instant) {
        val last = items.lastOrNull()
        if (last != null && last.kind == Kind.Tool && !last.done && last.started == null && last.detail.isNotEmpty()) change(items.lastIndex) { it.copy(started = now) }
        since = if (busy) since ?: now else null
    }

    /** The last message sent, which Retry sends again, its pictures alone too (App.retry). */
    val lastSent: Item? get() = items.lastOrNull { it.kind == Kind.User }?.takeIf { it.text.isNotBlank() || it.images.isNotEmpty() }

    /** The [k]-th message from the end the person sent (from 1), without the tags of its pictures, which do not come back with it. */
    fun sentBack(k: Int): String? = items.asReversed().filter { it.kind == Kind.User }.map { untagged(it.text, it.images.size) }.filter { it.isNotBlank() }.getOrNull(k - 1)

    /** The draft that starts a chat where this one left off: it names the Markdown file the server
     *  keeps the chat in, for the model to read what it needs. */
    fun handoff(pathThere: String): String =
        "Continue from our previous chat, \"$title\". Its transcript is saved at ${chatsDir("~", pathThere)}/$id.md: read what you need from it, then go on with the work."
}

/** Whether it is the notice a stopped turn ends with. */
val Item.stopped: Boolean get() = kind == Kind.Notice && text.startsWith("Stopped")

/** Where a working directory's chats are kept as Markdown (server/store/memory.blood's chats_dir). */
fun chatsDir(home: String, cwd: String): String {
    val slug = StringBuilder()
    var i = 0
    while (i < cwd.length) {
        val c = cwd.codePointAt(i)
        slug.append(if (c < 0x80 && c.toChar().isLetterOrDigit()) c.toChar() else '-')
        i += Character.charCount(c)
    }
    return "$home/.final/chats/$slug"
}
