package com.wannabespace.finalapp

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyItemScope
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.wannabespace.finalapp.kit.Arrangement as Arranged
import com.wannabespace.finalapp.kit.Chat
import com.wannabespace.finalapp.kit.heldWords
import com.wannabespace.finalapp.kit.LinkState
import com.wannabespace.finalapp.kit.Project
import com.wannabespace.finalapp.kit.ago
import com.wannabespace.finalapp.kit.containsFolded
import com.wannabespace.finalapp.kit.duration
import com.wannabespace.finalapp.kit.inWorktree
import com.wannabespace.finalapp.kit.isBot
import com.wannabespace.finalapp.kit.manyMachines
import com.wannabespace.finalapp.kit.manyStarts
import com.wannabespace.finalapp.kit.rowPlace
import com.wannabespace.finalapp.kit.shelves
import com.wannabespace.finalapp.kit.under
import com.wannabespace.finalapp.kit.projectKey
import com.wannabespace.finalapp.kit.projectNames
import com.wannabespace.finalapp.kit.whereFrom
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/** A project's chats (the Mac's sidebar): newest first, each with its status or how long ago it was last
 *  active; search, rename, archive, and the Archived section at the foot. */
@Composable
internal fun ChatsScreen(project: Project) {
    val machine = project.machine
    var find by rememberSaveable { mutableStateOf("") }
    var archived by rememberSaveable { mutableStateOf(false) }
    var renaming by remember { mutableStateOf<Chat?>(null) }
    var making by remember { mutableStateOf(false) }
    val a = AppModel.arranged
    val listed = project.listed
    val many = manyStarts(listed)
    val found = listed.filter { project.matches(it, find) }
    val names = projectNames(found) { null }
    val groups = shelves(found, a, { project.label(it) }, { names[projectKey(it)] ?: "" })
    val worktrees = project.chats.filter { it.inWorktree }.map { it.cwd }.toSet()
    // Which of the rows' worktrees are gone, asked once for all of them (Script.goneAll).
    LaunchedEffect(worktrees) { machine.lookGone(worktrees.toList()) }
    LaunchedEffect(find) { project.search(find) }
    fun open(id: String) { AppModel.path.add(Route.OnChat(project.address, id)) }
    fun newBot() = open(project.newBot(freshSeed()))
    fun row(c: Chat, scope: LazyListScope, under: Boolean = false) = scope.item((if (under) "under " else "") + c.id) {
        ChatRow(c, project.label(c), a, rowPlace(c, a, many, null, c.cwd in machine.gone), project.needsYou(c), moves(find).padding(start = if (under) 34.dp else 0.dp), chatChoices(project, c) { renaming = c }, project.foundIn(c, find)) {
            if (c.archived) project.unarchive(c.id)
            open(c.id)
        }
    }

    Page({ Title(project.name, machine.name) }, AppModel::back, actions = {
        ArrangeMenu()
        Box {
            IconButton("square.and.pencil", "New chat or agent", Ink.fg) { making = true }
            Menu(making, { making = false }, listOf(Choice("New Chat", "square.and.pencil") { open(project.newID()) }, Choice("New Agent", "person.crop.circle") { newBot() }))
        }
    }) {
        LazyColumn(Modifier.fillMaxSize().imePadding().padding(horizontal = Space.inset), contentPadding = foot()) {
            item { Search(find, { find = it }, "Search chats", Modifier.padding(bottom = 8.dp)) }
            if (project.state != LinkState.Joined) item { LinkNote(project.state, machine) { project.retry() } }
            // What the server's start did to its store, till it is closed.
            if (project.note.isNotEmpty()) item { AlertCard("${machine.name}'s chats", project.note, info = true) { FinalButton("Close", small = true) { project.closeNote() } } }
            val bots = project.bots.filter { project.matches(it, find) }
            if (find.isBlank() || bots.isNotEmpty()) {
                // Bots come first: each with what it started under it once the person opens it (under).
                item { SectionLabel("Agents", Modifier.padding(horizontal = Space.inset)) { IconButton("plus", "New agent", side = Tall.mini, scale = 1f, onClick = ::newBot) } }
                if (project.bots.isEmpty()) item { BotHint(::newBot) }
                for (b in bots) {
                    item(b.id) { Box(moves(find)) { BotRow(b, project, { renaming = b }) { open(b.id) } } }
                    if (b.id in AppModel.unfolded) for (k in project.under(b.id)) row(k, this, under = true)
                }
            }
            for ((name, chats) in groups) {
                if (name.isNotEmpty()) item("label $name") { SectionLabel(name, moves(find).padding(horizontal = Space.inset).padding(top = 8.dp)) }
                for (c in chats) row(c, this)
            }
            if (project.ready && project.chats.isEmpty()) item {
                Column(Modifier.fillMaxWidth().padding(vertical = 48.dp), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
                    Sunrise(Modifier.size(200.dp, 70.dp))
                    Text("No chats here yet", color = Ink.muted, style = Face.line)
                    FinalButton("New Chat", ButtonKind.Primary) { open(project.newID()) }
                }
            }
            val away = project.archived
            if (find.isNotBlank() && project.chats.isNotEmpty() && bots.isEmpty() && found.isEmpty() && away.none { project.matches(it, find) } && !project.looking(find)) noneFound(find)
            if (away.isNotEmpty()) {
                val shown = archived || find.isNotBlank()
                item("archived") {
                    SectionLabel("Archived, ${away.size}", moves(find).padding(top = 8.dp).tap(label = if (shown) "Hide them" else "Show them") { archived = !archived }.padding(horizontal = Space.inset)) {
                        Mark(if (shown) "chevron.down" else "chevron.right")
                    }
                }
                if (shown) for (c in away.filter { project.matches(it, find) }) row(c, this)
            }
        }
    }
    renaming?.let { c -> RenameDialog(c.title, c.isBot, { renaming = null }) { project.rename(c.id, it) } }
}

/** What a search says in place of a list with nothing in it, the typed cut before its closing quote. */
private fun LazyListScope.noneFound(find: String) = item {
    Text("Nothing for “${find.trim()}”", Modifier.fillMaxWidth().padding(48.dp), Ink.muted, maxLines = 1, overflow = TextOverflow.MiddleEllipsis, textAlign = TextAlign.Center, style = Face.line)
}

/** A row of a list that comes, goes and changes places moving; what a search finds is there at once. */
private fun LazyItemScope.moves(find: String): Modifier = if (find.isNotBlank()) Modifier else Modifier.animateItem()

/** What a chat's row offers held. */
private fun chatChoices(p: Project, c: Chat, rename: () -> Unit): List<Choice> = listOfNotNull(
    if (p.canResume(c.id)) Choice("Continue", "play.fill") { p.resume(c.id) } else null,
    Choice("Rename", "pencil", act = rename),
    if (c.archived) Choice("Unarchive", "arrow.uturn.backward") { p.unarchive(c.id) } else Choice("Archive", "archivebox") { p.archive(c.id) },
)

/** One chat in the list, two lines (the Mac's chat_row): the title with its status slot at the end, then
 *  what the arrangement shows of the model, the time and the place it is from ([place], "" when the row
 *  does not say it). [needsYou]: its last turn ended asking the person, who has not answered, which the time says.
 *  [found]: the line a search found it in, in place of the second (Project.foundIn). */
@Composable
internal fun ChatRow(chat: Chat, model: String, a: Arranged, place: String, needsYou: Boolean, modifier: Modifier = Modifier, held: List<Choice> = emptyList(), found: String = "", open: () -> Unit) {
    var menu by remember { mutableStateOf(false) }
    // No model inside a model's own group (row_meta).
    val showsModel = a.showModel && a.group != Arranged.Group.Model
    Box(modifier) {
        Column(
            Modifier.tap(hold = if (held.isEmpty()) null else ({ menu = true }), onClick = open).fillMaxWidth().heightIn(min = Space.tall).padding(horizontal = Space.inset, vertical = 8.dp),
            Arrangement.spacedBy(3.dp, Alignment.CenterVertically),
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(chat.title, Modifier.weight(1f), Ink.fg, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.row)
                Status(chat)
            }
            if (found.isNotEmpty()) Text(found, color = Ink.muted, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.secondary)
            else if (showsModel || a.showTime || place.isNotEmpty()) Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                if (showsModel) {
                    Mark(chat.agent.symbol)
                    Text(model, Modifier.weight(1f, fill = false), Ink.muted, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.secondary)
                }
                val waits = chat.heldWords(now(30_000))
                if (waits != null) Text(waits, color = Ink.muted, maxLines = 1, style = Face.secondary.digits)
                else if (a.showTime) {
                    val t = now(if (chat.busy) 1000 else 30_000)
                    val since = chat.since
                    val time = if (chat.busy && since != null) duration(Duration.between(since, t).toMillis()) else chat.active?.let { ago(it, t) } ?: ""
                    if (needsYou) Text("Needs you", color = Ink.fg, maxLines = 1, style = Face.secondary)
                    if (time.isNotEmpty()) Text(if (needsYou) "· $time" else time, color = Ink.muted, maxLines = 1, style = Face.secondary.digits)
                }
                if (place.isNotEmpty()) {
                    Mark(if (place == "Removed") "folder.badge.minus" else if (chat.branch.isEmpty()) "folder" else "arrow.triangle.branch")
                    Text(place, Modifier.weight(1f, fill = false), Ink.muted, maxLines = 1, overflow = TextOverflow.MiddleEllipsis, style = Face.secondary)
                }
            }
        }
        // The row's menu says when exactly.
        val exactly = listOfNotNull(chat.active?.let { "Last active " + exact(it) }, chat.started?.let { "Started " + exact(it) }).joinToString("\n")
        Menu(menu, { menu = false }, held, exactly)
    }
}

/** "Today at 14:05", "Dec 20 at 09:12". */
private fun exact(at: Instant): String {
    val d = at.atZone(ZoneId.systemDefault())
    val today = LocalDate.now()
    val day = when {
        d.toLocalDate() == today -> "Today"
        d.toLocalDate() == today.minusDays(1) -> "Yesterday"
        else -> d.format(DateTimeFormatter.ofPattern(if (d.year == today.year) "MMM d" else "MMM d, yyyy", Locale.US))
    }
    return day + d.format(DateTimeFormatter.ofPattern(" 'at' HH:mm", Locale.US))
}

/** A chat's status slot: the spinner while it works, the done dot finished unseen, the failed mark. A
 *  chat that stops working settles through a dithered morph. */
@Composable
internal fun Status(chat: Chat) {
    val state = if (chat.busy) 0 else if (chat.failed) 2 else if (chat.stoppedShort) 4 else if (chat.unread) 1 else 3
    Box(Modifier.size(22.dp, 16.dp), Alignment.CenterEnd) {
        Stepped(state, Beat.morphSteps) { step, before ->
            if (step != null && before == 0 && state != 0) {
                Morph(Glyph.ring, if (state == 2) Glyph.failed else if (state == 1) Glyph.dot else Glyph.check, morphAt(step), if (state == 2) Ink.destructive else if (state == 1) Ink.done else Ink.muted, 1f)
            } else when (state) {
                0 -> Spinner()
                1 -> DoneDot()
                2 -> FailedMark()
                4 -> Bitmap(Glyph.stop, Ink.muted, 1.5f)
            }
        }
    }
}

/** The list's Group by, Sort by and Show, as the Mac's arrangement has them. */
@Composable
internal fun ArrangeMenu() {
    var open by remember { mutableStateOf(false) }
    val a = AppModel.arranged
    Box {
        IconButton("line.3.horizontal.decrease", "Group and sort chats", Ink.fg) { open = true }
        Menu(open, { open = false }, Arranged.Group.entries.map { g -> Choice(if (g == Arranged.Group.None) "No groups" else "Group by ${if (g == Arranged.Group.Place) "Project" else g.name}", picked = a.group == g) { AppModel.arrange(a.copy(group = g)) } } + listOf(
            Choice("Sort by Last Activity", picked = !a.created) { AppModel.arrange(a.copy(created = false)) },
            Choice("Sort by Created", picked = a.created) { AppModel.arrange(a.copy(created = true)) },
            Choice("Show Model", picked = a.showModel) { AppModel.arrange(a.copy(showModel = !a.showModel)) },
            Choice("Show Time", picked = a.showTime) { AppModel.arrange(a.copy(showTime = !a.showTime)) },
            Choice("Show Project", picked = a.showPlace) { AppModel.arrange(a.copy(showPlace = !a.showPlace)) },
        ))
    }
}

/** Every chat of every machine kept, in one list, newest first: each row says where it is from (its
 *  machine, then its worktree's branch or its folder), and opens in its own folder. */
@Composable
internal fun EverywhereScreen() {
    var find by rememberSaveable { mutableStateOf("") }
    val a = AppModel.arranged
    val links = AppModel.everywhere.values.sortedBy { it.machine.name }
    val hosts = links.associateBy { it.machine.id }
    val all = links.flatMap { p -> p.chats.filter { !it.archived && (it.isBot || p.plain(it)) } }
    val several = manyMachines(all)
    val many = manyStarts(all)
    fun on(c: Chat): String? = if (several) hosts[c.machine]?.machine?.name else null
    val found = all.filter { hosts[it.machine]?.matches(it, find) == true || containsFolded(whereFrom(it, on(it)), find.trim()) }
    LaunchedEffect(find) { for (p in links) p.search(find) }
    // Which of the rows' worktrees are gone: one call a machine (Script.goneAll).
    LaunchedEffect(all.filter { it.inWorktree }.map { it.id }.toSet()) { for (p in links) p.machine.lookGone(p.chats.filter { it.inWorktree }.map { it.cwd }) }
    Page({ Title("All Chats") }, AppModel::back, actions = { ArrangeMenu() }) {
        LazyColumn(Modifier.fillMaxSize().imePadding().padding(horizontal = Space.inset), contentPadding = foot()) {
            item { Search(find, { find = it }, "Search chats and places", Modifier.padding(bottom = 8.dp)) }
            // The links that are not in.
            items(links.filter { it.state != LinkState.Joined }) { p -> LinkNote(p.state, p.machine, Modifier.padding(bottom = 8.dp)) { p.retry() } }
            val names = projectNames(found) { on(it) }
            for ((name, chats) in shelves(found, a, { hosts[it.machine]?.label(it) ?: it.model }, { names[projectKey(it)] ?: "" })) {
                if (name.isNotEmpty()) item("label $name") { SectionLabel(name, moves(find).padding(horizontal = Space.inset).padding(top = 8.dp)) }
                items(chats, { it.machine + "#" + it.id }) { c ->
                    val p = hosts.getValue(c.machine)
                    ChatRow(c, p.label(c), a, rowPlace(c, a, many, on(c), c.cwd in p.machine.gone), p.needsYou(c), moves(find), found = p.foundIn(c, find)) { AppModel.open(p.machine.remote.at(c.home), c.id) }
                }
            }
            if (all.isEmpty() && links.all { it.state == LinkState.Joined }) item {
                Text("No chats on your machines yet", Modifier.fillMaxWidth().padding(48.dp), Ink.muted, textAlign = TextAlign.Center, style = Face.line)
            } else if (find.isNotBlank() && found.isEmpty() && links.none { it.looking(find) }) noneFound(find)
        }
    }
}
