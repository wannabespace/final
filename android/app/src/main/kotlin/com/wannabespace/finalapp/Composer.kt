package com.wannabespace.finalapp

import android.Manifest
import android.content.ClipboardManager
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import com.wannabespace.finalapp.kit.Agent
import com.wannabespace.finalapp.kit.Chat
import com.wannabespace.finalapp.kit.Item
import com.wannabespace.finalapp.kit.Kept
import com.wannabespace.finalapp.kit.LinkState
import com.wannabespace.finalapp.kit.Meter
import com.wannabespace.finalapp.kit.Project
import com.wannabespace.finalapp.kit.SSHFailure
import com.wannabespace.finalapp.kit.Scan
import com.wannabespace.finalapp.kit.Script
import com.wannabespace.finalapp.kit.SlashAt
import com.wannabespace.finalapp.kit.SlashRow
import com.wannabespace.finalapp.kit.Yours
import com.wannabespace.finalapp.kit.attach
import com.wannabespace.finalapp.kit.behind
import com.wannabespace.finalapp.kit.changesSaid
import com.wannabespace.finalapp.kit.count
import com.wannabespace.finalapp.kit.detach
import com.wannabespace.finalapp.kit.folderName
import com.wannabespace.finalapp.kit.foldersLabel
import com.wannabespace.finalapp.kit.isBot
import com.wannabespace.finalapp.kit.modelByWords
import com.wannabespace.finalapp.kit.newTree
import com.wannabespace.finalapp.kit.queuedWords
import com.wannabespace.finalapp.kit.readYours
import com.wannabespace.finalapp.kit.readableName
import com.wannabespace.finalapp.kit.scanChanges
import com.wannabespace.finalapp.kit.slashAt
import com.wannabespace.finalapp.kit.slashOn
import com.wannabespace.finalapp.kit.slashRows
import com.wannabespace.finalapp.kit.splitLevel
import com.wannabespace.finalapp.kit.withoutSlash
import java.io.File
import kotlinx.coroutines.launch

/** The composer: one surface at the transcript's foot (or centred in an empty chat). The draft is kept
 *  per chat; images come from the library, the camera or a paste; @ names a file; while the agent works
 *  what is sent waits in the queue; the button is send, or stop while the agent works and nothing is
 *  typed. [command]: a / command the chat's screen does. [gone]: its folder is gone, so nothing is sent
 *  there and the draft stays for Continue. */
@Composable
internal fun Composer(project: Project, id: String, open: (Opened) -> Unit, centered: Boolean, command: (SlashRow) -> Unit, gone: Boolean) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val machine = project.machine
    val key = project.address + "#" + id
    val chat = project.chat(id)
    val busy = chat?.busy == true
    val blank = chat?.blank ?: true

    var draft by remember { mutableStateOf(Kept.draft(key)) }
    var field by remember { mutableStateOf(TextFieldValue(draft.text, TextRange(draft.text.length))) }
    fun keep(d: Kept.Draft) {
        draft = d
        Kept.setDraft(key, d)
    }
    /** Puts [text] in the field, the caret at its end. */
    fun put(text: String) {
        field = TextFieldValue(text, TextRange(text.length))
        keep(draft.copy(text = text))
    }

    var files by remember { mutableStateOf<List<String>?>(null) }
    /** The person's own / commands, read from the machine as the list first opens, and what in that file
     *  was left out. */
    var yours by remember { mutableStateOf<Pair<List<Yours>, List<String>>?>(null) }
    /** Its worktree is being made: the draft stays till there is one to go to. */
    val making = id in project.making
    /** How far back Up has gone through what was sent, 0 for the draft. */
    var recall by remember { mutableIntStateOf(0) }
    var scan by remember { mutableStateOf(Scan()) }
    var attaching by remember { mutableStateOf(false) }
    var shot by rememberSaveable { mutableStateOf<String?>(null) }
    val focus = remember { FocusRequester() }

    val said = chat?.let { it.chosen } ?: ""
    val last = Kept.lastModel
    val pick = said.ifEmpty { AppModel.picks[key] } ?: if (last.isNotEmpty() && (project.models.isEmpty() || project.models.any { it.series == splitLevel(last).first })) last else project.models.firstOrNull()?.series ?: ""
    val place = chat?.cwd ?: AppModel.places[key] ?: project.path
    val canSend = !gone && !making && (field.text.isNotBlank() || draft.images.isNotEmpty())
    // Nothing is written, and the person stopped it: its button goes on with it.
    val resumes = !canSend && !busy && project.canResume(id)
    val who = Agent.of(pick).who
    val hint = when {
        busy -> "$who reads this at its next step"
        chat != null && chat.isBot && chat.blank -> "Give ${chat.bot.ifEmpty { "it" }} a task"
        blank -> "Ask $who anything · @ adds a file"
        else -> "Reply to $who"
    }

    fun take(uris: List<Uri>) {
        scope.launch {
            val paths = uris.mapNotNull { Pictures.keep(context, it) }
            if (paths.isEmpty()) return@launch
            // Their tags go in at the caret.
            val before = field.text.take(field.selection.min)
            val after = field.text.drop(field.selection.max)
            val (d, tags) = draft.attach(paths, before, after)
            field = TextFieldValue(before + tags + after, TextRange(before.length + tags.length))
            keep(d.copy(text = field.text))
        }
    }
    val library = rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia(6)) { take(it) }
    val camera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok -> shot?.let { if (ok) take(listOf(Uri.parse(it))) } }
    val notify = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {}
    fun pickImages() = library.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
    fun photograph() {
        val file = File(context.cacheDir, "camera/${System.currentTimeMillis()}.jpg").apply { parentFile?.mkdirs() }
        val at = FileProvider.getUriForFile(context, context.packageName + ".files", file)
        shot = at.toString()
        camera.launch(at)
    }
    fun pasted(): Uri? = context.getSystemService(ClipboardManager::class.java).primaryClip?.let { c ->
        (0 until c.itemCount).firstNotNullOfOrNull { k -> c.getItemAt(k).uri?.takeIf { context.contentResolver.getType(it)?.startsWith("image/") == true } }
    }

    fun act() {
        if (busy && !canSend) return project.interrupt(id)
        if (resumes) return project.resume(id)
        if (!canSend) return
        val text = field.text.trim()
        val images = draft.images
        if (pick.isNotEmpty()) Kept.use(pick)
        if (Build.VERSION.SDK_INT >= 33 && Notify.asks(context)) notify.launch(Manifest.permission.POST_NOTIFICATIONS)
        project.unmade = project.unmade - id
        recall = 0
        if (chat != null || place != "+") {
            field = TextFieldValue("")
            keep(Kept.Draft())
            return project.send(id, text, images, place, if (blank) pick else "")
        }
        // The app's own task: the message goes even when the person leaves the chat first.
        AppModel.scope.launch {
            // Named as the Mac names one it was not told the name of: a drawn readable name.
            val at = project.newTree(readableName(freshSeed()), id) ?: return@launch
            Kept.setDraft(key, Kept.Draft())
            project.send(id, text, images, at, pick)
        }
    }

    /** Up: the message sent before the one shown; Down: the one after, back to an empty draft. Only
     *  while the draft is empty or is what was recalled. */
    fun step(up: Boolean): Boolean {
        val c = chat ?: return false
        if (field.text.isNotEmpty() && !(recall > 0 && field.text == c.sentBack(recall))) return false
        val to = if (up) recall + 1 else recall - 1
        if (to < 0) return false
        val text = if (to == 0) "" else c.sentBack(to) ?: return false
        recall = to
        put(text)
        return true
    }

    // The / and @ lists.
    val slash = slashAt(field.text)
    val rows = if (slash == null) emptyList() else slashRows(slash, slashOn(chat, project.canResume(id)), yours?.first ?: emptyList()) { modelByWords(it, project.choices(chat), null) }
    val mention = mentionIn(field.text)
    /** Takes a row as the Mac does: the command leaves the draft and the rest stays; the person's own
     *  puts its text where it was typed; words after /model pick that model and after /rename give the
     *  title; the rest is done as its button does. */
    fun takeSlash(r: SlashRow, t: SlashAt) {
        put(withoutSlash(field.text, t) + r.text)
        val arg = t.arg.trim()
        if (r.text.isEmpty()) when (r.name) {
            "model" -> if (r.pick.isNotEmpty()) AppModel.choose(r.pick, id, project) else open(Opened.Models)
            "rename" -> if (arg.isNotEmpty()) project.rename(id, arg) else command(r)
            "stop" -> project.interrupt(id)
            "continue" -> project.resume(id)
            "context" -> open(Opened.Meter)
            "worktree" -> open(Opened.Place)
            "attach" -> pickImages()
            else -> command(r)
        }
    }
    LaunchedEffect(slash != null) { if (slash != null && yours == null) yours = readYours(try { machine.run(Script.commands) } catch (e: SSHFailure) { "" }) }
    LaunchedEffect(mention != null) {
        if (mention != null && files == null) {
            val out = try { machine.run(Script.files, listOf(if (place == "+") project.path else place)) } catch (e: SSHFailure) { "" }
            files = out.split('\n').map { it.removePrefix("./") }.filter { it.isNotEmpty() }
        }
    }
    // What is uncommitted where the chat works, as the Mac's changes label: read as the chat opens and
    // as each turn ends.
    LaunchedEffect(project.state, busy) {
        if (project.state == LinkState.Joined && !busy && chat != null) scan = try { scanChanges(machine.run(Script.scan, listOf(place))) } catch (e: SSHFailure) { Scan() }
    }
    LaunchedEffect(Unit) { if (centered) focus.requestFocus() }
    // Its worktree made, the message went.
    LaunchedEffect(making) {
        draft = Kept.draft(key)
        if (field.text != draft.text) field = TextFieldValue(draft.text, TextRange(draft.text.length))
    }
    // A queued message taken back to edit is the draft again, ahead of what is there.
    LaunchedEffect(project) {
        project.gaveBack = { of, q ->
            val at = project.address + "#" + of
            val d = if (of == id) draft.copy(text = field.text) else Kept.draft(at)
            val whole = d.behind(q)
            if (of == id) {
                keep(whole)
                field = TextFieldValue(whole.text, TextRange(whole.text.length))
            } else Kept.setDraft(at, whole)
        }
    }

    Column(Modifier.padding(horizontal = 8.dp).padding(bottom = 6.dp)) {
        Room { Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(6.dp)) {
            if (chat != null && chat.queue.isNotEmpty()) Queue(project, chat)
            if (making) Busy("Making a worktree…", Modifier.align(Alignment.CenterHorizontally))
            project.unmade[id]?.let { AlertCard("Could not make a worktree for this chat.", raw = it) }
            val listed = files
            if (mention != null && listed != null) Mentions(listed, mention) { put(field.text.substringBeforeLast('@') + "@" + it + " ") }
            else if (slash != null && rows.isNotEmpty()) SlashList(rows, if (slash.name.isEmpty()) yoursNote(yours, machine.name) else "") { takeSlash(it, slash) }
            Spacer(Modifier)
        } }
        Column(Modifier.fillMaxWidth().background(Ink.input, Notched(2.dp)).border(1.dp, Ink.hairlineHover, Notched(2.dp))) {
            Room { if (draft.images.isNotEmpty()) Row(Modifier.horizontalScroll(rememberScrollState()).padding(start = 12.dp, end = 12.dp, top = 12.dp), Arrangement.spacedBy(8.dp)) {
                val refs = draft.images.mapIndexed { k, p -> PictureRef(null, p, "Image ${k + 1}") }
                for ((k, r) in refs.withIndex()) Box {
                    Picture(r, refs, Modifier.size(64.dp), fill = true)
                    Number(k + 1)
                    Box(Modifier.align(Alignment.TopEnd).background(Ink.input, Notched())) { IconButton("xmark", "Remove image ${k + 1}", Ink.fg, Tall.mini, 1f) {
                        val less = draft.detach(k)
                        field = TextFieldValue(less.text, TextRange(minOf(field.selection.max, less.text.length)))
                        keep(less)
                    } }
                }
            } }
            BasicTextField(
                field, { field = it; if (it.text != draft.text) keep(draft.copy(text = it.text)) },
                Modifier.fillMaxWidth().focusRequester(focus).padding(horizontal = 12.dp).padding(top = 14.dp, bottom = 6.dp).semantics { contentDescription = "Message" }
                    // A keyboard's Up and Down go through what was sent, as on the Mac.
                    .onPreviewKeyEvent { e -> e.type == KeyEventType.KeyDown && (e.key == Key.DirectionUp && step(true) || e.key == Key.DirectionDown && step(false)) },
                enabled = !making, textStyle = Face.reply.copy(color = Ink.fg), cursorBrush = SolidColor(Ink.fg), maxLines = 8,
                keyboardOptions = KeyboardOptions(KeyboardCapitalization.Sentences),
                decorationBox = { inner ->
                    if (field.text.isEmpty()) Text(hint, color = Ink.muted, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.reply)
                    inner()
                },
            )
            Row(Modifier.padding(start = 2.dp, end = 4.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                Box {
                    IconButton("plus", "Attach", side = Tall.control, scale = 2f) { attaching = true }
                    Menu(attaching, { attaching = false }, listOf(
                        Choice("Photo Library", "photo", act = ::pickImages),
                        Choice("Camera", "camera", enabled = context.packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY), act = ::photograph),
                        Choice("Paste Image", "doc.on.doc", enabled = attaching && pasted() != null) { pasted()?.let { take(listOf(it)) } },
                        Choice("Mention a File", "at") { put(field.text + if (field.text.isEmpty() || field.text.endsWith(" ")) "@" else " @"); focus.requestFocus() },
                    ))
                }
                Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically) {
                    Chip(Agent.of(pick).symbol, project.label(pick), "Model, ${project.label(pick)}", Modifier.weight(1f, fill = false)) { open(Opened.Models) }
                    if (blank) {
                        val named = if (chat != null && chat.isBot) chat.foldersLabel else if (place == "+") "New worktree" else if (place == project.path) "Local" else Chat("", place, repo = project.path).branch
                        val mark = if (chat != null && chat.isBot) "folder" else if (place == project.path) "laptopcomputer" else "arrow.triangle.branch"
                        Chip(mark, named, "Place, $named", Modifier.weight(1f, fill = false)) { open(Opened.Place) }
                    }
                    if (scan.changes.isNotEmpty()) Changes(scan, Modifier.weight(1f, fill = false))
                }
                if (chat != null && chat.meter.context > 0) MeterChip(chat.meter) { open(Opened.Meter) }
                SendStop(busy && !canSend, canSend || busy || resumes, resumes, chat?.stopping == true, busy, ::act)
            }
        }
    }
}

/** The lines added and removed where the chat works, a label that opens nothing, beside the branch they
 *  are on, so it reads as what is uncommitted there. */
@Composable
private fun Changes(scan: Scan, modifier: Modifier) {
    val said = listOf(scan.branch, changesSaid(scan.changes)).filter { it.isNotEmpty() }.joinToString(", ")
    Row(modifier.padding(horizontal = 6.dp).clearAndSetSemantics { contentDescription = said }, Arrangement.spacedBy(4.dp), Alignment.CenterVertically) {
        if (scan.branch.isNotEmpty()) {
            Mark("arrow.triangle.branch", side = 14.dp)
            Text(scan.branch, Modifier.weight(1f, fill = false), Ink.muted, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.micro)
        }
        val counted = scan.changes.startsWith("+") || scan.changes.startsWith("−")
        for (w in if (counted) scan.changes.split(' ') else listOf(scan.changes)) {
            Text(w, color = if (w.startsWith("+")) Ink.done else if (w.startsWith("−")) Ink.destructive else Ink.muted, maxLines = 1, style = Face.micro.digits)
        }
    }
}

/** The meter's reading, near the window's end in full ink, at its very end in destructive. */
@Composable
private fun MeterChip(m: Meter, open: () -> Unit) {
    val ink = if (m.fill == 2) Ink.destructive else if (m.fill == 1) Ink.fg else Ink.muted
    val percent = (m.share * 100).toInt()
    val said = if (m.window > 0) "Context $percent percent full" else "Context ${count(m.context)} tokens"
    Row(Modifier.clearAndSetSemantics { contentDescription = said; role = Role.Button; onClick { open(); true } }.tap(onClick = open).heightIn(min = Tall.control).padding(horizontal = 6.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
        if (m.window > 0) Gauge(m.share, ink, 24.dp, 6.dp)
        Roll(m.context) { Text(if (m.window > 0) "$percent%" else count(m.context), color = ink, maxLines = 1, style = Face.micro.digits) }
    }
}

/** The quiet line under the whole / list: where the person's own go, or what was left out. */
private fun yoursNote(yours: Pair<List<Yours>, List<String>>?, machine: String): String = when {
    yours == null -> ""
    yours.second.isNotEmpty() -> yours.second.joinToString("\n")
    yours.first.isEmpty() -> "Add your own to ~/.final/commands on $machine: a name, then its text."
    else -> ""
}

/** The word being typed after an @, if any. */
private fun mentionIn(text: String): String? {
    val at = text.lastIndexOf('@')
    if (at < 0 || (at > 0 && !text[at - 1].isWhitespace())) return null
    return text.substring(at + 1).takeIf { w -> w.none { it.isWhitespace() } }
}

/** Send, or stop while the agent works: the arrow and the square morph through the dither. */
@Composable
private fun SendStop(stop: Boolean, enabled: Boolean, resume: Boolean, stopping: Boolean, waits: Boolean, act: () -> Unit) {
    val feel = LocalHapticFeedback.current
    val said = if (stop) "Stop" else if (resume) "Continue" else if (waits) "Send at the next step" else "Send"
    Box(
        Modifier.semantics { contentDescription = said }.tap(enabled, fill = if (enabled) Ink.button else Ink.faint, held = Ink.buttonPress) {
            feel.performHapticFeedback(HapticFeedbackType.ContextClick)
            act()
        }.size(Tall.control),
        Alignment.Center,
    ) {
        if (resume) Mark("play.fill", Ink.buttonFg, 1.25f)
        else Stepped(stop, Beat.morphSteps) { step, _ ->
            val to = if (stop) Glyph.stop else Glyph.up
            if (step != null) Morph(if (stop) Glyph.up else Glyph.stop, to, morphAt(step), Ink.buttonFg) else Bitmap(to, Ink.buttonFg, 2f, if (stopping) 0.5 else 1.0)
        }
    }
}

/** The chat's queue, as the Mac's card: the messages sent while the agent works, which go in between two of its
 *  steps. Each has Interrupt, which has it read now (Send, with no turn to stop), Edit and Remove, until its CLI
 *  was given it. */
@Composable
private fun Queue(project: Project, chat: Chat) {
    // As tall as its rows, scrolling past what leaves the transcript its room.
    Column(Modifier.fillMaxWidth().heightIn(max = 190.dp).background(Ink.input, Notched()).border(1.dp, Ink.hairline, Notched()).verticalScroll(rememberScrollState()).padding(vertical = 4.dp)) {
        chat.queue.forEachIndexed { k, it ->
            val mine = project.canUnqueue(chat.id, k)
            val asked = chat.stopping && it.now
            Box(Modifier.padding(horizontal = 10.dp).heightIn(min = Space.row), Alignment.CenterStart) {
                Beside(Modifier.padding(vertical = 4.dp), {
                    Text(chat.standsAs(k), Modifier.widthIn(min = 32.dp), Ink.muted, style = Face.micro)
                    Text(queuedWords(it.text).ifEmpty { "Image" }, Modifier.weight(1f), Ink.muted, maxLines = 2, overflow = TextOverflow.Ellipsis, style = Face.secondary)
                }) {
                    if (mine) {
                        FinalButton(if (asked) "Interrupting…" else if (chat.busy) "Interrupt" else "Send", small = true, enabled = !asked, hint = if (chat.busy) "Stop the step so this is read now" else "Send this now") { project.interrupt(chat.id, k) }
                        FinalButton("Edit", small = true, hint = "Take this back to the draft") { project.unqueue(chat.id, k, edit = true) }
                        FinalButton("Remove", small = true, hint = "Take this out of the queue") { project.unqueue(chat.id, k, edit = false) }
                    }
                }
            }
        }
    }
}

/** The / list over the composer: a row a command, its glyph, its name and what it does; under section
 *  labels while only the slash is typed, then a quiet line on the person's own. */
@Composable
private fun SlashList(rows: List<SlashRow>, note: String, take: (SlashRow) -> Unit) {
    Column(Modifier.fillMaxWidth().heightIn(max = 300.dp).background(Ink.input, Notched(2.dp)).border(1.dp, Ink.hairlineHover, Notched(2.dp)).verticalScroll(rememberScrollState())) {
        rows.forEachIndexed { k, r ->
            if (r.section.isNotEmpty() && (k == 0 || rows[k - 1].section != r.section)) SectionLabel(r.section, Modifier.padding(horizontal = 12.dp), rule = false)
            ListRow("/" + r.name, Modifier.tap { take(r) }, r.symbol, r.words)
        }
        if (note.isNotEmpty()) Text(note, Modifier.padding(horizontal = 12.dp, vertical = 8.dp), Ink.muted, style = Face.micro)
    }
}

/** The files that match what is typed after @. */
@Composable
private fun Mentions(files: List<String>, typed: String, take: (String) -> Unit) {
    val hits = remember(files, typed) {
        val t = typed.lowercase()
        files.filter { t in it.lowercase() }.sortedWith(compareBy({ !folderName(it).lowercase().startsWith(t) }, { it.length })).take(6)
    }
    Column(Modifier.fillMaxWidth().background(Ink.input, Notched(2.dp)).border(1.dp, Ink.hairlineHover, Notched(2.dp))) {
        for (f in hits) ListRow(folderName(f), Modifier.tap { take(f) }, "doc", f.substringBeforeLast('/', ""))
        if (hits.isEmpty()) Text("No file matches", Modifier.padding(12.dp), Ink.muted, style = Face.secondary)
    }
}
