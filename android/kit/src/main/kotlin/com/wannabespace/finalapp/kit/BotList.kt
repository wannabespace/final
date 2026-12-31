package com.wannabespace.finalapp.kit

// What the window's bots/bots.blood and bots/bots_view.blood say of a bot and the chats it started, for the
// phone's bot screens.

/** A folder's last name (worktrees/folder_scripts.blood's folder_name). */
fun folderName(path: String): String = parts(path, '/').lastOrNull() ?: path

/** What a new bot says first, before any task (bots/bots_view.blood's opening): who it is, where it works,
 *  what it does with a task and that it keeps notes. The app
 *  writes it; no turn starts and nothing is sent. */
fun botOpening(bot: Chat, machine: String): String {
    val name = bot.bot.trim().ifEmpty { spriteName(bot.seed) }
    return "I'm $name, working in ${folderName(bot.cwd)} on $machine. Give me a task; when it calls for it, I can start subagents and run things on a schedule. I keep notes in my own folder."
}

/** A bot's state at a glance (bots/bots.blood's bot_state). */
enum class BotState { New, Idle, Working, Waiting, NeedsYou, Failed }

val Chat.isBot: Boolean get() = bot.isNotEmpty()

/** A started chat's state (cli/commands.blood's kid_state): working, waiting for a limit,
 *  asking, done, failed, stopped, or new. */
val Chat.kidState: String
    get() = when {
        busy -> "working"
        hold != null -> "waiting for a limit"
        count == 0 -> "new"
        endMark == "error" -> "failed"
        endMark == "stopped" -> "stopped"
        asksAs.isNotEmpty() -> "asking"
        else -> "done"
    }

/** What a row of a subagent says it does (kid_now). */
val Chat.kidNow: String
    get() = when (kidState) {
        "asking" -> "Asks: ${asksAs.substringBefore('\n')}"
        "waiting for a limit" -> "Waiting for a limit"
        else -> kidLast
    }

/** What it does now (its running command, else the end of what it says) or, once its turn is over,
 *  the start of its last reply or its error; one line (kid_last). */
val Chat.kidLast: String
    get() {
        // A row not opened here says how its last turn ended, as its "list" record has it.
        if (!whole) return nowAs.ifEmpty { if (busy || endedAs == "Finished") "" else endedAs }
        for (it in items.asReversed()) {
            if (it.opens) break
            val text = when (it.kind) {
                Kind.Tool -> it.text.ifEmpty { commandLabel(it.detail) }
                Kind.Assistant, Kind.Error -> it.text.trim()
                else -> ""
            }
            if (text.isEmpty()) continue
            val line = (if (busy) text.substringAfterLast('\n') else text.substringBefore('\n')).trim()
            return if (line.length <= 200) line else line.take(200) + "…"
        }
        return ""
    }

/** A bot's state in words, as its row and header say it. */
fun botWords(st: BotState, working: Int): String {
    val agents = if (working == 1) "1 subagent" else "$working subagents"
    return when (st) {
        BotState.New -> "New"
        BotState.Working -> if (working > 0) "Working · $agents" else "Working"
        BotState.Waiting -> "Waiting on $agents"
        BotState.NeedsYou -> "Needs you"
        BotState.Failed -> "Failed"
        BotState.Idle -> "Idle"
    }
}

/** What bot [id] started, as its agents list has it (App.kids_now): the chats at work in the order
 *  they started, then those that ended unseen, then the rest, each run newest first. */
fun Project.kidsNow(id: String): List<Chat> = ranked(kids(id))

/** The subagents notice [it] says were started there that this device has, in the same order (App.kids_from). */
fun Project.kidsFrom(it: Item): List<Chat> = ranked(it.callID.split(' ').mapNotNull { id -> chat(id) })

/** How [kids] stand together, with how long they took once all ended, and whether they have (kids_sum, kids_block). */
fun kidsSum(kids: List<Chat>): Pair<String, Boolean> {
    val states = kids.map { it.kidState }
    val out = listOf("working", "waiting for a limit", "asking", "done", "failed", "stopped", "new")
        .mapNotNull { w -> states.count { it == w }.takeIf { it > 0 }?.let { "$it $w" } }.toMutableList()
    val ended = states.none { it == "working" || it == "waiting for a limit" || it == "asking" }
    val a = kids.mapNotNull { it.started }.minOrNull()
    val b = kids.mapNotNull { it.active }.maxOrNull()
    if (ended && a != null && b != null) java.time.Duration.between(a, b).toMillis().let { if (it >= 1000) out += duration(it) }
    return out.joinToString(", ") to ended
}

private fun ranked(all: List<Chat>): List<Chat> {
    val (working, over) = all.partition { it.busy }
    val (unseen, seen) = over.asReversed().partition { it.unread }
    return working + unseen + seen
}

/** The chats a bot's row has under it in the list once it is open (App.under): what works, what waits for its
 *  limit or an answer the bot left to the person, what failed unseen, or what is on screen. One that ended
 *  well is the bot's news, held by its agents list. */
fun Project.under(bot: String): List<Chat> {
    val asks = chat(bot)?.let { kidWaiting(it) }?.id
    return kids(bot).filter { it.busy || it.stuckKid || it.id == asks || it.id == watching }
}

/** Whether a subagent needs the person though it asks nothing (App.stuck_kid). */
private val Chat.stuckKid: Boolean get() = !archived && hold != null || unread && endMark == "error"

/** What a bot's row says for the subagents shut under it that need the person (App.shut_news):
 *  "1 waiting for a limit, 2 failed", "" for none; and whether one failed. */
fun Project.carried(bot: String): Pair<String, Boolean> {
    val (held, failed) = kids(bot).filter { it.stuckKid }.partition { it.hold != null }
    return listOfNotNull("${held.size} waiting for a limit".takeIf { held.isNotEmpty() }, "${failed.size} failed".takeIf { failed.isNotEmpty() }).joinToString(", ") to failed.isNotEmpty()
}

/** The agents button's words (kids_label): how many work, else how many it has; "" before its first. */
fun Project.kidsLabel(bot: String): String {
    val all = kids(bot)
    val n = all.count { it.busy }
    return if (n > 0) "$n working" else if (all.isEmpty()) "" else if (all.size == 1) "1 subagent" else "${all.size} subagents"
}

/** Whether what bot [id] started is in more than one project (App.kids_spread). */
fun Project.kidsSpread(id: String): Boolean = kids(id).map { it.home }.distinct().size > 1

/** The machine chat [c] runs on, as it is called (far_name). */
fun Project.machineName(c: Chat): String = (if (c.far) Remote.of(c.cwd)?.name else null) ?: machine.name

/** The machine that holds chat [c]'s files: this one, or for a subagent on another that one, by this phone's own link
 *  while it has one, else through this one (final --through), whose server reaches it. */
fun Project.holder(c: Chat): Machine {
    val at = (if (c.far) Remote.of(c.cwd)?.machine else null) ?: return machine
    if (at.address == machine.id) return machine
    return linkedTo?.invoke(at.address) ?: beyond.getOrPut(at.address) { Machine(at, Provider.Ssh, door = machine) }
}

/** The machine subagent [k] is on when it is not its agent's (kid_cell's on), else "". */
fun Project.kidOn(k: Chat): String {
    fun at(c: Chat?) = c?.takeIf { it.far }?.let { Remote.of(it.cwd)?.machine?.address } ?: ""
    return if (at(k) == at(chat(k.parent))) "" else machineName(k)
}

/** One line of the agents list past a chat's title (kids_list): its machine when another, where it works, what it used and its
 *  last line. */
fun Project.kidDetail(k: Chat): String {
    val place = if (k.branch.isEmpty()) folderName(k.cwd) else if (kidsSpread(k.parent)) "${folderName(k.home)} · ${k.branch}" else k.branch
    val used = if (k.meter.tokens > 0) count(k.meter.tokens) else ""
    return listOf(kidOn(k), place, used, k.kidNow).filter { it.isNotEmpty() }.joinToString(" · ")
}

/** A bot's folders button (folders_label): where its turns run, and how many more. */
val Chat.foldersLabel: String get() = folderName(cwd) + if (places.size > 1) " +${places.size - 1}" else ""

/** What a change to a bot's folders does (FolderOp). */
enum class FolderOp { First, Add, Remove }

/** The most folders a bot has (FOLDERS_MAX). */
const val FOLDERS_MAX = 8

/** Its folders once [op] is done to [path], the first first, or null when it cannot be: the first
 *  made first again, a folder it has added or past the most, the last one removed
 *  (App.folders_after). All are on its own machine: the phone adds only that machine's. */
fun Chat.foldersAfter(op: FolderOp, path: String): List<String>? {
    val at = places.indexOf(path)
    return when (op) {
        FolderOp.First -> if (at <= 0) null else listOf(path) + (places - path)
        FolderOp.Add -> if (at >= 0 || places.size >= FOLDERS_MAX) null else places + path
        FolderOp.Remove -> if (at < 0 || places.size <= 1) null else places - path
    }
}

/** Whether its first folder may change now: not while it works, once it is made (folder_rows's still). */
val Chat.mayMove: Boolean get() = !busy || blank
