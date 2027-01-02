package com.wannabespace.finalapp

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.wannabespace.finalapp.kit.BotState
import com.wannabespace.finalapp.kit.Chat
import com.wannabespace.finalapp.kit.FOLDERS_MAX
import com.wannabespace.finalapp.kit.FolderOp
import com.wannabespace.finalapp.kit.How
import com.wannabespace.finalapp.kit.Item
import com.wannabespace.finalapp.kit.Project
import com.wannabespace.finalapp.kit.botOpening
import com.wannabespace.finalapp.kit.botWords
import com.wannabespace.finalapp.kit.carried
import com.wannabespace.finalapp.kit.duration
import com.wannabespace.finalapp.kit.folderName
import com.wannabespace.finalapp.kit.foldersLabel
import com.wannabespace.finalapp.kit.go
import com.wannabespace.finalapp.kit.kidDetail
import com.wannabespace.finalapp.kit.kidNow
import com.wannabespace.finalapp.kit.kidOn
import com.wannabespace.finalapp.kit.kidState
import com.wannabespace.finalapp.kit.kidsFrom
import com.wannabespace.finalapp.kit.kidsLabel
import com.wannabespace.finalapp.kit.kidsNow
import com.wannabespace.finalapp.kit.kidsSum
import com.wannabespace.finalapp.kit.kidsWaiting
import com.wannabespace.finalapp.kit.mayMove
import com.wannabespace.finalapp.kit.noWays
import com.wannabespace.finalapp.kit.timersLabel
import com.wannabespace.finalapp.kit.under
import com.wannabespace.finalapp.kit.waysOn
import java.time.LocalDate

/** The Bots section with none in it. */
@Composable
internal fun BotHint(make: () -> Unit) {
    ListRow("New Agent", Modifier.tap(onClick = make), "person.crop.circle", "Lasts, and starts subagents")
}

/** A bot in the list: the chat row with its avatar before both lines, its name and status slot, then its
 *  model and its state where a chat says its time. */
@Composable
internal fun BotRow(bot: Chat, project: Project, rename: () -> Unit, open: () -> Unit) {
    var menu by remember { mutableStateOf(false) }
    val (st, n) = project.botState(bot)
    // Its subagents are shut under it until the person opens them; shut, the row says what needs the person in them.
    val under = project.under(bot.id).isNotEmpty()
    val opened = bot.id in AppModel.unfolded
    val (news, failed) = if (opened) "" to false else project.carried(bot.id)
    Box {
        Row(Modifier.semantics { if (under) stateDescription = if (opened) "Expanded" else "Collapsed" }.tap(hold = { menu = true }, onClick = open).fillMaxWidth().heightIn(min = Space.tall).padding(horizontal = Space.inset, vertical = 8.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
            Avatar(bot.seed, 24.dp)
            Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(bot.title, Modifier.weight(1f), Ink.fg, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.row)
                    if (under) IconButton(if (opened) "chevron.down" else "chevron.right", if (opened) "Hide subagents" else "Show subagents", side = Tall.mini, scale = 1f) { AppModel.fold(bot.id) }
                    if (failed && !bot.busy && st != BotState.NeedsYou) Box(Modifier.size(22.dp, 16.dp), Alignment.CenterEnd) { FailedMark() } else Status(bot)
                }
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    // The model gives way to what needs the person.
                    if (news.isEmpty()) {
                        Mark(bot.agent.symbol)
                        Text(project.label(bot), Modifier.weight(1f, fill = false), Ink.muted, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.secondary)
                    }
                    Text(if (news.isEmpty()) botWords(st, n) else if (st == BotState.Idle) news else "${botWords(st, n)} · $news", overflow = TextOverflow.Ellipsis, color = if (st == BotState.Failed) Ink.destructive else if (st == BotState.NeedsYou) Ink.fg else Ink.muted, maxLines = 1, style = Face.secondary)
                }
            }
        }
        Menu(menu, { menu = false }, listOfNotNull(if (project.canResume(bot.id)) Choice("Continue", "play.fill") { project.resume(bot.id) } else null, Choice("Rename", "pencil", act = rename), Choice("Archive", "archivebox") { project.archive(bot.id) }))
    }
}

/** A bot's title strip under the bar: its folders, its schedules and what it has at work, each a quiet
 *  chip that opens its list; nothing of one that has nothing to say. */
@Composable
internal fun BotStrip(project: Project, bot: Chat, open: (Opened) -> Unit) {
    val timers = bot.timersLabel(LocalDate.now().toString())
    val kids = project.kidsLabel(bot.id)
    Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = Space.inset), Arrangement.spacedBy(4.dp)) {
        Strip("Folders", bot.foldersLabel, { open(Opened.Folders) }) { Mark("folder", side = 14.dp) }
        if (timers.isNotEmpty()) Strip("Schedules", timers, { open(Opened.Timers) }) { Mark("clock", side = 14.dp) }
        if (kids.isNotEmpty()) Strip("Subagents", kids, { open(Opened.Agents) }) { if (kids.endsWith(" working")) Spinner() else Mark("person.2", side = 14.dp) }
    }
}

@Composable
private fun Strip(said: String, label: String, open: () -> Unit, mark: @Composable () -> Unit) {
    Row(Modifier.semantics(mergeDescendants = true) { contentDescription = "$said: $label" }.tap(onClick = open).heightIn(min = Tall.control).padding(horizontal = 8.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
        mark()
        Text(label, color = Ink.muted, maxLines = 1, style = Face.secondaryStrong.digits)
    }
}

/** What a bot started: the chats at work, then those that ended unseen, then the rest; one row each, its
 *  mark, title, where it works, what it used and its last line. A tap opens one (a message there steers
 *  it), and a working one has Stop. */
@Composable
internal fun AgentsSheet(project: Project, bot: String, done: () -> Unit, open: (String) -> Unit) {
    val kids = project.kidsNow(bot)
    val sum = project.spent(bot).totals
    Sheet(project.kidsLabel(bot).ifEmpty { "Subagents" }.replaceFirstChar { it.uppercaseChar() }, done) {
        if (kids.isEmpty()) Text("It has started nothing yet", Modifier.fillMaxWidth().padding(48.dp), Ink.muted, textAlign = TextAlign.Center, style = Face.line)
        LazyColumn(Modifier.fillMaxWidth().padding(horizontal = Space.inset), contentPadding = PaddingValues(bottom = 24.dp)) {
            items(kids, { it.id }) { k ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    val detail = project.kidDetail(k)
                    Row(
                        Modifier.weight(1f).semantics(mergeDescendants = true) { contentDescription = listOf(k.title, k.kidState, detail).filter { it.isNotEmpty() }.joinToString(", ") }
                            .tap(label = "Open it; a message there steers it") { open(k.id) }.heightIn(min = Space.tall).padding(horizontal = 8.dp),
                        Arrangement.spacedBy(8.dp), Alignment.CenterVertically,
                    ) {
                        Status(k)
                        Column(Modifier.weight(1f)) {
                            Text(k.title, color = Ink.fg, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.lineStrong)
                            if (detail.isNotEmpty()) Text(detail, color = if (k.failed) Ink.destructive else Ink.muted, maxLines = 2, overflow = TextOverflow.Ellipsis, style = Face.secondary)
                        }
                    }
                    if (k.busy) IconButton("stop.fill", "Stop ${k.title}") { project.interrupt(k.id) }
                }
            }
            if (sum.isNotEmpty()) item { Text("All together: $sum", Modifier.padding(12.dp), Ink.muted, style = Face.secondary.digits) }
        }
    }
}

/** The subagents an agent started here (chat/agent_notes.blood's kids_block), in one column: how they stand, and
 *  while any works, waits or asks a row each; once all ended, that one line, which a tap opens. */
@Composable
internal fun KidsBlock(project: Project, chat: String, item: Item, show: (String) -> Unit) {
    val kids = project.kidsFrom(item)
    if (kids.isEmpty()) return Text(item.text, color = Ink.muted, style = Face.secondary)
    val (sum, ended) = kidsSum(kids)
    var opened by remember { mutableStateOf(false) }
    val stay = LocalStay.current
    Column(Modifier.fillMaxWidth()) {
        Row((if (ended) Modifier.tap { stay(); opened = !opened } else Modifier).heightIn(min = Tall.control), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            Mark("person.2", side = 14.dp)
            Text("${if (kids.size == 1) "1 subagent" else "${kids.size} subagents"} · $sum", Modifier.weight(1f, fill = false), Ink.muted, style = Face.secondary.digits)
            if (ended) Mark(if (opened) "chevron.down" else "chevron.right", side = 10.dp)
        }
        // Subagents that wait for one limit: one line, and the ways on taken for all of them (kids_wait).
        if (!ended) for (g in project.kidsWaiting(chat, item, now(60_000))) key(g.kids[0].id) {
            val ways = project.waysOn(g.kids[0])
            Column(Modifier.padding(start = 22.dp, top = 4.dp, bottom = 4.dp), Arrangement.spacedBy(6.dp)) {
                Text(g.words, color = Ink.fg, style = Face.line.digits)
                val why = if (ways.isEmpty()) project.noWays(g.kids[0]) else ""
                if (why.isNotEmpty()) Text(why, color = Ink.muted, style = Face.secondary)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp), itemVerticalAlignment = Alignment.CenterVertically) {
                    FinalButton("Try Now", small = true) { project.go(g.kids, How.Go) }
                    for (w in ways) FinalButton(w.label, small = true) { project.go(g.kids, w.how, w.what) }
                    FinalButton("Stop Waiting", ButtonKind.Ghost, small = true) { project.go(g.kids, How.Stop) }
                }
            }
        }
        if (!ended || opened) for (k in kids) key(k.id) {
            // Its machine, when another than its agent's, on a line of its own: a long name would hide the news.
            val on = project.kidOn(k)
            val most = if (largest()) 3 else 1
            Row(
                Modifier.fillMaxWidth().semantics(mergeDescendants = true) { contentDescription = "${k.title}${if (on.isEmpty()) "" else " on $on"}, ${k.kidState}" }
                    .tap(label = "Open it") { show(k.id) }.heightIn(min = Space.tall).padding(vertical = 4.dp),
                Arrangement.spacedBy(8.dp),
            ) {
                Box(Modifier.padding(top = 2.dp)) { Mark(k.agent.symbol, side = 14.dp) }
                Column(Modifier.weight(1f)) {
                    val since = k.since
                    val time = if (k.busy && since != null) duration(java.time.Duration.between(since, now(1000)).toMillis()) else if (!k.busy && k.meter.ms >= 1000) duration(k.meter.ms) else ""
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(k.title, Modifier.weight(1f), Ink.fg, maxLines = most, overflow = TextOverflow.Ellipsis, style = Face.line)
                        if (time.isNotEmpty() && most == 1) Text(time, color = Ink.muted, maxLines = 1, style = Face.secondary.digits)
                        // Still: a spinner in each of sixteen would never let the eye rest.
                        if (k.busy) Bitmap(Glyph.ring, Ink.muted, 1f) else Status(k)
                    }
                    if (time.isNotEmpty() && most > 1) Text(time, color = Ink.muted, maxLines = 1, style = Face.secondary.digits)
                    if (on.isNotEmpty()) Text(on, color = Ink.muted, maxLines = most, overflow = TextOverflow.Ellipsis, style = Face.secondary)
                    if (k.kidNow.isNotEmpty()) Text(k.kidNow, color = if (k.kidState == "asking") Ink.fg else Ink.muted, maxLines = most, overflow = TextOverflow.Ellipsis, style = Face.secondary)
                    if (k.wrote.isNotEmpty()) Text(k.wrote, color = Ink.muted, maxLines = most, overflow = TextOverflow.Ellipsis, style = Face.secondary)
                }
            }
        }
    }
}

/** A bot's folders: the first, where its turns run, the others it works on, then its own folder with
 *  what it keeps there. */
@Composable
internal fun FoldersSheet(project: Project, id: String, done: () -> Unit) {
    val bot = project.chat(id) ?: return
    var adding by remember { mutableStateOf(false) }
    var first by remember { mutableStateOf<String?>(null) }
    var removing by remember { mutableStateOf<String?>(null) }
    val list = bot.places
    Sheet("Folders", done) {
        LazyColumn(Modifier.fillMaxWidth().padding(horizontal = Space.inset), contentPadding = PaddingValues(bottom = 24.dp)) {
            itemsIndexed(list) { i, p ->
                // A tap makes one the first, where its turns run.
                val row = if (i > 0 && bot.mayMove) Modifier.tap(label = "Make it the first folder") { first = p } else Modifier
                Row(verticalAlignment = Alignment.CenterVertically) {
                    ListRow(folderName(p), row.weight(1f), "folder", if (i == 0) "Its turns run here" else p, i == 0) { Check(i == 0) }
                    if (list.size > 1 && (i > 0 || bot.mayMove)) IconButton("minus.circle", "Remove ${folderName(p)}") { removing = p }
                }
            }
            if (list.size < FOLDERS_MAX) item { ListRow("Add Folder…", Modifier.tap { adding = true }, "folder.badge.plus") }
            item {
                Text(
                    if (bot.mayMove) "A new first folder begins a new session there, with a hand-over." else "It works now: its first folder can change once its turn ends.",
                    Modifier.padding(12.dp), Ink.muted, style = Face.micro,
                )
            }
        }
    }
    if (adding) FolderBrowser(project.machine, { adding = false }) { project.botFolder(id, FolderOp.Add, it) }
    first?.let { p ->
        Ask("Make ${folderName(p)} the first folder?", if (bot.blank) "Its turns will run there." else "${bot.bot}'s turns run there from now on, in a new session that starts with a hand-over.", "Make First", { first = null }) { project.botFolder(id, FolderOp.First, p) }
    }
    removing?.let { p ->
        Ask("Remove ${folderName(p)} from ${bot.bot}'s folders?", "The folder itself stays as it is.", "Remove", { removing = null }, true) { project.botFolder(id, FolderOp.Remove, p) }
    }
}

/** A bot's schedules: each one's task, how often in words where that is plain, and when next. The bot
 *  adds them (final schedule); a button removes one, and a refusal says the server's words. */
@Composable
internal fun Schedules(project: Project, id: String, done: () -> Unit) {
    val bot = project.chat(id) ?: return
    val today = LocalDate.now().toString()
    var removing by remember { mutableStateOf<Int?>(null) }
    Sheet("Schedules", done) {
        LazyColumn(Modifier.fillMaxWidth().padding(horizontal = Space.column), contentPadding = PaddingValues(bottom = 24.dp)) {
            project.refused[id]?.let { why -> item { AlertCard("Not removed", why) } }
            itemsIndexed(bot.schedules) { n, x ->
                Row(Modifier.heightIn(min = Space.tall), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}) {
                        Text(x.line, color = Ink.fg, maxLines = 2, overflow = TextOverflow.Ellipsis, style = Face.line)
                        Text(x.words(today), color = Ink.muted, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.secondary)
                    }
                    IconButton("trash", "Remove ${x.line}") { removing = n }
                }
            }
            item { Text("${bot.bot} sets its schedules itself.", Modifier.padding(vertical = 12.dp), Ink.muted, style = Face.micro) }
        }
    }
    removing?.let { n ->
        val x = bot.schedules.getOrNull(n) ?: return@let
        Ask("Remove “${x.line}”?", "It will not run again.", "Remove Schedule", { removing = null }, true) { project.unschedule(id, n) }
    }
}

/** A new bot before its first message: its avatar and Shuffle, its name, where it lives, and what it does. */
@Composable
internal fun BotSheet(project: Project, bot: Chat) {
    var folders by remember { mutableStateOf(false) }
    val box = Modifier.background(Ink.input, Notched()).border(1.dp, Ink.hairline, Notched()).heightIn(min = Tall.control).padding(horizontal = 12.dp)
    fun draw() = project.shuffle(bot.id, freshSeed())
    Column(Modifier.widthIn(max = 420.dp), Arrangement.spacedBy(6.dp)) {
        Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
            Box(Modifier.semantics { contentDescription = "Draw a new avatar" }.tap(onClick = ::draw).padding(8.dp)) { Avatar(bot.seed, 64.dp) }
            FinalButton("Shuffle", ButtonKind.Ghost, small = true, onClick = ::draw)
        }
        Text("Name", color = Ink.muted, style = Face.micro)
        Field(bot.bot, { project.nameBot(bot.id, it) }, "Agent name", box, style = Face.text(17, FontWeight.Medium))
        val place = project.machine.name + " · " + bot.foldersLabel
        Row(Modifier.semantics(mergeDescendants = true) { contentDescription = "Folders: $place" }.tap { folders = true }.heightIn(min = Tall.control), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
            Mark("server.rack")
            Text(place, Modifier.weight(1f, fill = false), Ink.muted, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.secondary)
            Mark("chevron.right")
        }
        // Its opening: a reply of its own, its face beside its words, so the composer under it reads as
        // the answer.
        Row(Modifier.padding(top = 12.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(8.dp)) {
            Avatar(bot.seed, 24.dp)
            Text(botOpening(bot, project.machine.name), color = Ink.fg, style = Face.reply)
        }
    }
    if (folders) FoldersSheet(project, bot.id) { folders = false }
}
