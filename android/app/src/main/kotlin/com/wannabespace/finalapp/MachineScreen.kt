package com.wannabespace.finalapp

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.wannabespace.finalapp.kit.Disk
import com.wannabespace.finalapp.kit.Folders
import com.wannabespace.finalapp.kit.Kept
import com.wannabespace.finalapp.kit.LinkState
import com.wannabespace.finalapp.kit.Machine
import com.wannabespace.finalapp.kit.ProjectAt
import com.wannabespace.finalapp.kit.SSHFailure
import com.wannabespace.finalapp.kit.bytesWords
import com.wannabespace.finalapp.kit.diskWords
import com.wannabespace.finalapp.kit.folderName
import com.wannabespace.finalapp.kit.heldAbout
import com.wannabespace.finalapp.kit.heldName
import com.wannabespace.finalapp.kit.overShort
import com.wannabespace.finalapp.kit.trouble
import kotlinx.coroutines.launch

/** A machine: the folders its server has chats in, those opened here before, and Open Folder. */
@Composable
internal fun MachineScreen(machine: Machine) {
    val scope = rememberCoroutineScope()
    var browsing by remember { mutableStateOf(false) }
    var storage by remember { mutableStateOf(false) }
    var asking by remember { mutableStateOf(false) }
    val disk = AppModel.disks[machine.id]
    suspend fun load() { asking = true; machine.loadProjects(); asking = false }
    LaunchedEffect(machine) {
        AppModel.measure(machine)
        load()
    }
    // The server's folders, then those opened from here that have no chats yet.
    val listed = machine.projects ?: emptyList()
    val rows = listed + (AppModel.kept.firstOrNull { it.address == machine.id }?.projects ?: emptyList()).filter { p -> listed.none { it.path == p } }.map { ProjectAt(it, 0) }
    val every = AppModel.everywhere[machine.id]
    val open = AppModel.projects.values.filter { it.machine.id == machine.id }
    Page({ Title(machine.name) }, AppModel::back) {
        PullToRefreshBox(asking && machine.projects != null, { scope.launch { load() } }, Modifier.fillMaxSize()) {
            LazyColumn(Modifier.fillMaxSize().padding(horizontal = Space.inset), contentPadding = foot()) {
                item { LinkNote(machine.state, machine, Modifier.padding(bottom = 8.dp)) { scope.launch { load() } } }
                AppModel.kept.firstOrNull { it.address == machine.id && it.by.isNotEmpty() }?.let { k ->
                    item {
                        AlertCard("Added by ${Kept.name(k.by)}: ${k.name}", if (k.through.isEmpty()) "" else "Reached through ${Kept.name(k.by)}, while it is awake.", info = true) {
                            FinalButton("Remove", ButtonKind.Outline, small = true) { AppModel.back(); AppModel.forget(machine.id) }
                        }
                    }
                }
                item { SectionLabel("Projects", Modifier.padding(horizontal = Space.inset)) }
                if (machine.projects == null && machine.state == LinkState.Idle) item { Busy("Asking ${machine.name}…", Modifier.padding(horizontal = Space.inset, vertical = 10.dp)) }
                items(rows, { it.path }) { p ->
                    val chats = if (p.chats == 0) "" else if (p.chats == 1) "1 chat" else "${p.chats} chats"
                    val dir = p.path.substringBeforeLast('/')
                    ListRow(folderName(p.path), Modifier.tap { AppModel.path.add(Route.OnProject(machine.remote.at(p.path))) }, "folder", listOf(chats, dir).filter { it.isNotEmpty() }.joinToString(" · ")) {
                        // What works or ended unseen there, as a chat's status slot shows it.
                        NewsMark(AppModel.news(open.filter { it.path == p.path }.flatMap { it.chats } + (every?.chats ?: emptyList()).filter { it.home == p.path }, open.flatMap { it.elsewhere }.filter { it.within(p.path) }))
                        Mark("chevron.right")
                    }
                }
                item { ListRow("Open Folder on ${machine.name}…", Modifier.tap { browsing = true }, "folder.badge.plus") }
                if (disk != null) item {
                    // What Final keeps there and the disk's free room, which opens what each part is.
                    val over = disk.overs.firstOrNull()
                    SectionLabel("Storage", Modifier.padding(horizontal = Space.inset).padding(top = 16.dp))
                    Row(
                        Modifier.tap(label = "List what Final keeps on ${machine.name}") { storage = true }.fillMaxWidth().heightIn(min = Space.tall).padding(horizontal = 12.dp),
                        Arrangement.spacedBy(10.dp), Alignment.CenterVertically,
                    ) {
                        Mark("externaldrive", if (over == null) Ink.muted else Ink.destructive, side = 20.dp)
                        Column(Modifier.weight(1f)) {
                            Text(diskWords(disk), color = Ink.fg, style = Face.row)
                            if (over != null) Text(overShort(over) + if (over.key == "free") "" else ", too large", color = Ink.destructive, style = Face.secondary)
                        }
                        Mark("chevron.right")
                    }
                }
            }
        }
    }
    if (storage && disk != null) StorageSheet(machine.name, disk) { storage = false }
    if (browsing) FolderBrowser(machine, { browsing = false }) { AppModel.path.add(Route.OnProject(machine.remote.at(it))) }
}

/** What Final keeps on a machine, read-only: the disk's free room, then each part with what it is and
 *  its size, the parts too large marked. The phone clears nothing, and says where that is done. */
@Composable
private fun StorageSheet(name: String, disk: Disk, done: () -> Unit) {
    Sheet("Final on $name", done) {
        LazyColumn(Modifier.padding(horizontal = Space.column), contentPadding = PaddingValues(bottom = 16.dp)) {
            if (disk.total > 0) item { Part("Free on the disk", "Of ${bytesWords(disk.total)} in all", disk.free, if (disk.low) "Nearly full" else "") }
            items(disk.rows, { it.key }) { h -> Part(heldName(h.key), heldAbout(h.key), h.bytes, if (disk.tooLarge(h.key, h.bytes)) "Too large" else "") }
            item {
                Text("Archiving a chat frees no space. Nothing is cleared from this phone: Final on a Mac clears that Mac's picture copies and server log.", Modifier.padding(top = 8.dp), Ink.muted, style = Face.micro)
            }
        }
    }
}

/** One part: its name and what it is, its size at the end, and [warn] when it warns. */
@Composable
private fun Part(name: String, about: String, size: Long, warn: String) {
    Row(Modifier.fillMaxWidth().padding(vertical = 8.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(10.dp)) {
        Column(Modifier.weight(1f)) {
            Text(name, color = Ink.fg, style = Face.row)
            Text(about, color = Ink.muted, style = Face.secondary)
        }
        Column(horizontalAlignment = Alignment.End) {
            Text(bytesWords(size), color = if (warn.isEmpty()) Ink.fg else Ink.destructive, style = Face.line.digits)
            if (warn.isNotEmpty()) Text(warn, color = Ink.destructive, style = Face.micro)
        }
    }
}

/** The folders on a machine, a level at a time: a folder goes into it, Open makes it the project. */
@Composable
internal fun FolderBrowser(machine: Machine, done: () -> Unit, open: (String) -> Unit) {
    val stack = remember { mutableStateListOf("") }
    val path = stack.last()
    var find by remember(path) { mutableStateOf("") }
    val level by produceState<Result<Folders>?>(null, path) {
        value = null
        value = try { Result.success(machine.folders(path)) } catch (e: SSHFailure) { Result.failure(e) }
    }
    val at = level?.getOrNull()?.at ?: ""
    fun take(p: String) { done(); open(p) }
    Sheet(if (at.isEmpty()) machine.name else folderName(at), done) {
        BackHandler(stack.size > 1) { stack.removeAt(stack.lastIndex) }
        Search(find, { find = it }, "Narrow, or type a /path", Modifier.padding(horizontal = Space.column)) { if (find.startsWith("/")) take(find) }
        LazyColumn(Modifier.fillMaxWidth().heightIn(min = 320.dp).padding(horizontal = Space.inset), contentPadding = PaddingValues(vertical = 8.dp)) {
            if (stack.size > 1) item { ListRow("Up a level", Modifier.tap { stack.removeAt(stack.lastIndex) }, "chevron.left") }
            level?.exceptionOrNull()?.let { e -> item { AlertCard(trouble(e.message ?: "", machine.name)) } }
            if (at.isNotEmpty()) item { ListRow("Open ${folderName(at)}", Modifier.tap { take(at) }, "arrow.right.circle", at) }
            item { SectionLabel("Folders", Modifier.padding(horizontal = Space.inset), rule = false) }
            if (level == null) item { Busy("Listing…", Modifier.padding(horizontal = Space.inset, vertical = 10.dp)) }
            items((level?.getOrNull()?.folders ?: emptyList()).filter { find.startsWith("/") || it.contains(find, ignoreCase = true) }) { f ->
                ListRow(f, Modifier.tap { stack.add((if (at == "/") "" else at) + "/" + f) }, "folder") { Mark("chevron.right") }
            }
        }
    }
}
