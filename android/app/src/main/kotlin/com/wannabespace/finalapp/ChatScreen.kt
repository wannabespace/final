package com.wannabespace.finalapp

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onLongClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.wannabespace.finalapp.kit.AskedOf
import com.wannabespace.finalapp.kit.Asking
import com.wannabespace.finalapp.kit.Chat
import com.wannabespace.finalapp.kit.Commit
import com.wannabespace.finalapp.kit.How
import com.wannabespace.finalapp.kit.Item
import com.wannabespace.finalapp.kit.Job
import com.wannabespace.finalapp.kit.Kept
import com.wannabespace.finalapp.kit.KidAsk
import com.wannabespace.finalapp.kit.Kind
import com.wannabespace.finalapp.kit.LinkState
import com.wannabespace.finalapp.kit.Lot
import com.wannabespace.finalapp.kit.Machine
import com.wannabespace.finalapp.kit.Project
import com.wannabespace.finalapp.kit.SSHFailure
import com.wannabespace.finalapp.kit.Script
import com.wannabespace.finalapp.kit.SlashRow
import com.wannabespace.finalapp.kit.Stop
import com.wannabespace.finalapp.kit.agentMissing
import com.wannabespace.finalapp.kit.answered
import com.wannabespace.finalapp.kit.answersText
import com.wannabespace.finalapp.kit.askKeys
import com.wannabespace.finalapp.kit.asking
import com.wannabespace.finalapp.kit.botWords
import com.wannabespace.finalapp.kit.carryWords
import com.wannabespace.finalapp.kit.commandLabel
import com.wannabespace.finalapp.kit.duration
import com.wannabespace.finalapp.kit.failureTitle
import com.wannabespace.finalapp.kit.folderName
import com.wannabespace.finalapp.kit.go
import com.wannabespace.finalapp.kit.goneOf
import com.wannabespace.finalapp.kit.holder
import com.wannabespace.finalapp.kit.inWorktree
import com.wannabespace.finalapp.kit.isBot
import com.wannabespace.finalapp.kit.kindByExt
import com.wannabespace.finalapp.kit.leftLimit
import com.wannabespace.finalapp.kit.leftRunning
import com.wannabespace.finalapp.kit.limitNow
import com.wannabespace.finalapp.kit.linkReply
import com.wannabespace.finalapp.kit.linkedPath
import com.wannabespace.finalapp.kit.machineName
import com.wannabespace.finalapp.kit.movedOn
import com.wannabespace.finalapp.kit.namedPictures
import com.wannabespace.finalapp.kit.noWays
import com.wannabespace.finalapp.kit.opensNew
import com.wannabespace.finalapp.kit.pictureAt
import com.wannabespace.finalapp.kit.quoteBlock
import com.wannabespace.finalapp.kit.replyParts
import com.wannabespace.finalapp.kit.saidFrom
import com.wannabespace.finalapp.kit.shortCommand
import com.wannabespace.finalapp.kit.signedOut
import com.wannabespace.finalapp.kit.stuck
import com.wannabespace.finalapp.kit.takes
import com.wannabespace.finalapp.kit.turnCommits
import com.wannabespace.finalapp.kit.unsend
import com.wannabespace.finalapp.kit.untagged
import com.wannabespace.finalapp.kit.waysOn
import com.wannabespace.finalapp.kit.wholeBlocks
import java.io.File
import java.time.Duration
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** One piece of the transcript as the screen shows it. */
internal sealed interface Piece {
    val id: String

    data class Of(val item: Item) : Piece { override val id get() = "${item.id}" }
    /** Part [n] of a long reply, laid out on its own (replyParts). */
    data class Part(val item: Item, val n: Int, val text: String) : Piece { override val id get() = "${item.id}.$n" }
    data class Run(val items: List<Item>) : Piece { override val id get() = "run${items[0].id}" }
    data class Foot(val turn: Int, val reply: String, val worked: String, val commits: List<Commit>) : Piece { override val id get() = "foot$turn" }
}

/** The transcript as pieces: commands in a row (and the reasoning between them) are one run; a turn that
 *  ended gets its footer. */
internal fun pieces(chat: Chat): List<Piece> {
    val out = mutableListOf<Piece>()
    var run = listOf<Item>()
    var tools = listOf<Item>()
    var reply = ""
    var worked = ""
    var turn = 0
    var open = false
    val asking = chat.asking?.first
    fun foot() {
        // The commits its commands said they made, once the turn has ended (turn_commits).
        if (open && (reply.isNotEmpty() || worked.isNotEmpty())) out += Piece.Foot(turn, reply, worked, if (worked.isEmpty()) emptyList() else turnCommits(tools))
        reply = ""
        open = false
        worked = ""
        tools = emptyList()
    }
    // A hand-over being written shows only as its row (Chat.in_carry).
    val writing = if (chat.handing) chat.items.indexOfLast { it.kind == Kind.Carry } else Int.MAX_VALUE
    for ((n, it) in chat.items.withIndex()) {
        if (n > writing && (it.kind == Kind.Assistant || it.kind == Kind.Thinking)) continue
        if (it.kind == Kind.Tool) { run = run + it; tools = tools + it; continue }
        if (it.kind == Kind.Thinking && run.isNotEmpty()) { run = run + it; continue }
        if (run.isNotEmpty()) { out += Piece.Run(run); run = emptyList() }
        when (it.kind) {
            Kind.User, Kind.Wake -> { foot(); turn += 1; open = true; if (it.detail != "carried") out += Piece.Of(it) }
            Kind.Carry -> { foot(); out += Piece.Of(it) }
            Kind.Assistant -> {
                reply = it.text
                // The reply being written comes by whole blocks, never letter by letter.
                if (chat.busy && !chat.setsOut && n == chat.items.lastIndex) {
                    val whole = wholeBlocks(it.text)
                    val parts = replyParts(whole)
                    if (whole.isNotEmpty()) if (parts.size > 1) parts.forEachIndexed { k, p -> out += Piece.Part(it, k, p) } else out += Piece.Of(it.copy(text = whole))
                    continue
                }
                val parts = replyParts(it.text)
                if (parts.size > 1 && asking != it.id) parts.forEachIndexed { n, p -> out += Piece.Part(it, n, p) } else out += Piece.Of(it)
            }
            Kind.Notice -> if (it.text.startsWith("Worked for")) worked = it.text else out += Piece.Of(it)
            else -> out += Piece.Of(it)
        }
    }
    if (run.isNotEmpty()) out += Piece.Run(run)
    if (!chat.busy || chat.setsOut) foot()
    return out
}

/** The sheets a chat opens. */
internal sealed interface Opened {
    data class Tool(val item: Item) : Opened
    data class Select(val text: String) : Opened
    data object Meter : Opened
    data object Models : Opened
    data object Place : Opened
    data object Agents : Opened
    data object Folders : Opened
    data object Timers : Opened
}

/** What a piece asks of the composer: an earlier message to edit and send again (the Mac's recall), a
 *  reply quoted after the draft, or one to select part of. */
internal class Says(val again: (String) -> Unit, val quote: (String) -> Unit, val select: (String) -> Unit, val open: (Item) -> Unit, val show: (String) -> Unit, val models: () -> Unit, val elsewhere: (String) -> Unit)

/** A chat: its transcript, the composer at its foot, the meter in the menu. */
@Composable
internal fun ChatScreen(project: Project, id: String) {
    val machine = project.machine
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val c = project.chat(id)
    var sheet by remember { mutableStateOf<Opened?>(null) }
    var jobs by remember { mutableStateOf(emptyList<Job>()) }
    var renaming by remember { mutableStateOf(false) }
    var menu by remember { mutableStateOf(false) }
    /** Counts what the screen put in the draft itself, so the composer reads it. */
    var handed by remember { mutableIntStateOf(0) }
    /** Its worktree was removed (asked of the machine as it opens: Script.goneAll). */
    var gone by remember { mutableStateOf(false) }
    /** A path tapped in a reply, with its line: Open, Copy Path or Quote. */
    var tapped by remember { mutableStateOf<Pair<String, Int>?>(null) }
    /** The file of a path tapped, opened as one a reply shows. */
    var shown by remember { mutableStateOf<PictureRef?>(null) }
    val own = project.address + "#" + id

    fun into(new: String) = AppModel.swap(Route.OnChat(project.address, new))
    /** Continue in a New Chat: a new chat in this one's place, its draft the hand-over. */
    fun carry(text: String, place: String? = null) {
        val new = project.newID()
        Kept.setDraft(project.address + "#" + new, Kept.Draft(text))
        // The folder itself, when the worktree it was in is gone.
        if (place != null) AppModel.places[project.address + "#" + new] = place
        into(new)
    }
    /** Puts text in the draft: in place of it, or quoted after what is there. */
    fun toDraft(text: String, quoted: Boolean) {
        val d = Kept.draft(own)
        Kept.setDraft(own, d.copy(text = if (quoted) d.text + quoteBlock(text, d.text) else text))
        handed += 1
    }
    /** On another CLI from a limit: a new chat in the same folder, with the message that did not run or what was done
     *  (App.limit_on). */
    fun elsewhere(pick: String) {
        val was = c ?: return
        project.leftLimit(id)
        val new = project.newID()
        val d = Kept.draft(own)
        Kept.setDraft(project.address + "#" + new, d.copy(text = was.movedOn(d.text)))
        Kept.setDraft(own, Kept.Draft())
        AppModel.places[project.address + "#" + new] = if (gone) was.home else was.cwd
        AppModel.choose(pick, new, project)
        into(new)
    }
    val says = Says({ toDraft(it, false) }, { toDraft(it, true) }, { sheet = Opened.Select(it) }, { sheet = Opened.Tool(it) }, { AppModel.path.add(Route.OnChat(project.address, it)) }, { sheet = Opened.Models }, ::elsewhere)
    fun make(bot: Boolean) = into(if (bot) project.newBot(freshSeed()) else project.newID())
    /** A / command the composer leaves to the screen. */
    fun command(r: SlashRow) {
        when (r.name) {
            "new" -> make(false)
            "agent" -> make(true)
            "rename" -> renaming = c != null
        }
    }
    suspend fun loadJobs() {
        if (c == null || c.blank) return
        try { jobs = leftRunning(machine.run(Script.jobs, listOf(id))) } catch (e: SSHFailure) { }
    }

    DisposableEffect(project, id) {
        project.show(id)
        onDispose { if (project.watching == id) project.watching = null }
    }
    LaunchedEffect(c?.unread) { if (c?.unread == true && AppModel.active) project.seen(id) }
    LaunchedEffect(c?.busy) { loadJobs() }
    LaunchedEffect(c?.cwd) {
        if (c == null || !c.inWorktree || machine.id == Demo.ADDRESS) return@LaunchedEffect
        val out = try { machine.run(Script.goneAll, listOf(c.cwd)) } catch (e: SSHFailure) { "" }
        gone = goneOf(out, listOf(c.cwd)).isNotEmpty()
        machine.markGone(c.cwd, gone)
    }

    // A chat of the server's opened before its rows came (a banner tapped as the app starts) says it is
    // coming, not that it is new.
    val coming = c == null && !project.ready && !project.isNew(id)
    val started = c != null && !c.blank
    Page({ Header(project, c, coming) }, AppModel::back, Ink.body, actions = {
        if (c != null && started) Box {
            IconButton("ellipsis", "More", Ink.fg) { menu = true }
            Menu(menu, { menu = false }, listOfNotNull(
                if (c.isBot) Choice("New Avatar", "shuffle") { project.shuffle(id, freshSeed()) } else null,
                Choice("Context", "gauge") { sheet = Opened.Meter },
                Choice("Rename", "pencil") { renaming = true },
                Choice(if (c.archived) "Unarchive" else "Archive", "archivebox") { if (c.archived) project.unarchive(id) else project.archive(id) },
            ))
        }
    }) {
        if (coming) Column(Modifier.weight(1f)) {
            if (project.state !is LinkState.Failed) Pending("Opening chat", Modifier.padding(top = 120.dp))
            LinkNote(project.state, machine, Modifier.padding(Space.column)) { project.retry() }
        } else Footed(started, Modifier.weight(1f).windowInsetsPadding(WindowInsets.navigationBars.union(WindowInsets.ime)), { key(handed) { Composer(project, id, { sheet = it }, !started, ::command, gone && c?.busy != true) } }) {
            if (c == null || !started) EmptyChat(project, c) else Column(Modifier.fillMaxSize()) {
                if (c.isBot) BotStrip(project, c) { sheet = it }
                CompositionLocalProvider(LocalTake provides { url ->
                    // A path in a reply is on the chat's machine, so a tap offers to bring it, and its words.
                    val at = linkedPath(url)
                    if (at != null) tapped = at
                    at != null
                }) {
                    Transcript(project, c, jobs, says, Modifier.weight(1f)) { job ->
                        scope.launch {
                            try { machine.run(Script.kill, listOf("-${job.group}")) } catch (e: SSHFailure) { }
                            delay(300)
                            loadJobs()
                        }
                    }
                }
                if (project.state != LinkState.Joined && project.state != LinkState.Idle) LinkNote(project.state, machine, Modifier.padding(horizontal = 12.dp, vertical = 4.dp)) { project.retry() }
                if (gone && !c.busy) Box(Modifier.padding(horizontal = 12.dp, vertical = 6.dp)) {
                    // Its worktree was removed: it sends nothing there, and Continue goes on in the project's folder.
                    val folder = folderName(c.home)
                    AlertCard("This chat's worktree was removed.", "Its transcript stays. Continue goes on in $folder, in a new chat that reads this one first.", info = true) {
                        FinalButton("Continue in $folder", small = true) { carry(c.handoff(c.cwd), c.home) }
                    }
                }
            }
        }
    }

    val done = { sheet = null }
    when (val s = sheet) {
        null -> {}
        is Opened.Tool -> ToolSheet(c?.items?.firstOrNull { it.id == s.item.id } ?: s.item, done)
        is Opened.Select -> SelectSheet(s.text, done) { sheet = null; toDraft(it, true) }
        Opened.Meter -> MeterSheet(project, id, done)
        Opened.Models -> ModelPicker(project, id, done)
        Opened.Place -> PlacePicker(project, id, done)
        Opened.Agents -> AgentsSheet(project, id, done) { sheet = null; AppModel.path.add(Route.OnChat(project.address, it)) }
        Opened.Folders -> FoldersSheet(project, id, done)
        Opened.Timers -> Schedules(project, id, done)
    }
    if (renaming && c != null) RenameDialog(c.title, c.isBot, { renaming = false }) { project.rename(id, it) }
    tapped?.let { (path, line) ->
        val p = if (line > 0) "$path:$line" else path
        AlertDialog(
            { tapped = null }, {
                FinalButton("Quote") { tapped = null; toDraft(p, true) }
                if (kindByExt(path) != null) FinalButton("Open") { tapped = null; shown = PictureRef(c?.let(project::holder) ?: machine, pictureAt(path, ""), of = System.nanoTime().toString()) }
            },
            dismissButton = { FinalButton("Copy Path") { tapped = null; context.copy(p) } },
            title = { Text(p, style = Face.command) }, text = { Text("A file on ${c?.let(project::machineName) ?: machine.name}", style = Face.line) }, shape = RectangleShape, containerColor = Ink.body,
        )
    }
    shown?.let { r -> Sheet(File(r.path).name, { shown = null }) { Column(Modifier.verticalScroll(rememberScrollState()).padding(Space.column).padding(bottom = 32.dp)) { PathFile(r) } } }
}

/** A chat over its [composer], which stands under what an empty chat shows and, once the chat has [begun], at the foot: one
 *  composer, with its caret and keyboard, going down as the first message leaves. */
@Composable
private fun Footed(begun: Boolean, modifier: Modifier, composer: @Composable () -> Unit, content: @Composable () -> Unit) {
    val down = remember { Animatable(if (begun) 1f else 0f) }
    val still = LocalStill.current
    LaunchedEffect(begun) { val to = if (begun) 1f else 0f; if (still) down.snapTo(to) else down.animateTo(to, room()) }
    // Where the composer stood, for what it leaves from.
    val stood = remember { intArrayOf(0) }
    Layout({ Box { content() }; Box { composer() } }, modifier.clipToBounds()) { inside, limits ->
        val foot = inside[1].measure(limits.copy(minHeight = 0))
        val most = (limits.maxHeight - foot.height).coerceAtLeast(0)
        val over = inside[0].measure(limits.copy(minHeight = 0, maxHeight = most))
        if (!begun) stood[0] = over.height
        layout(limits.maxWidth, limits.maxHeight) {
            over.place(0, 0)
            val from = if (begun) stood[0].coerceAtMost(most) else over.height
            foot.place(0, from + ((most - from) * down.value).roundToInt())
        }
    }
}

/** The title strip: a bot leads with its avatar and says its state; a chat a bot started names its bot
 *  under its title, a tap on which goes back to it. */
@Composable
private fun Header(project: Project, c: Chat?, coming: Boolean) {
    val place = listOfNotNull(project.name, c?.branch?.ifEmpty { null }, c?.let(project::machineName) ?: project.machine.name).joinToString(" · ")
    val owner = c?.let { project.chat(it.parent) }?.takeIf { it.isBot }
    val title = if (c != null && (!c.blank || c.isBot)) c.title else if (coming) "" else "New Chat"
    if (c != null && c.isBot) Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        Avatar(c.seed, 24.dp)
        val (st, n) = project.botState(c)
        Title(title, botWords(st, n) + " · " + project.machine.name)
    } else if (owner != null) Box(Modifier.tap(label = "Go to ${owner.title}, which started it") {
        // Back to the bot when it is the screen under this one, else to it.
        val bot = Route.OnChat(project.address, owner.id)
        if (AppModel.path.getOrNull(AppModel.path.size - 2) == bot) AppModel.back() else AppModel.path.add(bot)
    }) { Title(title, owner.title + " · " + place) } else Title(title, place)
}

/** The transcript, laid out from its end: what streams in keeps it there, and what comes above moves
 *  nothing. */
@Composable
private fun Transcript(project: Project, c: Chat, jobs: List<Job>, says: Says, modifier: Modifier, stop: (Job) -> Unit) {
    val list = rememberLazyListState()
    val scope = rememberCoroutineScope()
    val away by remember { derivedStateOf { list.firstVisibleItemIndex > 0 } }
    val shown = remember(c.items, c.busy, c.waiting, c.asksAs, c.whole) { pieces(c).asReversed() }
    // The rows that came since the chat opened, each opening its room once; older turns paged in come over them.
    val known = remember { HashSet<String>() }
    val fresh = remember { HashSet<String>() }
    remember(shown) {
        if (known.isNotEmpty()) for (p in shown) { if (p.id in known) break; fresh += p.id }
        if (c.whole) for (p in shown) known += p.id
    }
    val hold = { by: Int -> list.requestScrollToItem(list.firstVisibleItemIndex, list.firstVisibleItemScrollOffset + by) }
    val machine = project.holder(c)
    val named = remember(c.items, c.cwd, machine) { HashMap<Int, PictureBase>() }
    Box(modifier) {
        LazyColumn(Modifier.fillMaxSize(), list, PaddingValues(horizontal = Space.column, vertical = 12.dp), true, Arrangement.Top) {
            item("end") {
                Room {
                    Column {
                        // With no link, whether it still works is not known.
                        if (c.busy && !c.setsOut && project.state == LinkState.Joined) Box(Modifier.padding(top = Space.item)) { Working(c) }
                        if (jobs.isNotEmpty()) Box(Modifier.padding(top = Space.item)) { JobsCard(jobs, stop) }
                        Spacer(Modifier.height(1.dp))
                    }
                }
            }
            for (k in c.unsent.indices.reversed()) item("unsent$k") { Box(Modifier.padding(top = Space.item)) { Unsent(project, c.id, k, c.unsent[k], says) } }
            // Its row alone so far: its log is on its way (open .. shown).
            if (!c.whole) item("opening") { Pending("Opening ${c.title}", Modifier.padding(top = 80.dp)) } else {
                items(shown, { it.id }) { p ->
                    val base = (p as? Piece.Part)?.item ?: (p as? Piece.Of)?.item
                    CompositionLocalProvider(LocalPictures provides base?.let { i ->
                        named.getOrPut(i.id) {
                            PictureBase(machine, c.cwd, "${c.id}#${i.id}", namedPictures(i.text).mapNotNull { n -> pictureAt(n.dest, c.cwd).takeIf { it.isNotEmpty() }?.let { PictureRef(machine, it, n.alt, "${c.id}#${i.id}") } })
                        }
                    }) {
                        // No placement of its own: each row's room moves those over it, and the keyboard moves all.
                        Box(Modifier.animateItem(placementSpec = null, fadeOutSpec = null)) {
                            val came = remember { p.id in fresh }
                            LaunchedEffect(Unit) { fresh -= p.id }
                            Room(came, hold) { Box(Modifier.padding(top = Space.item)) { PieceView(p, c, project, says) } }
                        }
                    }
                }
                // Its earlier turns come in as the top nears (page).
                if (c.earlier > 0) item("earlier") {
                    LaunchedEffect(c.earlier) { project.more(c.id) }
                    Pending("Earlier turns", wait = false)
                }
            }
        }
        if (away) Box(Modifier.align(Alignment.BottomEnd).padding(Space.column).background(Ink.input, Notched()).border(1.dp, Ink.hairlineHover, Notched())) {
            IconButton("arrow.down", "Jump to the end", Ink.fg) { scope.launch { list.animateScrollToItem(0) } }
        }
    }
}

/** What an empty chat shows over its composer: the sunrise, "Let's build" and the folder (or the new bot). */
@Composable
private fun EmptyChat(project: Project, c: Chat?) {
    val still = LocalStill.current
    var rise by remember { mutableFloatStateOf(if (still) 1f else 0f) }
    LaunchedEffect(Unit) {
        if (!still) for (k in 1..Beat.dawnSteps) {
            delay(Beat.stepMs)
            rise = k.toFloat() / Beat.dawnSteps
        }
    }
    // From its end, so the composer stays over the keyboard and the sunrise goes up out of the way.
    Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState(), reverseScrolling = true).padding(top = 40.dp, bottom = 18.dp), Arrangement.spacedBy(18.dp), Alignment.CenterHorizontally) {
        if (c != null && c.isBot) Box(Modifier.padding(horizontal = Space.column)) { BotSheet(project, c) } else {
            Sunrise(Modifier.size(260.dp, 92.dp), rise.toDouble())
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text("Let's build", color = Ink.fg, style = Face.pixelTitle)
                Text(project.name, color = Ink.muted, style = Face.line)
            }
        }
        LinkNote(project.state, project.machine, Modifier.padding(horizontal = Space.column)) { project.retry() }
    }
}

/** Held, [choices] in a menu; a screen reader is told it can be held. */
@Composable
private fun Held(choices: List<Choice>, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box(modifier.pointerInput(Unit) { detectTapGestures(onLongPress = { open = true }) }.semantics { onLongClick("Copy or quote") { open = true; true } }) {
        content()
        Menu(open, { open = false }, choices)
    }
}

@Composable
private fun PieceView(piece: Piece, chat: Chat, project: Project, says: Says) {
    when (piece) {
        is Piece.Part -> Reply(piece.item, piece.text, chat, says)
        is Piece.Run -> RunView(piece.items, !(chat.busy && piece.items.last().id == chat.items.lastOrNull()?.id), says)
        is Piece.Foot -> Footer(piece.reply, piece.worked, piece.commits)
        is Piece.Of -> {
            val i = piece.item
            when (i.kind) {
                Kind.User -> UserBubble(i, project, project.holder(chat), says)
                Kind.Assistant -> {
                    val a = chat.asking
                    if (a != null && a.first == i.id) AskView(a.second, project::answered) { project.send(chat.id, it) } else Reply(i, i.text, chat, says)
                }
                Kind.Thinking -> ThoughtLine(i)
                // The turn the person stopped goes on from its line.
                Kind.Notice -> if (i.detail == "spawn") KidsBlock(project, chat.id, i, says.show) else if (chat.pausedAt?.id == i.id && project.canResume(chat.id)) Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
                    Text(i.text, Modifier.weight(1f, fill = false), Ink.muted, style = Face.secondary)
                    FinalButton("Continue", small = true) { project.resume(chat.id) }
                } else Text(i.text, Modifier.fillMaxWidth(), Ink.muted, textAlign = TextAlign.Center, style = Face.secondary)
                Kind.Error -> ErrorCard(i, chat, project, i.id == chat.items.lastOrNull()?.id, says)
                Kind.Wake -> Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                        Mark("bell")
                        Text(i.text.ifEmpty { "Final started this turn" }, color = Ink.muted, style = Face.secondary)
                    }
                    val asks = askKeys(i.callID).mapNotNull { k -> chat.asks.find { it.key == k } }
                    for (a in asks) key(a.key) { KidAskView(a, chat, project, asks.size > 1) }
                }
                Kind.Carry -> CarryLine(i)
                Kind.Tool -> {}
            }
        }
    }
}

/** A reply, or a part of one: its Markdown with what it names linked; held, Copy, Quote and Select Text…. */
@Composable
private fun Reply(i: Item, text: String, chat: Chat, says: Says) {
    val context = LocalContext.current
    val answered = remember(chat.items.size, i.id) { chat.items.indexOfFirst { it.id == i.id }.let { if (it < 0) emptyList() else chat.answered(it) } }
    Held(listOf(
        Choice("Copy", "doc.on.doc") { context.copy(i.text) },
        Choice("Quote", "text.quote") { says.quote(i.text) },
        Choice("Select Text…", "text.quote") { says.select(i.text) },
    )) { MarkdownView(remember(text) { linkReply(text) }, Modifier.padding(vertical = 2.dp), answered = answered) }
}

/** What the person sent: a bubble at the right, its images above it, held for its menu. [at]: the machine its
 *  pictures are on, none for one that has not gone: they are on this phone, and nothing goes on from it yet. */
@Composable
private fun UserBubble(item: Item, project: Project, at: Machine?, says: Says) {
    val context = LocalContext.current
    Column(Modifier.fillMaxWidth().padding(start = 40.dp, top = 8.dp), Arrangement.spacedBy(6.dp), Alignment.End) {
        if (item.images.isNotEmpty()) {
            val refs = item.images.mapIndexed { k, p -> PictureRef(at, p, "Image ${k + 1}") }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) { for ((k, r) in refs.withIndex()) Box { Picture(r, refs, Modifier.size(88.dp), fill = true); Number(k + 1) } }
        }
        if (item.text.isNotEmpty()) Held(listOfNotNull(
            Choice("Copy", "doc.on.doc") { context.copy(item.text) },
            if (at == null) null else Choice("Edit as New Message", "arrow.uturn.forward") { says.again(untagged(item.text, item.images.size)) },
        ), Modifier.background(Ink.bubble, Notched())) {
            // A message from an agent (`final send`) reads under its name, which opens its chat, as on the Mac.
            val from = saidFrom(item.text)
            Column(Modifier.padding(horizontal = 14.dp, vertical = 10.dp), Arrangement.spacedBy(4.dp)) {
                if (from != null) {
                    val there = project.chat(from.id) != null
                    Text("From ${from.name}", if (there) Modifier.tap(label = "Open its chat") { says.show(from.id) } else Modifier, if (there) Ink.fg else Ink.muted, style = Face.secondary)
                }
                Text(from?.text ?: item.text, color = Ink.fg, style = Face.reply)
            }
        }
    }
}

/** A message that has not gone (Chat.unsent), where it will stand: it says so, and until it goes it can be taken back to
 *  edit or removed, as a queued one. */
@Composable
private fun Unsent(project: Project, chat: String, k: Int, item: Item, says: Says) {
    var menu by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.End) {
        UserBubble(item, project, null, says)
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(if (item.lot == Lot.Given || project.state == LinkState.Joined) "Sending…" else "Not sent", color = Ink.muted, style = Face.secondary)
            Box {
                IconButton("ellipsis", "More for this message") { menu = true }
                Menu(menu, { menu = false }, listOf(
                    Choice("Edit", "pencil") { project.unsend(chat, k, edit = true) },
                    Choice("Remove", "xmark") { project.unsend(chat, k, edit = false) },
                ))
            }
        }
    }
}

/** Where Final compacted the chat: one muted line that opens to the hand-over, written by the model. */
@Composable
private fun CarryLine(item: Item) {
    var open by rememberSaveable(item.id) { mutableStateOf(false) }
    val stay = LocalStay.current
    Column {
        Row(if (item.text.isEmpty()) Modifier.semantics(mergeDescendants = true) {} else Modifier.tap(label = if (open) "Hide the hand-over" else "Show the hand-over") { stay(); open = !open }.heightIn(min = Tall.small), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            Mark("arrow.uturn.forward")
            Text(item.carryWords, Modifier.weight(1f, fill = false), Ink.muted, style = Face.secondary)
            if (item.text.isNotEmpty()) Mark(if (open) "chevron.down" else "chevron.right")
        }
        Appear(open) { MarkdownView(item.text, Modifier.padding(start = 12.dp, top = 6.dp), muted = true) }
    }
}

/** A line that opens what is under it. */
@Composable
private fun Fold(open: Boolean, label: String, flip: () -> Unit, end: @Composable () -> Unit = {}) {
    val stay = LocalStay.current
    Row(Modifier.tap(label = if (open) "Hide it" else "Show it") { stay(); flip() }.heightIn(min = Tall.small), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
        Text(label, color = Ink.muted, style = Face.line)
        end()
        Mark(if (open) "chevron.down" else "chevron.right")
    }
}

/** The model's reasoning: one muted line that opens into what it thought. */
@Composable
private fun ThoughtLine(item: Item) {
    var open by rememberSaveable(item.id) { mutableStateOf(false) }
    Column {
        Fold(open, if (item.done) "Thought" else "Thinking", { open = !open })
        Appear(open) { MarkdownView(item.text, Modifier.padding(start = 12.dp, top = 6.dp), muted = true) }
    }
}

/** A run of commands: while it runs each shows; once over it folds into one line ("Ran 4 commands ·
 *  1 error") that opens. */
@Composable
private fun RunView(items: List<Item>, folds: Boolean, says: Says) {
    var open by rememberSaveable(items[0].id) { mutableStateOf(false) }
    val tools = items.filter { it.kind == Kind.Tool }
    val failed = tools.count { it.failed }
    val folded = folds && tools.size > 1
    Column {
        if (folded) Fold(open, "Ran ${tools.size} commands", { open = !open }) {
            if (failed > 0) Text(if (failed == 1) "· 1 error" else "· $failed errors", color = Ink.destructive, style = Face.line)
        }
        val all = @Composable { Column(Modifier.padding(start = if (folded) 10.dp else 0.dp)) { for (it in items) if (it.kind == Kind.Tool) ToolLine(it) { says.open(it) } else ThoughtLine(it) } }
        if (folded) Appear(open) { all() } else all()
    }
}

private val Item.label: String get() = text.ifEmpty { commandLabel(detail) }

/** A command: its plain label (or the agent's description of it) and its status; a tap opens the command
 *  and its output. */
@Composable
private fun ToolLine(item: Item, open: () -> Unit) {
    val said = (if (item.failed) "Failed command" else if (item.done) "Command" else "Running command") + ": " + item.label
    Row(Modifier.semantics(mergeDescendants = true) { contentDescription = said }.tap(label = "Show the command and its output", onClick = open).fillMaxWidth().heightIn(min = Tall.small), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        Box(Modifier.width(14.dp), Alignment.Center) { if (!item.done) Spinner() else if (item.failed) FailedMark() else Text("$", color = Ink.faint, style = Face.command) }
        Text(item.label, Modifier.weight(1f), if (item.done) Ink.muted else Ink.fg, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.command)
        if (item.done && item.ms >= 1000) Text(duration(item.ms), color = Ink.faint, style = Face.micro.digits)
        if (item.failed && item.exit != 0) Text("exit ${item.exit}", color = Ink.destructive, style = Face.micro.digits)
    }
}

/** A command and what it printed, whole. */
@Composable
private fun ToolSheet(item: Item, done: () -> Unit) {
    Sheet(item.label, done) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(Space.column), Arrangement.spacedBy(14.dp)) {
            SectionLabel("Command")
            CodeBlock("sh", item.detail.ifEmpty { item.text })
            SectionLabel(if (item.failed) "Output · exit ${item.exit}" else "Output")
            if (item.output.isEmpty()) Text(if (item.done) "No output" else "Running…", color = Ink.muted, style = Face.secondary) else CodeBlock("", item.output, item.tints)
        }
    }
}

/** The foot of a turn: a copy of the reply, then how long it worked on a dotted rule, then the commits
 *  its commands made, quietly: one as its hash and subject, more behind "3 commits". */
@Composable
private fun Footer(reply: String, worked: String, commits: List<Commit>) {
    var open by remember { mutableStateOf(false) }
    Column {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            if (reply.isNotEmpty()) CopyButton(reply, "Copy the reply")
            Separator(worked, Modifier.weight(1f))
        }
        if (commits.size > 1) Fold(open, "${commits.size} commits", { open = !open })
        if (commits.size == 1 || open) for (c in commits) CommitLine(c)
    }
}

@Composable
private fun CommitLine(c: Commit) {
    val context = LocalContext.current
    Row(
        Modifier.semantics(mergeDescendants = true) { contentDescription = "Commit ${c.hash.take(7)}: ${c.subject}" }.tap(label = "Copy its hash") { context.copy(c.hash) }.heightIn(min = Tall.mini),
        Arrangement.spacedBy(8.dp), Alignment.CenterVertically,
    ) {
        Text(c.hash.take(7), color = Ink.faint, style = Face.command)
        Text(c.subject, color = Ink.muted, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.secondary)
    }
}

/** The working line under a turn in progress: the spinner, what it does now and for how long. */
@Composable
private fun Working(chat: Chat) {
    val t = now(1000)
    Row(Modifier.heightIn(min = Tall.mini).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        Spinner()
        Text(if (chat.stopping) "Stopping" else if (chat.waiting) "Starting ${chat.agent.title}" else "Working", color = Ink.muted, style = Face.line)
        chat.since?.let { Text(duration(Duration.between(it, t).toMillis().coerceAtLeast(0)), color = Ink.faint, style = Face.line.digits) }
    }
}

/** An error that ended a turn: the cause in words, the raw text, and Retry; a sign-in problem says how
 *  to sign in on that machine. */
@Composable
private fun ErrorCard(item: Item, chat: Chat, project: Project, last: Boolean, says: Says) {
    val ends = last && !chat.busy && chat.unsent.isEmpty()
    val at = now(60_000)
    val ways = if (ends) project.waysOn(chat, at) else emptyList()
    val stuck = ends && chat.stuck != null && ways.isEmpty()
    val none = if (stuck) project.noWays(chat, at) else ""
    val on = @Composable {
        for (w in ways) FinalButton(w.label, small = true) { if (project.opensNew(chat, w)) says.elsewhere(w.what) else project.go(listOf(chat), w.how, w.what) }
        if (stuck) FinalButton("Choose a Model…", small = true) { says.models() }
    }
    if (Stop.of(item.stop).waits) {
        // A limit or a throttle: not a failure but a wait, said with when it goes on.
        val held = ends && chat.hold != null
        return AlertCard(item.text, listOf(limitNow(chat, item, held, at), none).filter { it.isNotEmpty() }.joinToString(" "), if (item.detail == item.text) "" else item.detail, info = true) {
            if (held) FinalButton("Try Now", small = true) { project.go(listOf(chat), How.Go) }
            else if (ends && chat.lastSent != null) FinalButton("Retry", small = true) { project.again(chat.id) }
            on()
            if (held) FinalButton("Stop Waiting", ButtonKind.Ghost, small = true) { project.go(listOf(chat), How.Stop) }
        }
    }
    val agent = chat.agent
    val m = project.machineName(chat)
    val out = signedOut(item.detail + " " + item.text)
    val missing = agentMissing(item.text)
    val web = LocalUriHandler.current
    // What to run there, which the phone cannot: its sign-in.
    val run = if (out) agent.login else ""
    val detail = when {
        out -> "Run this once in a terminal on $m to sign in, then Retry."
        !missing -> none
        else -> "Install it on $m and sign in there, then Retry."
    }
    AlertCard(failureTitle(item, agent, m, project.keys[agent.command] ?: ""), detail, if (out || missing) "" else item.detail) {
        if (run.isNotEmpty()) {
            SelectionContainer { Text(run, color = Ink.fg, style = Face.command) }
            CopyButton(run, "Copy the Sign-In Command")
        }
        if (missing) FinalButton("How to Install", small = true) { web.openUri(agent.page) }
        if (last && chat.unsent.isEmpty() && chat.lastSent != null) FinalButton(if (item.stop == Stop.Cut.word) "Continue" else "Retry", small = true) { project.again(chat.id) }
        if (run.isEmpty() && !missing) on()
        if (run.isEmpty() && !missing) CopyButton(item.text + "\n" + item.detail, "Copy the Error")
    }
}

/** What a chat's commands left running, each with Stop. */
@Composable
private fun JobsCard(jobs: List<Job>, stop: (Job) -> Unit) {
    Card(Modifier.fillMaxWidth()) {
        SectionLabel("Left running", Modifier.padding(horizontal = 12.dp), rule = false)
        for (j in jobs) Beside(Modifier.padding(start = 12.dp, end = 12.dp, bottom = 6.dp), {
            Text(shortCommand(j.command), Modifier.weight(1f), Ink.fg, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.command)
            Text(duration(j.secs * 1000L), color = Ink.muted, style = Face.micro.digits)
        }) {
            FinalButton("Stop", ButtonKind.Destructive, small = true) { stop(j) }
        }
    }
}

/** A reply that ends asking the person to pick (lib/asks.blood): its words, then its choices as buttons
 *  where its list was, a tap sending that answer. Several questions show one at a time and go as one
 *  message after the last. */
@Composable
private fun AskView(ask: Asking, picked: (index: Int, count: Int, question: Int) -> Unit, send: (String) -> Unit) {
    var step by remember { mutableIntStateOf(0) }
    var picks by remember { mutableStateOf(List(ask.several.size) { "" }) }
    val still = LocalStill.current
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        if (ask.body.isNotEmpty()) MarkdownView(remember(ask.body) { linkReply(ask.body) }, Modifier.padding(vertical = 2.dp))
        if (ask.several.isEmpty()) Options(ask.choices, "", "Send this as your answer") { picked(ask.choices.indexOf(it), ask.choices.size, 0); send(it) } else AnimatedContent(
            step,
            transitionSpec = {
                val way = if (targetState > initialState) 1 else -1
                if (still) fadeIn(snap()) togetherWith fadeOut(snap()) else slideInHorizontally(tween(Beat.roomMs.toInt())) { way * it } togetherWith slideOutHorizontally(tween(Beat.roomMs.toInt())) { -way * it } using null // its row's room makes the height
            },
            label = "question",
        ) { at ->
            val q = ask.several[at]
            val last = at + 1 == ask.several.size
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(q.lead, Modifier.weight(1f), Ink.fg, style = Face.reply)
                    Text("${at + 1} of ${ask.several.size}", color = Ink.muted, style = Face.micro.digits)
                }
                Options(q.choices, picks[at], if (last) "Send this as your answer" else "Pick this and show the next question") { said ->
                    picked(q.choices.indexOf(said), q.choices.size, at)
                    picks = picks.mapIndexed { i, p -> if (i == at) said else p }
                    if (last) send(answersText(ask.several, picks)) else step = at + 1
                }
                if (at > 0) FinalButton("Previous Question", ButtonKind.Ghost, small = true) { step = at - 1 }
            }
        }
    }
}

/** A subagent's question in the chat of the agent that started it (chat/subagent_questions.blood's kid_cards):
 *  the same choices, whose answer goes to the subagent, a field for the person's own words, and once it
 *  settles who answered. [named]: it says which subagent asks, since several do. */
@Composable
private fun KidAskView(ask: KidAsk, chat: Chat, project: Project, named: Boolean) {
    var typed by rememberSaveable(ask.key) { mutableStateOf("") }
    val live = project.takes(ask)
    val title = project.chat(ask.kid)?.title ?: ""
    val send = { said: String -> project.send(ask.kid, said) }
    Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp)) {
        if (named) Text(title, color = Ink.muted, style = Face.secondary)
        if (live && ask.qs.any { it.choices.isNotEmpty() }) {
            val one = ask.qs.singleOrNull()
            AskView(Asking(one?.lead ?: "", one?.choices ?: emptyList(), if (one == null) ask.qs else emptyList()), project::answered, send)
        } else for (q in ask.qs) Text(q.lead, color = Ink.fg, style = Face.reply)
        val said = if (ask.state == AskedOf.Waits) "" else ask.answered(chat.bot)
        if (said.isNotEmpty()) Text(said, color = Ink.muted, style = Face.secondary)
        // Words being written as the agent answered are kept, and go as an ordinary message.
        if (live || typed.isNotEmpty()) Row(Modifier.border(1.dp, Ink.hairlineHover, Notched()).heightIn(min = Tall.control).padding(start = 14.dp, end = 4.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            Field(typed, { typed = it }, "Or in your own words", Modifier.weight(1f).semantics { contentDescription = "Answer $title in your own words" }, lines = 4, style = Face.reply)
            if (typed.isNotBlank()) FinalButton("Send", small = true) { send(typed.trim()); typed = "" }
        }
    }
}

/** The choices as rows that look like what they are: buttons, each sending its words. */
@Composable
private fun Options(choices: List<String>, picked: String, hint: String, take: (String) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        for (c in choices) Row(
            Modifier.border(1.dp, if (c == picked) Ink.fg else Ink.hairlineHover, Notched()).tap(label = hint, fill = Ink.input) { take(c) }.fillMaxWidth().heightIn(min = Space.row).padding(horizontal = 14.dp, vertical = 10.dp),
            Arrangement.spacedBy(10.dp), Alignment.CenterVertically,
        ) {
            Text(c, Modifier.weight(1f), Ink.fg, style = Face.reply)
            Mark(if (c == picked) "checkmark" else "arrow.up")
        }
    }
}
