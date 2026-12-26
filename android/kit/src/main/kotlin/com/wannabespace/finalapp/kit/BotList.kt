package com.wannabespace.finalapp.kit

// What the window's bots.blood and view/bots.blood say of a bot and the chats it started, for the
// phone's bot screens.

/** A folder's last name (folder.blood's folder_name). */
fun folderName(path: String): String = parts(path, '/').lastOrNull() ?: path

/** What a new bot says first, before any task (view/bots.blood's opening): who it is, where it works,
 *  what it does with a task and that it keeps notes, with the instructions typed for them. The app
 *  writes it; no turn starts and nothing is sent. */
fun botOpening(bot: Chat, machine: String, notes: String): String {
    val name = bot.bot.trim().ifEmpty { spriteName(bot.seed) }
    val kept = if (notes.isBlank()) "" else ", starting with your instructions"
    return "I'm $name, and I work in ${folderName(bot.cwd)} on $machine. Give me a task and I'll start agents on it and come back with what they did; I can also run it on a schedule. I keep notes in my own folder$kept."
}

/** A bot's state at a glance (bots.blood's bot_state). */
enum class BotState { New, Idle, Working, Waiting, NeedsYou, Failed }

val Chat.isBot: Boolean get() = bot.isNotEmpty()

/** A started chat's state (server/agent.blood's kid_state): working, done, failed, stopped, or new. */
val Chat.kidState: String
    get() = when {
        busy -> "working"
        count == 0 -> "new"
        endMark == "error" -> "failed"
        endMark == "stopped" -> "stopped"
        else -> "done"
    }

/** What it does now (its running command, else the end of what it says) or, once its turn is over,
 *  the start of its last reply or its error; one line (kid_last). */
val Chat.kidLast: String
    get() {
        for (it in items.asReversed()) {
            if (it.kind == Kind.User || it.kind == Kind.Wake) break
            val text = when (it.kind) {
                Kind.Tool -> it.text.ifEmpty { it.detail }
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
    val agents = if (working == 1) "1 agent" else "$working agents"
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
fun Project.kidsNow(id: String): List<Chat> {
    val (working, over) = kids(id).partition { it.busy }
    val (unseen, seen) = over.asReversed().partition { it.unread }
    return working + unseen + seen
}

/** The chats a bot's row has under it in the list (App.bot_rows): what works, what failed unseen, or
 *  what is on screen. One that ended well is the bot's news, held by its agents list. */
fun Project.under(bot: String): List<Chat> = kids(bot).filter { it.busy || (it.unread && it.endMark == "error") || it.id == watching }

/** The agents button's words (kids_label): how many work, else how many it has; "" before its first. */
fun Project.kidsLabel(bot: String): String {
    val all = kids(bot)
    val n = all.count { it.busy }
    return if (n > 0) "$n working" else if (all.isEmpty()) "" else if (all.size == 1) "1 agent" else "${all.size} agents"
}

/** Whether what bot [id] started is in more than one project (App.kids_spread). */
fun Project.kidsSpread(id: String): Boolean = kids(id).map { it.home }.distinct().size > 1

/** One line of the agents list past a chat's title (kids_list): where it works, what it used and its
 *  last line. */
fun Project.kidDetail(k: Chat): String {
    val place = if (k.branch.isEmpty()) folderName(k.cwd) else if (kidsSpread(k.parent)) "${folderName(k.home)} · ${k.branch}" else k.branch
    val used = if (k.meter.tokens > 0) count(k.meter.tokens) else ""
    return listOf(place, used, k.kidLast).filter { it.isNotEmpty() }.joinToString(" · ")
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
