package com.wannabespace.finalapp

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.ImageDecoder
import android.graphics.drawable.Animatable as MovingPicture
import android.graphics.drawable.Drawable
import android.net.Uri
import android.view.View
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.ImageView
import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.gestures.rememberTransformableState
import androidx.compose.foundation.gestures.transformable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.wannabespace.finalapp.kit.CopyFailure
import com.wannabespace.finalapp.kit.FileThere
import com.wannabespace.finalapp.kit.Kept
import com.wannabespace.finalapp.kit.Machine
import com.wannabespace.finalapp.kit.PICTURE_MOST
import com.wannabespace.finalapp.kit.Pic
import com.wannabespace.finalapp.kit.Recent
import com.wannabespace.finalapp.kit.ShownKind
import com.wannabespace.finalapp.kit.copiesTag
import com.wannabespace.finalapp.kit.copy
import com.wannabespace.finalapp.kit.kindByExt
import com.wannabespace.finalapp.kit.look
import com.wannabespace.finalapp.kit.pictureAt
import com.wannabespace.finalapp.kit.pruneCopies
import com.wannabespace.finalapp.kit.shownDetail
import com.wannabespace.finalapp.kit.sizeWords
import com.wannabespace.finalapp.kit.svgSize
import com.wannabespace.finalapp.kit.trouble
import java.io.File
import java.nio.ByteBuffer
import java.security.MessageDigest
import java.util.Base64
import java.util.UUID
import kotlin.math.abs
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/** A picture to show: a file on this phone ([machine] null), or one on a machine. [of] is the reply that
 *  shows it: a file written again under its name is looked at again for a later one. */
internal data class PictureRef(val machine: Machine?, val path: String, val alt: String = "", val of: String = "") {
    /** Its path as a person writes it: `~/`, which the scripts are given as `/~/`. */
    val said: String get() = if (path.startsWith("/~/")) path.drop(1) else path
    val place: String get() = (machine?.id ?: "") + "\n" + path
    val id: String get() = of + "\n" + place
}

/** What a picture is while it comes: coming, here (its file, which plays when it [moves]), or why not, in
 *  the words the Mac uses, with what came. */
internal sealed interface Shown {
    data object Coming : Shown
    data class Here(val image: ImageBitmap, val file: File, val moves: Boolean = false) : Shown
    data class Not(val why: String, val file: File? = null, val again: Boolean = false) : Shown
}

internal const val GONE = "Not there any more"
internal const val SHUT = "It may not be read there"

/** The files brought from machines (the kit's Copies.kt): each in a folder of its own named by its place,
 *  its size and when it last changed, so one written again is brought again, under its own name. */
internal object Copies {
    private fun key(r: PictureRef) = copiesTag(r.machine?.id ?: "") + MessageDigest.getInstance("SHA-256").digest(r.place.toByteArray()).take(12).joinToString("") { "%02x".format(it) }

    fun file(r: PictureRef, there: FileThere.Whole) = File(Kept.copies, "${key(r)}-${there.bytes}-${there.stamp}/${File(r.path).name}")

    /** The copy brought last, for a machine that does not answer. */
    fun last(r: PictureRef): File? = key(r).let { k -> Kept.copies.listFiles { f -> f.name.startsWith(k) } }?.sortedByDescending { it.lastModified() }?.map { File(it, File(r.path).name) }?.firstOrNull { it.exists() }?.also { it.parentFile?.setLastModified(System.currentTimeMillis()) }

    /** Brings what is not here yet, and keeps the copies under their most; one used again is the newest. */
    suspend fun bring(r: PictureRef, m: Machine, there: FileThere.Whole, heard: (Long) -> Unit = {}): File {
        val f = file(r, there)
        if (!f.exists()) {
            m.copy(r.path, there, f, heard)
            withContext(Dispatchers.IO) { pruneCopies(Kept.copies, f.parentFile!!.name) }
        }
        f.parentFile?.setLastModified(System.currentTimeMillis())
        return f
    }

    /** Why a fetch failed, in words: nothing here tries again by itself. */
    fun why(e: Exception, m: Machine): String = (e as? CopyFailure)?.words ?: trouble(e.message ?: "", m.name).replace("; trying again", "")
}

/** Fetches pictures once and keeps them: in memory while the app runs (the 48 used last), on disk across
 *  launches ([Copies]). */
internal object Pictures {
    private val held = Recent<Shown.Here>(48)

    suspend fun load(r: PictureRef): Shown {
        held.get(r.id)?.let { return it }
        val got = fetch(r)
        if (got is Shown.Here) held.put(r.id, got)
        return got
    }

    private suspend fun fetch(r: PictureRef): Shown {
        val m = r.machine ?: return File(r.path).let { if (it.exists()) read(it) else Shown.Not(GONE) }
        return try {
            when (val there = m.look(r.path)) {
                FileThere.Gone -> Shown.Not(GONE)
                FileThere.Shut -> Shown.Not(SHUT)
                is FileThere.Folder -> Shown.Not(shownDetail(ShownKind.Folder, 0, there.items))
                is FileThere.Whole -> if (there.bytes > PICTURE_MOST) Shown.Not("Too large to show here (${sizeWords(there.bytes)})") else read(Copies.bring(r, m, there))
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Copies.last(r)?.let { read(it) } ?: Shown.Not(Copies.why(e, m), again = true)
        }
    }

    private suspend fun read(f: File): Shown = withContext(Dispatchers.IO) {
        var moves = false
        val image = runCatching { bitmap(ImageDecoder.createSource(f)) { moves = it.isAnimated } }.getOrNull()
        if (image == null) null else Shown.Here(image.asImageBitmap(), f, moves)
    } ?: drawSVG(f)?.let { Shown.Here(it.asImageBitmap(), f) } ?: Shown.Not("It is not a picture this phone can show.", f)

    /** An SVG drawn as an image of a page of its own, where no script runs and nothing it names loads. */
    private suspend fun drawSVG(f: File): Bitmap? {
        val d = withContext(Dispatchers.IO) { f.readBytes() }
        if ("<svg" !in String(d.copyOf(minOf(d.size, 4096)))) return null
        return withContext(Dispatchers.Main) {
            val v = WebView(AppModel.app)
            try {
                v.settings.blockNetworkLoads = true
                v.settings.useWideViewPort = true
                v.setBackgroundColor(0)
                // Its shape is its root's, read before it is drawn: nothing here asks the page.
                val (w, h) = svgSize(String(d))
                val high = (SVG_SIDE * h / w).toInt().coerceIn(1, 4 * SVG_SIDE)
                v.setLayerType(View.LAYER_TYPE_SOFTWARE, null)
                v.measure(View.MeasureSpec.makeMeasureSpec(SVG_SIDE, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(high, View.MeasureSpec.EXACTLY))
                v.layout(0, 0, SVG_SIDE, high)
                val loaded = CompletableDeferred<Unit>()
                v.webViewClient = object : WebViewClient() { override fun onPageFinished(view: WebView, url: String) { loaded.complete(Unit) } }
                v.loadDataWithBaseURL(null, "<!doctype html><meta name='viewport' content='width=device-width'><body style='margin:0'><img style='display:block;width:100%' src='data:image/svg+xml;base64,${Base64.getEncoder().encodeToString(d)}'>", "text/html", "utf-8", null)
                withTimeoutOrNull(5000) { loaded.await() } ?: return@withContext null
                val image = Bitmap.createBitmap(SVG_SIDE, high, Bitmap.Config.ARGB_8888)
                // The page is laid out before it is painted, and says nothing of when.
                for (i in 1..20) {
                    delay(50)
                    v.draw(Canvas(image))
                    if (!image.sameAs(Bitmap.createBitmap(SVG_SIDE, high, Bitmap.Config.ARGB_8888))) return@withContext image
                }
                null
            } finally {
                v.destroy()
            }
        }
    }

    private const val SVG_SIDE = 1024

    /** The picture, as large as a phone can use it. */
    private fun bitmap(from: ImageDecoder.Source, seen: (ImageDecoder.ImageInfo) -> Unit = {}): Bitmap = ImageDecoder.decodeBitmap(from) { d, info, _ ->
        seen(info)
        d.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
        d.setTargetSampleSize(maxOf(1, (maxOf(info.size.width, info.size.height) + 4095) / 4096))
    }

    /** Keeps an image for the next send and gives its path: as it is when it is a small PNG or JPEG,
     *  else as a JPEG; null when it is no picture. */
    suspend fun keep(context: Context, from: Uri): String? = withContext(Dispatchers.IO) {
        val data = runCatching { context.contentResolver.openInputStream(from)?.use { it.readBytes() } }.getOrNull() ?: return@withContext null
        val png = data.size > 1 && data[0] == 0x89.toByte() && data[1] == 0x50.toByte()
        val jpeg = data.size > 1 && data[0] == 0xFF.toByte() && data[1] == 0xD8.toByte()
        val file = File(Kept.images, UUID.randomUUID().toString() + if (png && data.size <= MOST) ".png" else ".jpg")
        runCatching {
            if ((png || jpeg) && data.size <= MOST) file.writeBytes(data)
            else file.outputStream().use { bitmap(ImageDecoder.createSource(ByteBuffer.wrap(data))).compress(Bitmap.CompressFormat.JPEG, 80, it) }
            file.path
        }.getOrNull()
    }

    private const val MOST = 1_500_000
}

/** The machine and folder a reply's picture paths are read from, the reply, and its pictures, so the viewer
 *  swipes between them. */
internal class PictureBase(val machine: Machine?, val cwd: String, val of: String, val all: List<PictureRef>)

internal val LocalPictures = compositionLocalOf<PictureBase?> { null }

/** One picture, wherever it is: drawn as it fits (filling its box as a thumbnail), a dither while it
 *  comes, why not when it cannot be; a tap opens the viewer on it among its message's pictures, or offers
 *  what can still be done with it. */
@Composable
internal fun Picture(ref: PictureRef, all: List<PictureRef>, modifier: Modifier = Modifier, fill: Boolean = false) {
    var again by remember { mutableIntStateOf(0) }
    val state by produceState<Shown>(Shown.Coming, ref, again) {
        value = Shown.Coming
        value = Pictures.load(ref)
        said(ref.path, value.let { if (it is Shown.Here) "picture ${it.image.width}x${it.image.height}${if (it.moves) " moves" else ""}" else (it as? Shown.Not)?.why ?: "" })
    }
    var open by remember { mutableStateOf(false) }
    val s = state
    val said = ref.alt.ifEmpty { "Picture" }
    fun tapped() {
        open = true
        AppModel.fileOpen(ShownKind.Image, s is Shown.Here)
    }
    if (s is Shown.Here) Box(modifier.clip(Notched()).clickable(onClickLabel = "Open it full screen", onClick = ::tapped)) {
        Image(s.image, said, if (fill) Modifier.fillMaxSize() else Modifier, contentScale = if (fill) ContentScale.Crop else ContentScale.Fit, alignment = Alignment.TopStart)
        // It plays once opened, as on the Mac.
        if (s.moves) Box(Modifier.align(Alignment.BottomEnd).padding(8.dp).size(Tall.mini).background(Ink.input, Notched()), Alignment.Center) { Mark("play.fill", Ink.fg, 1f) }
    } else Column(
        modifier.clickable(s is Shown.Not, onClickLabel = "What can be done with it", onClick = ::tapped).heightIn(min = Space.tall).background(ditherBrush(if (s is Shown.Coming) 0.25 else 0.12, Ink.grain), Notched())
            .semantics(mergeDescendants = true) { contentDescription = said }.padding(6.dp),
        Arrangement.spacedBy(4.dp, Alignment.CenterVertically), Alignment.CenterHorizontally,
    ) {
        if (s is Shown.Not) {
            Mark("photo")
            if (!fill) Text(s.why, color = Ink.muted, textAlign = TextAlign.Center, style = Face.micro)
        }
    }
    if (open && s is Shown.Not) Ways(ref, s.why, s.file, if (s.again) ({ again += 1 }) else null) { open = false }
    else if (open) {
        val list = if (ref in all) all else listOf(ref)
        PictureViewer(list, list.indexOf(ref)) { open = false }
    }
}

/** A thumbnail's number over its foot, the one its tag in the message has; what it is called says it aloud. */
@Composable
internal fun BoxScope.Number(n: Int) = Text("$n", Modifier.align(Alignment.BottomStart).padding(4.dp).background(Ink.input, Notched()).padding(horizontal = 5.dp).clearAndSetSemantics {}, Ink.fg, style = Face.micro)

/** A reply's image block: one picture as wide as fits up to 400 dp tall, several side by side 200 dp
 *  tall; a picture that names no file reads as its link. */
@Composable
internal fun PictureBlock(pics: List<Pic>) {
    val base = LocalPictures.current
    val named = pics.mapNotNull { p -> pictureAt(p.dest, base?.cwd ?: "").takeIf { it.isNotEmpty() }?.let { PictureRef(base?.machine, it, p.alt, base?.of ?: "") } }
    // A picture as itself; any other file by its kind (Shown.kt), one whose name says none by its first bytes.
    val refs = named.filter { kindByExt(it.path) == ShownKind.Image }
    val all = (base?.all ?: named).filter { kindByExt(it.path) == ShownKind.Image }
    if (refs.size == 1) Picture(refs[0], all, Modifier.heightIn(max = 400.dp))
    else if (refs.isNotEmpty()) Row(Modifier.horizontalScroll(rememberScrollState()), Arrangement.spacedBy(8.dp)) {
        for (r in refs) Picture(r, all, Modifier.height(200.dp).widthIn(120.dp, 320.dp))
    }
    for (r in named) if (r !in refs) ShownFile(r)
    for (p in pics) if (pictureAt(p.dest, base?.cwd ?: "").isEmpty()) Text(styled("[${p.alt.ifEmpty { "image" }}](${p.dest})"), style = Face.reply)
}

/** The file of a path the person asked to open: a picture, else its card, fetched and opened at once. */
@Composable
internal fun PathFile(ref: PictureRef) = if (kindByExt(ref.path) == ShownKind.Image) Picture(ref, listOf(ref), Modifier.fillMaxWidth()) else ShownFile(ref, now = true)

/** Every picture of the phone opens here, full screen: pinch and double tap zoom, a drag pans a zoomed
 *  one, a swipe goes to its message's next, a swipe down closes. */
@Composable
private fun PictureViewer(refs: List<PictureRef>, first: Int, close: () -> Unit) {
    val pager = rememberPagerState(first) { refs.size }
    var zoomed by remember { mutableStateOf(false) }
    val fall = remember { Animatable(0f) }
    val drop = fall.value
    val far = with(LocalDensity.current) { 120.dp.toPx() }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    Dialog(close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        Box(
            Modifier.fillMaxSize().background(Color.Black.copy(alpha = 1 - (abs(drop) / (far * 4)).coerceAtMost(0.7f)))
                .draggable(rememberDraggableState { by -> scope.launch(start = CoroutineStart.UNDISPATCHED) { fall.snapTo(fall.value + by) } }, Orientation.Vertical, enabled = !zoomed, 
                    // It closes by where the throw would carry it, and else springs back with the throw's speed.
                    onDragStopped = { v -> if (abs(fall.value + v * 0.15f) > far) close() else fall.animateTo(0f, room(), v) }),
        ) {
            HorizontalPager(pager, Modifier.fillMaxSize().graphicsLayer { translationY = drop }, userScrollEnabled = !zoomed) { i ->
                ZoomedPicture(refs[i], pager.currentPage == i) { if (pager.currentPage == i) zoomed = it }
            }
            Row(Modifier.fillMaxWidth().windowInsetsPadding(WindowInsets.safeDrawing).padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.background(Ink.input, Notched())) { IconButton("xmark", "Close", Ink.fg, onClick = close) }
                Text(if (refs.size > 1) "${pager.currentPage + 1} of ${refs.size}" else "", Modifier.weight(1f), Color.White, textAlign = TextAlign.Center, style = Face.secondary.digits)
                Box(Modifier.background(Ink.input, Notched())) { IconButton("square.and.arrow.up", "Share", Ink.fg) { scope.launch { (Pictures.load(refs[pager.currentPage]) as? Shown.Here)?.let { context.handOn(it.file, share = true) } } } }
            }
        }
    }
}

/** One picture in the viewer, which zooms up to eight times. */
@Composable
private fun ZoomedPicture(ref: PictureRef, on: Boolean, zoomed: (Boolean) -> Unit) {
    val state by produceState<Shown>(Shown.Coming, ref) { value = Pictures.load(ref) }
    var zoom by remember { mutableFloatStateOf(1f) }
    var pan by remember { mutableStateOf(Offset.Zero) }
    var room by remember { mutableStateOf(IntSize.Zero) }
    fun set(z: Float, by: Offset) {
        zoom = z.coerceIn(1f, 8f)
        val x = room.width * (zoom - 1) / 2
        val y = room.height * (zoom - 1) / 2
        pan = Offset((pan.x + by.x).coerceIn(-x, x), (pan.y + by.y).coerceIn(-y, y))
        zoomed(zoom > 1.01f)
    }
    // A page left goes back to its whole.
    LaunchedEffect(on) { if (!on) { zoom = 1f; pan = Offset.Zero } else zoomed(false) }
    val change = rememberTransformableState { z, by, _ -> set(zoom * z, by) }
    Box(
        Modifier.fillMaxSize().onSizeChanged { room = it }
            .pointerInput(Unit) {
                detectTapGestures(onDoubleTap = { at ->
                    if (zoom > 1.01f) set(1f, -pan) else set(3f, Offset(room.width / 2 - at.x, room.height / 2 - at.y) * 2f)
                })
            }
            .transformable(change, canPan = { zoom > 1.01f }),
        Alignment.Center,
    ) {
        when (val s = state) {
            is Shown.Here -> {
                val at = Modifier.graphicsLayer { scaleX = zoom; scaleY = zoom; translationX = pan.x; translationY = pan.y }
                val moving by produceState<Drawable?>(null, s) { if (s.moves) value = withContext(Dispatchers.IO) { runCatching { ImageDecoder.decodeDrawable(ImageDecoder.createSource(s.file)) }.getOrNull() } }
                val m = moving
                if (m != null) AndroidView({ ImageView(it).apply { setImageDrawable(m); (m as? MovingPicture)?.start() } }, at.fillMaxSize())
                // What is clear shows the app's paper, as on the Mac: black ink on the viewer's black is nothing.
                else Image(s.image, ref.alt.ifEmpty { "Picture" }, at.aspectRatio(s.image.width.toFloat() / s.image.height).background(if (s.image.asAndroidBitmap().hasAlpha()) Ink.body else Color.Black), contentScale = ContentScale.Fit)
            }
            is Shown.Not -> Text(s.why, Modifier.padding(16.dp), Color.White, style = Face.line)
            Shown.Coming -> Spinner(ink = Color.White)
        }
    }
}
