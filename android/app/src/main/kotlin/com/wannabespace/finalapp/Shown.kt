package com.wannabespace.finalapp

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.media.MediaExtractor
import android.media.MediaPlayer
import android.os.StatFs
import android.util.Log
import android.view.Gravity
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.webkit.MimeTypeMap
import android.widget.FrameLayout
import android.widget.VideoView
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.FileProvider
import com.wannabespace.finalapp.kit.FileThere
import com.wannabespace.finalapp.kit.Kept
import com.wannabespace.finalapp.kit.Recent
import com.wannabespace.finalapp.kit.SHOW_HEAD
import com.wannabespace.finalapp.kit.SHOW_TABLE_COLS
import com.wannabespace.finalapp.kit.SHOW_TABLE_ROWS
import com.wannabespace.finalapp.kit.SHOW_TEXT_LINES
import com.wannabespace.finalapp.kit.ShownKind
import com.wannabespace.finalapp.kit.TABLE_ROWS_MOST
import com.wannabespace.finalapp.kit.TextHead
import com.wannabespace.finalapp.kit.head
import com.wannabespace.finalapp.kit.isText
import com.wannabespace.finalapp.kit.kindByExt
import com.wannabespace.finalapp.kit.kindByHead
import com.wannabespace.finalapp.kit.kindWords
import com.wannabespace.finalapp.kit.look
import com.wannabespace.finalapp.kit.numericCol
import com.wannabespace.finalapp.kit.readInline
import com.wannabespace.finalapp.kit.readSheet
import com.wannabespace.finalapp.kit.sheetWidths
import com.wannabespace.finalapp.kit.shownDetail
import com.wannabespace.finalapp.kit.sizeWords
import com.wannabespace.finalapp.kit.sortedRows
import com.wannabespace.finalapp.kit.tabSeparated
import com.wannabespace.finalapp.kit.tableMore
import com.wannabespace.finalapp.kit.textHead
import com.wannabespace.finalapp.kit.textMore
import java.io.File
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import com.wannabespace.finalapp.kit.Sheet as Table

// A reply's file that is no picture (Shown.swift): a table's or a text's head drawn as the Mac draws it,
// fetched as it shows, as a picture is; anything else a card that says its size and fetches only on a tap,
// since the phone may be on cellular, with how far it is and Cancel. A video and a sound play here, on the
// platform's own player, once the person presses play; a table opens full screen, sortable; anything else
// opens in the phone's app for it. What cannot be shown says so in a sentence, and a tap offers what can
// still be done with it. A page is never run here: its source shows as a text's does, and the Mac runs it.

private const val WEB = "A page runs on the Mac, never here"

/** What a shown file's card or its player says, in a debug build's log (tag FinalShown). */
internal fun said(path: String, words: String) { if (AppModel.debuggable) Log.d("FinalShown", File(path).name + "\t" + words) }

/** What a shown file is, as its machine last said. */
private sealed interface State {
    data object Asking : State
    data object There : State
    class Rows(val sheet: Table, val part: Boolean) : State
    class Lines(val head: TextHead) : State
    class Items(val n: Int) : State
    data object Gone : State
    data object Shut : State
    class Failed(val why: String) : State
}

/** One file a reply shows and its copy here, whoever draws it: a fetch goes on while its card is scrolled
 *  away. */
private class FileCopy(val ref: PictureRef) {
    /** Read from its name, else once its first bytes are here. */
    var kind by mutableStateOf(kindByExt(ref.path))
        private set
    var state by mutableStateOf<State>(State.Asking)
        private set
    var bytes by mutableLongStateOf(0)
        private set
    /** How many bytes are here while it comes. */
    var coming by mutableStateOf<Long?>(null)
        private set
    var file by mutableStateOf<File?>(null)
        private set
    /** Why the copy that came cannot be shown on this phone. */
    var cannot by mutableStateOf("")
        private set
    private var there: FileThere = FileThere.Gone
    private var work: Job? = null

    /** Asks its machine what it is, with a table's or a text's head. */
    suspend fun look() {
        val m = ref.machine ?: return
        state = try {
            var d = ByteArray(0)
            if (kind.let { it == null || readInline(it) || it == ShownKind.Web }) m.head(ref.path, SHOW_HEAD).let { there = it.first; d = it.second } else there = m.look(ref.path)
            when (val t = there) {
                FileThere.Gone -> State.Gone
                FileThere.Shut -> State.Shut
                is FileThere.Folder -> { kind = ShownKind.Folder; State.Items(t.items) }
                is FileThere.Whole -> {
                    bytes = t.bytes
                    if (kind == null) kind = kindByHead(d.copyOf(minOf(d.size, 512))) ?: if (isText(d)) ShownKind.Text else ShownKind.Other
                    Copies.file(ref, t).let { if (it.exists()) came(it) }
                    withContext(Dispatchers.Default) { read(d, d.size < t.bytes) }
                }
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Copies.last(ref)?.let { bytes = it.length(); came(it); State.There } ?: State.Failed(Copies.why(e, m))
        }
        said(ref.path, detail)
    }

    private fun read(d: ByteArray, part: Boolean): State = when (kind) {
        ShownKind.Table -> readSheet(d, tabSeparated(ref.path, d), TABLE_ROWS_MOST, part).let { if (it.cols == 0) State.There else State.Rows(it, part) }
        ShownKind.Text, ShownKind.Web -> textHead(d, SHOW_TEXT_LINES, part).let { if (it.lines.isEmpty()) State.There else State.Lines(it) }
        else -> State.There
    }

    /** Brings it whole, going on from what a fetch cut off left, then [done] once it is here. */
    fun fetch(done: (File) -> Unit) {
        file?.let { return done(it) }
        if (work?.isActive == true) return
        work = AppModel.scope.launch {
            if (state is State.Failed) look()
            file?.let { return@launch done(it) }
            val m = ref.machine
            val t = there as? FileThere.Whole
            if (state is State.Failed || m == null || t == null) return@launch
            // Half a gigabyte is left to the phone.
            if (t.bytes > StatFs(Kept.copies.path).availableBytes - 500_000_000) { state = State.Failed("This phone has no room for its ${sizeWords(t.bytes)}."); return@launch }
            coming = 0
            said(ref.path, detail)
            try {
                came(Copies.bring(ref, m, t) { have -> coming.let { if (it != null && (have == t.bytes || have - it > t.bytes / 200)) coming = have } })
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                state = State.Failed(Copies.why(e, m))
            } finally {
                said(ref.path, detail)
                coming = null
            }
            said(ref.path, detail)
            file?.let(done)
        }
    }

    fun cancel() { work?.cancel() }

    private suspend fun came(f: File) {
        cannot = when {
            bytes == 0L -> "It is empty"
            (kind == ShownKind.Video || kind == ShownKind.Audio) && !withContext(Dispatchers.IO) { plays(f) } -> "This phone cannot play it"
            else -> ""
        }
        file = f
    }

    /** Its card's second line. */
    val detail: String get() {
        val k = kind ?: ShownKind.Other
        val far = ref.machine?.let { " on ${it.name}" } ?: ""
        coming?.let { return (if (it < 1024 * 1024) sizeWords(it) else "%.1f MB".format(it / 1048576.0)) + " of " + sizeWords(bytes) }
        return when (val s = state) {
            State.Asking -> kindWords(k) + far
            State.There, is State.Lines -> if (bytes == 0L) "${kindWords(k)}$far · Empty" else shownDetail(k, bytes) + far +
                if (k == ShownKind.Web) "" else if (cannot.isNotEmpty()) " · $cannot" else if (file != null) "" else if (willPlay) " · Tap to load" else " · This phone cannot play it"
            is State.Rows -> shownDetail(k, bytes) + far
            is State.Items -> shownDetail(ShownKind.Folder, 0, s.n) + far
            State.Gone -> GONE
            State.Shut -> SHUT
            is State.Failed -> s.why.removeSuffix(".") + ". Tap to try again"
        }
    }

    /** Whether what its name says is one Android plays: said before it is fetched. */
    private val willPlay: Boolean get() = File(ref.path).extension.lowercase() !in listOf("avi", "aiff", "aif")

    companion object {
        private val held = Recent<FileCopy>(64)
        fun of(r: PictureRef): FileCopy = held.get(r.id) ?: FileCopy(r).also { held.put(r.id, it) }

        /** Whether the platform's player takes [f], its picture too when it has one. */
        private fun plays(f: File): Boolean = runCatching {
            val e = MediaExtractor()
            val seen = try {
                e.setDataSource(f.path)
                (0 until e.trackCount).any { e.getTrackFormat(it).getString("mime").orEmpty().startsWith("video/") }
            } finally {
                e.release()
            }
            val p = MediaPlayer()
            try {
                p.setDataSource(f.path)
                p.prepare()
                p.duration > 0 && (!seen || p.trackInfo.any { it.trackType == MediaPlayer.TrackInfo.MEDIA_TRACK_TYPE_VIDEO })
            } finally {
                p.release()
            }
        }.getOrDefault(false)
    }
}

/** One shown file of a reply, by its kind; [now]: the person asked for it by its path, so it is fetched and
 *  opened with no other tap. */
@Composable
internal fun ShownFile(ref: PictureRef, now: Boolean = false) {
    val copy = remember(ref.id) { FileCopy.of(ref) }
    val kind = copy.kind ?: ShownKind.Other
    if (kind == ShownKind.Image) return Picture(ref, listOf(ref))
    val name = ref.alt.ifEmpty { File(ref.path).name }
    val context = LocalContext.current
    var open by remember { mutableStateOf(false) }
    var ways by remember { mutableStateOf(false) }

    fun shown(here: Boolean) {
        if (!here) ways = true
        AppModel.fileOpen(copy.kind ?: ShownKind.Other, here)
    }

    /** Fetches what has not come, then opens it here or in the phone's app for it; what cannot be shown
     *  offers what can still be done with it. */
    fun tap() {
        val s = copy.state
        when {
            copy.coming != null || s == State.Asking -> {}
            s is State.Rows -> { open = true; shown(true) }
            s !is State.Lines && s != State.There && s !is State.Failed || copy.bytes == 0L && s !is State.Failed -> shown(false)
            else -> copy.fetch { f ->
                if (copy.kind == ShownKind.Web || copy.cannot.isNotEmpty()) shown(false)
                else if (copy.kind == ShownKind.Video || copy.kind == ShownKind.Audio) { open = true; shown(true) }
                else shown(context.handOn(f))
            }
        }
    }
    LaunchedEffect(copy) {
        if (copy.state == State.Asking) copy.look()
        if (now && copy.state == State.There) tap()
    }
    when (val s = copy.state) {
        is State.Rows -> TableCard(s, name, copy.detail + if (s.part) ", its start shown" else "", ::tap)
        is State.Lines -> TextCard(ref, s.head, if (kind == ShownKind.Web) WEB else if (copy.coming != null || copy.cannot.isNotEmpty()) copy.detail else textMore(s.head), ::tap)
        else -> Card(Modifier.fillMaxWidth()) {
            Row(Modifier.clickable(onClick = ::tap).padding(start = 12.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Mark(when (kind) { ShownKind.Video -> "film"; ShownKind.Audio -> "waveform"; ShownKind.Folder -> "folder"; else -> "doc" }, side = 24.dp)
                Column(Modifier.weight(1f).padding(vertical = 10.dp), Arrangement.spacedBy(2.dp)) {
                    Text(name, color = Ink.fg, maxLines = 1, overflow = TextOverflow.MiddleEllipsis, style = Face.line)
                    Text(copy.detail, color = Ink.muted, maxLines = 2, overflow = TextOverflow.Ellipsis, style = Face.secondary.digits)
                }
                if (copy.coming != null) {
                    Spinner()
                    IconButton("xmark", "Cancel", onClick = copy::cancel)
                }
            }
        }
    }
    if (ways) Ways(ref, if (kind == ShownKind.Web) WEB else copy.detail, copy.file) { ways = false }
    if (open) Viewer(name, copy.file, { open = false }) {
        val s = copy.state
        val f = copy.file
        if (s is State.Rows) TablePage(s.sheet) else if (f != null) Player(f, kind == ShownKind.Video)
    }
}

@Composable
private fun TableCard(s: State.Rows, name: String, detail: String, tap: () -> Unit) {
    val rows = remember(s) { s.sheet.rows.take(SHOW_TABLE_ROWS) }
    val widths = remember(s) { sheetWidths(s.sheet.head, rows, SHOW_TABLE_COLS) }
    val right = remember(s) { widths.indices.map { numericCol(rows, it) } }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Card(Modifier.fillMaxWidth()) {
            Column(Modifier.clickable(onClickLabel = "Open it full screen", onClick = tap).padding(vertical = 4.dp)) {
                Column(Modifier.horizontalScroll(rememberScrollState())) {
                    Cells(s.sheet.head, widths, right, head = true)
                    for (r in rows) Cells(r, widths, right)
                }
                tableMore(s.sheet, SHOW_TABLE_ROWS, SHOW_TABLE_COLS).let { if (it.isNotEmpty()) Text(it, Modifier.padding(horizontal = 10.dp, vertical = 8.dp), Ink.muted, style = Face.secondary) }
            }
        }
        Text("$name · $detail", color = Ink.muted, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.secondary)
    }
}

@Composable
private fun Cells(cells: List<String>, widths: List<Double>, right: List<Boolean>, head: Boolean = false, tap: ((Int) -> Unit)? = null) = Row {
    for (k in widths.indices) Text(
        cells[k], (if (tap != null) Modifier.clickable { tap(k) }.heightIn(min = Tall.control).wrapContentHeight() else Modifier.padding(vertical = 6.dp)).padding(horizontal = 10.dp).width((widths[k] + 8).dp),
        if (head) Ink.muted else Ink.fg, textAlign = if (right[k]) TextAlign.End else TextAlign.Start, maxLines = 1, overflow = TextOverflow.Ellipsis, style = if (head) Face.lineStrong else Face.line,
    )
}

@Composable
private fun TextCard(ref: PictureRef, h: TextHead, under: String, tap: () -> Unit) = Card(Modifier.fillMaxWidth()) {
    Column(Modifier.clickable(onClickLabel = "Open it", onClick = tap).padding(12.dp), Arrangement.spacedBy(6.dp)) {
        Text(ref.said, color = Ink.muted, maxLines = 1, overflow = TextOverflow.MiddleEllipsis, style = Face.micro)
        // A line of any length: past the screen's few widths it is the whole file's to show.
        Text(h.lines.joinToString("\n") { it.take(400) }, Modifier.horizontalScroll(rememberScrollState()), Ink.fg, softWrap = false, style = Face.command)
        if (under.isNotEmpty()) Text(under, color = Ink.muted, style = Face.secondary.digits)
    }
}

/** What can still be done with a file that cannot be shown: try again, hand on what came, copy its path. */
@Composable
internal fun Ways(ref: PictureRef, why: String, file: File?, again: (() -> Unit)? = null, close: () -> Unit) {
    val context = LocalContext.current
    LaunchedEffect(Unit) { said(ref.path, "ways: $why${if (again != null) " | Try Again" else ""}${if (file != null) " | Share" else ""} | Copy Path") }
    AlertDialog(
        close, {
            if (again != null) FinalButton("Try Again") { close(); again() }
            else if (file != null) FinalButton("Share…") { close(); context.handOn(file, share = true) }
        },
        dismissButton = { FinalButton("Copy Path") { close(); context.copy(ref.said) } },
        title = { Text(File(ref.path).name, style = Face.command) }, text = { Text(why, style = Face.line) }, shape = RectangleShape, containerColor = Ink.body,
    )
}

/** Opens [f] in the phone's app for it, or with [share], or where no app takes it, offers it to every one
 *  that takes a file; whether any did. */
internal fun Context.handOn(f: File, share: Boolean = false): Boolean {
    val uri = FileProvider.getUriForFile(this, "$packageName.files", f)
    // A source is a text to every app that shows one; text/x-python is to none.
    val type = if (kindByExt(f.name) == ShownKind.Text) "text/plain" else MimeTypeMap.getSingleton().getMimeTypeFromExtension(f.extension.lowercase()) ?: "application/octet-stream"
    fun go(i: Intent) = try { startActivity(i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)); true } catch (e: ActivityNotFoundException) { false }
    val sent = Intent(Intent.ACTION_SEND).setType(type).putExtra(Intent.EXTRA_STREAM, uri).apply { clipData = ClipData.newRawUri(f.name, uri) }
    val opened = !share && go(Intent(Intent.ACTION_VIEW).setDataAndType(uri, type))
    said(f.path, if (opened) "opened as $type" else "shared as $type")
    return opened || go(Intent.createChooser(sent, null))
}

/** A shown file full screen: Close, its name and Share over it. */
@Composable
private fun Viewer(title: String, file: File?, close: () -> Unit, content: @Composable () -> Unit) {
    val context = LocalContext.current
    Dialog(close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        Column(Modifier.fillMaxSize().background(Ink.body).windowInsetsPadding(WindowInsets.safeDrawing)) {
            Row(Modifier.fillMaxWidth().heightIn(min = Space.tall).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                IconButton("xmark", "Close", Ink.fg, onClick = close)
                Text(title, Modifier.weight(1f).padding(horizontal = 4.dp), Ink.fg, maxLines = 1, overflow = TextOverflow.MiddleEllipsis, style = Face.line)
                if (file != null) IconButton("square.and.arrow.up", "Share", Ink.fg) { context.handOn(file, share = true) }
            }
            content()
        }
    }
}

/** A table whole, sorted by a tap on a column's head: up, down, then as it was. */
@Composable
private fun TablePage(t: Table) {
    var sort by remember { mutableStateOf<Pair<Int, Boolean>?>(null) }
    val first = remember(t) { t.rows.take(200) }
    // With room for the sorted column's mark.
    val widths = remember(t) { sheetWidths(t.head.map { "$it  " }, t.rows, t.cols) }
    val right = remember(t) { widths.indices.map { numericCol(first, it) } }
    val order = remember(t, sort) { sort?.let { sortedRows(t.rows, it.first, it.second) } ?: t.rows.indices.toList() }
    val head = t.head.mapIndexed { k, h -> if (sort?.first == k) h + if (sort!!.second) " ↓" else " ↑" else h }
    LazyColumn(Modifier.fillMaxSize().horizontalScroll(rememberScrollState())) {
        stickyHeader { Box(Modifier.background(Ink.body)) { Cells(head, widths, right, head = true) { k -> sort = sort.let { if (it?.first != k) k to false else if (!it.second) k to true else null } } } }
        items(order) { i ->
            Cells(t.rows[i], widths, right)
            HorizontalDivider(Modifier.width(widths.sumOf { it + 28 }.dp), color = Ink.hairline)
        }
    }
}

/** A video or a sound on the platform's player, paused until the person presses play, and let go as it
 *  closes. It is media to Android, so it is heard with the ringer off. */
@Composable
private fun Player(f: File, video: Boolean) {
    var view by remember { mutableStateOf<VideoView?>(null) }
    var of by remember { mutableIntStateOf(0) }
    var at by remember { mutableIntStateOf(0) }
    var plays by remember { mutableStateOf(false) }
    var held by remember { mutableStateOf<Float?>(null) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(view) {
        var n = 0
        while (true) {
            delay(250)
            val v = view ?: continue
            at = v.currentPosition
            plays = v.isPlaying
            if (n++ % 4 == 0) said(f.path, "player ready=${of > 0} at=${at / 1000.0} of=${of / 1000.0} playing=$plays size=${v.width}x${v.height}")
        }
    }
    DisposableEffect(Unit) { onDispose { view?.stopPlayback() } }
    Column(Modifier.fillMaxSize()) {
        Box(Modifier.weight(1f).fillMaxWidth().background(if (video) Color.Black else Ink.body), Alignment.Center) {
            // In a frame, where it is as large as its shape allows, small or not.
            AndroidView({ c ->
                FrameLayout(c).apply {
                    addView(VideoView(c).apply {
                        setOnPreparedListener { of = duration; seekTo(1) }
                        setOnErrorListener { _, _, _ -> said(f.path, "player failed"); true }
                        setVideoPath(f.path)
                        view = this
                    }, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT, Gravity.CENTER))
                }
            }, Modifier.fillMaxSize())
            if (!video) Mark("waveform", side = 96.dp)
        }
        Row(Modifier.fillMaxWidth().padding(start = 4.dp, end = 16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            IconButton(if (plays) "pause.fill" else "play.fill", if (plays) "Pause" else "Play", Ink.fg) { view?.let { if (it.isPlaying) it.pause() else it.start() } }
            Slider(
                held ?: if (of > 0) at.toFloat() / of else 0f, { held = it }, Modifier.weight(1f).semantics { contentDescription = "Position" },
                onValueChangeFinished = { held?.let { view?.seekTo((it * of).toInt()) }; scope.launch { delay(300); held = null } },
                colors = SliderDefaults.colors(thumbColor = Ink.fg, activeTrackColor = Ink.fg, inactiveTrackColor = Ink.hairline),
            )
            Text(clock(at) + " / " + clock(of), color = Ink.muted, style = Face.secondary.digits)
        }
    }
}

/** A time in a sound or a video: "3:04". */
private fun clock(ms: Int): String = "%d:%02d".format(ms / 60000, ms / 1000 % 60)
