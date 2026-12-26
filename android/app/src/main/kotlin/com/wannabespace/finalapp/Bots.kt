package com.wannabespace.finalapp

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.wannabespace.finalapp.kit.BotState
import com.wannabespace.finalapp.kit.Chat
import com.wannabespace.finalapp.kit.FOLDERS_MAX
import com.wannabespace.finalapp.kit.FolderOp
import com.wannabespace.finalapp.kit.Project
import com.wannabespace.finalapp.kit.botOpening
import com.wannabespace.finalapp.kit.botWords
import com.wannabespace.finalapp.kit.folderName
import com.wannabespace.finalapp.kit.foldersLabel
import com.wannabespace.finalapp.kit.kidDetail
import com.wannabespace.finalapp.kit.kidState
import com.wannabespace.finalapp.kit.kidsLabel
import com.wannabespace.finalapp.kit.kidsNow
import com.wannabespace.finalapp.kit.mayMove
import com.wannabespace.finalapp.kit.timersLabel
import java.time.LocalDate

/** The Bots section with none in it. */
@Composable
internal fun BotHint(make: () -> Unit) {
    ListRow("New Bot", Modifier.tap(onClick = make), "person.crop.circle", "Lasts, and starts chats of its own")
}

/** A bot in the list: the chat row with its avatar before both lines, its name and status slot, then its
 *  model and its state where a chat says its time. */
@Composable
internal fun BotRow(bot: Chat, project: Project, rename: () -> Unit, open: () -> Unit) {
    var menu by remember { mutableStateOf(false) }
    val (st, n) = project.botState(bot)
    Box {
        Row(Modifier.tap(hold = { menu = true }, onClick = open).fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = Space.inset, vertical = 8.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
            Avatar(bot.seed, 24.dp)
            Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(bot.title, Modifier.weight(1f), Ink.fg, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.row)
                    Status(bot)
                }
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Mark(bot.agent.symbol)
                    Text(project.label(bot), Modifier.weight(1f, fill = false), Ink.muted, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.secondary)
                    Text(botWords(st, n), color = if (st == BotState.Failed) Ink.destructive else if (st == BotState.NeedsYou) Ink.fg else Ink.muted, maxLines = 1, style = Face.secondary)
                }
            }
        }
        Menu(menu, { menu = false }, listOf(Choice("Rename", "pencil", act = rename), Choice("Archive", "archivebox") { project.archive(bot.id) }))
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
        if (kids.isNotEmpty()) Strip("Agents", kids, { open(Opened.Agents) }) { if (kids.endsWith(" working")) Spinner() else Mark("person.2", side = 14.dp) }
    }
}

@Composable
private fun Strip(said: String, label: String, open: () -> Unit, mark: @Composable () -> Unit) {
    Row(Modifier.semantics(mergeDescendants = true) { contentDescription = "$said: $label" }.tap(onClick = open).height(40.dp).padding(horizontal = 8.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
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
    Sheet(project.kidsLabel(bot).ifEmpty { "Agents" }.replaceFirstChar { it.uppercaseChar() }, done) {
        if (kids.isEmpty()) Text("It has started nothing yet", Modifier.fillMaxWidth().padding(48.dp), Ink.muted, textAlign = TextAlign.Center, style = Face.line)
        LazyColumn(Modifier.fillMaxWidth().padding(horizontal = Space.inset), contentPadding = PaddingValues(bottom = 24.dp)) {
            items(kids, { it.id }) { k ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    val detail = project.kidDetail(k)
                    Row(
                        Modifier.weight(1f).semantics(mergeDescendants = true) { contentDescription = listOf(k.title, k.kidState, detail).filter { it.isNotEmpty() }.joinToString(", ") }
                            .tap(label = "Open it; a message there steers it") { open(k.id) }.heightIn(min = 56.dp).padding(horizontal = 8.dp),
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
            // Its own folder, what it keeps across its contexts, as its server counts it.
            if (!bot.blank) item {
                ListRow("Its own folder", Modifier, "tray.full", if (bot.keptFiles == 0) "Nothing yet" else "${bot.keptFiles} ${if (bot.keptFiles == 1) "file" else "files"} · ${sizeWords(bot.keptBytes)}")
            }
            item {
                Text(
                    if (bot.mayMove) "A new first folder starts it fresh there: its transcript, notes and agents stay." else "It works now: its first folder can change once its turn ends.",
                    Modifier.padding(12.dp), Ink.muted, style = Face.micro,
                )
            }
        }
    }
    if (adding) FolderBrowser(project.machine, { adding = false }) { project.botFolder(id, FolderOp.Add, it) }
    first?.let { p ->
        Ask("Make ${folderName(p)} the first folder?", if (bot.blank) "Its turns will run there." else "${bot.bot}'s turns run there from now on, in a fresh session.", "Make First", { first = null }) { project.botFolder(id, FolderOp.First, p) }
    }
    removing?.let { p ->
        Ask("Remove ${folderName(p)} from ${bot.bot}'s folders?", "The folder itself stays as it is.", "Remove", { removing = null }, true) { project.botFolder(id, FolderOp.Remove, p) }
    }
}

/** A size as the window says it (size_words in bots.blood): "812 bytes", "4 KB", "1.2 MB". */
internal fun sizeWords(b: Long): String {
    if (b < 1024) return if (b == 1L) "1 byte" else "$b bytes"
    if (b < 1024 * 1024) return "${(b + 512) / 1024} KB"
    val tenths = (b * 10 + 512 * 1024) / (1024 * 1024)
    return "${tenths / 10}.${tenths % 10} MB"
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
                Row(Modifier.heightIn(min = 56.dp), verticalAlignment = Alignment.CenterVertically) {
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

/** A new bot before its first message: its avatar and Shuffle, its name, its standing instructions for
 *  its notes, where it lives, and what it does. */
@Composable
internal fun BotSheet(project: Project, bot: Chat) {
    val notes = project.botNotes[bot.id] ?: ""
    var folders by remember { mutableStateOf(false) }
    val box = Modifier.background(Ink.input, Notched()).border(1.dp, Ink.hairline, Notched()).padding(12.dp)
    fun draw() = project.shuffle(bot.id, freshSeed())
    Column(Modifier.widthIn(max = 420.dp), Arrangement.spacedBy(6.dp)) {
        Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
            Box(Modifier.semantics { contentDescription = "Draw a new avatar" }.tap(onClick = ::draw).padding(8.dp)) { Avatar(bot.seed, 64.dp) }
            FinalButton("Shuffle", ButtonKind.Ghost, small = true, onClick = ::draw)
        }
        Text("Name", color = Ink.muted, style = Face.micro)
        Field(bot.bot, { project.nameBot(bot.id, it) }, "Bot name", box, style = Face.text(17, FontWeight.Medium))
        Text("Standing instructions", Modifier.padding(top = 4.dp), Ink.muted, style = Face.micro)
        Field(notes, { project.botNotes = project.botNotes + (bot.id to it) }, "Optional: how it works, what it knows", box, 4, Face.line)
        Text("Kept in its own notes file, which the bot reads and rewrites itself.", color = Ink.muted, style = Face.micro)
        val place = project.machine.name + " · " + bot.foldersLabel
        Row(Modifier.semantics(mergeDescendants = true) { contentDescription = "Folders: $place" }.tap { folders = true }.heightIn(min = 44.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
            Mark("server.rack")
            Text(place, Modifier.weight(1f, fill = false), Ink.muted, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.secondary)
            Mark("chevron.right")
        }
        // Its opening: a reply of its own, its face beside its words, so the composer under it reads as
        // the answer.
        Row(Modifier.padding(top = 12.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(8.dp)) {
            Avatar(bot.seed, 24.dp)
            Text(botOpening(bot, project.machine.name, notes), color = Ink.fg, style = Face.reply)
        }
    }
    if (folders) FoldersSheet(project, bot.id) { folders = false }
}
