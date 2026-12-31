package com.wannabespace.finalapp.kit

import java.time.Instant
import java.time.ZoneId
import java.time.format.TextStyle
import java.time.temporal.ChronoUnit
import java.util.Locale

/** The chat list's grouping, order and what its rows show, as ~/.final/list keeps them:
 *  "date active show=model,time,place" (App.arrangement and App.arrange in sidebar/chat_list.blood).
 *  [created]: newest first by when each started, else by when each was last active (SortBy). */
data class Arrangement(
    val group: Group = Group.Date,
    val created: Boolean = false,
    val showModel: Boolean = true,
    val showTime: Boolean = true,
    val showPlace: Boolean = true,
) {
    /** By the day chats fall on, their model, where they work (App.where_from), or not at all (GroupBy). */
    enum class Group(val word: String) { Date("date"), Model("model"), Place("place"), None("none") }

    /** App.arrangement, without the Chats section's fold, which the phone has not. */
    val text: String
        get() {
            val shown = listOf("model" to showModel, "time" to showTime, "place" to showPlace).filter { it.second }.joinToString(",") { it.first }
            return "${group.word} ${if (created) "created" else "active"} show=$shown"
        }

    companion object {
        /** What [text] wrote; a word it does not know leaves that choice as it is (App.arrange). */
        fun read(text: String): Arrangement = parts(text, ' ').fold(Arrangement()) { a, w ->
            val g = Group.entries.firstOrNull { it.word == w }
            val shown = parts(w.removePrefix("show="), ',')
            when {
                g != null -> a.copy(group = g)
                w == "active" -> a.copy(created = false)
                w == "created" -> a.copy(created = true)
                w.startsWith("show=") -> a.copy(showModel = "model" in shown, showTime = "time" in shown, showPlace = "place" in shown)
                else -> a
            }
        }
    }
}

/** When it counts as last active, or for a chat not started yet, now (Chat.touched). */
fun Chat.touched(now: Instant): Instant = active ?: now

/** When it started: its first message, else as [touched] (Chat.begun). */
fun Chat.begun(now: Instant): Instant = started ?: touched(now)

/** The folder it started in on its machine, as the list tells starts apart (start_of): a worktree
 *  counts with its repository. */
private val Chat.start: Pair<String, String> get() = machine to home

/** Whether [chats] started in more than one folder, so each row says where it is from (App.many_starts). */
fun manyStarts(chats: List<Chat>): Boolean = chats.filter { !it.archived && !it.blank }.map { it.start }.distinct().size > 1

/** Whether [chats] are on more than one machine, so each row also names its machine. */
fun manyMachines(chats: List<Chat>): Boolean = chats.map { it.machine }.distinct().size > 1

/** What names the project of each of [chats] as its group says it (project_names in worktrees/places.blood), by
 *  [projectKey]: the folder's name, after its machine's when [machine] gives one, and only where another project of
 *  that machine has the same, as much of its path as tells them apart. */
fun projectNames(chats: List<Chat>, machine: (Chat) -> String?): Map<String, String> {
    class Start(val key: String, val on: String, val far: String?, val given: String?, val path: List<String>)
    val starts = chats.distinctBy { projectKey(it) }.map { c ->
        val r = if (c.far) Remote.of(c.home) else null
        Start(projectKey(c), c.machine + "#" + (r?.machine?.address ?: ""), r?.name, machine(c), (r?.path ?: c.home).split('/').filter { it.isNotEmpty() })
    }
    return starts.groupBy { it.path.lastOrNull() }.values.flatMap { alike ->
        alike.map { s ->
            var n = 1
            for (o in alike) if (o !== s && o.on == s.on) while (n < s.path.size && s.path.takeLast(n) == o.path.takeLast(n)) n++
            val w = s.path.takeLast(n).joinToString("/").ifEmpty { "/" }
            val named = s.given != null || (s.far != null && alike.any { it.on != s.on })
            s.key to if (named) "${s.far ?: s.given} · $w" else w
        }
    }.toMap()
}

/** A chat's project among those of [projectNames]. */
fun projectKey(c: Chat): String = c.machine + "#" + c.home

/** Where a chat is from, as its row says it (App.where_from): its worktree's
 *  branch, else its folder's name; before it its machine's name when [machine] is given. */
fun whereFrom(c: Chat, machine: String?): String {
    val w = c.branch.ifEmpty { folderName(c.cwd) }
    return if (machine == null) w else "$machine · $w"
}

/** What a row's second line says of where its chat is from (row_meta): nothing unless the
 *  arrangement shows it; a worktree's branch, or every chat's folder once the list holds chats of
 *  more than one start ([many]). A subagent on another machine always says which. A chat whose worktree is gone says Removed ([gone], App.folder_gone). */
fun rowPlace(c: Chat, a: Arrangement, many: Boolean, machine: String?, gone: Boolean = false): String = when {
    !a.showPlace -> ""
    gone -> "Removed"
    c.branch.isEmpty() && !many && !c.far -> ""
    else -> whereFrom(c, if (c.far) Remote.of(c.cwd)?.name else machine)
}

/** Chats in the list's order, newest first: by when each started for Created, else by when each was
 *  last active; ties by the order they were made in, the last made first (App.sorted). */
fun sortedChats(chats: List<Chat>, a: Arrangement, now: Instant = Instant.now()): List<Chat> =
    chats.asReversed().sortedByDescending { if (a.created) it.begun(now) else it.touched(now) }

/** The list as it shows: its chats in order under the labels of their groups, a label where its
 *  first chat falls, so a group is never split (App.shelves, App.shelf_of). [model] names a chat's
 *  model, [place] where it is from. */
fun shelves(chats: List<Chat>, a: Arrangement, model: (Chat) -> String, place: (Chat) -> String, now: Instant = Instant.now()): List<Pair<String, List<Chat>>> =
    sortedChats(chats, a, now).groupBy { c ->
        when (a.group) {
            Arrangement.Group.None -> ""
            Arrangement.Group.Model -> model(c).ifEmpty { "Default model" }
            Arrangement.Group.Place -> place(c)
            Arrangement.Group.Date -> dayGroup(if (a.created) c.begun(now) else c.touched(now), now)
        }
    }.toList()

/** The chat list's group for a chat last active (or started) at [at] (sidebar/chat_list.blood's day_group):
 *  Today, Yesterday, Previous 7 days, Previous 30 days, a month of the last twelve, then the year. */
fun dayGroup(at: Instant, now: Instant = Instant.now(), zone: ZoneId = ZoneId.systemDefault()): String {
    val d = at.atZone(zone).toLocalDate()
    val t = now.atZone(zone).toLocalDate()
    val back = ChronoUnit.DAYS.between(d, t)
    val month = d.month.getDisplayName(TextStyle.FULL, Locale.ENGLISH)
    return when {
        back <= 0 -> "Today"
        back == 1L -> "Yesterday"
        back <= 7 -> "Previous 7 days"
        back <= 30 -> "Previous 30 days"
        (t.year - d.year) * 12 + t.monthValue - d.monthValue >= 12 -> "${d.year}"
        d.year == t.year -> month
        else -> "$month ${d.year}"
    }
}
