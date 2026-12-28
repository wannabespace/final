package com.wannabespace.finalapp

import android.content.Context
import android.graphics.ImageDecoder
import android.net.Uri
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
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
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
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.wannabespace.finalapp.kit.Fetched
import com.wannabespace.finalapp.kit.Kept
import com.wannabespace.finalapp.kit.Machine
import com.wannabespace.finalapp.kit.PICTURE_MOST
import com.wannabespace.finalapp.kit.Pic
import com.wannabespace.finalapp.kit.Recent
import com.wannabespace.finalapp.kit.SSHFailure
import com.wannabespace.finalapp.kit.Script
import com.wannabespace.finalapp.kit.pictureAt
import com.wannabespace.finalapp.kit.prunePictures
import com.wannabespace.finalapp.kit.readFetch
import com.wannabespace.finalapp.kit.trouble
import java.io.File
import java.nio.ByteBuffer
import java.security.MessageDigest
import java.util.UUID
import kotlin.math.abs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** A picture to show: a file on this phone ([machine] null), or one on a machine, read over its
 *  connection's second channel with Script.picture. */
internal data class PictureRef(val machine: Machine?, val path: String, val alt: String = "") {
    val id: String get() = (machine?.id ?: "") + "\n" + path
}

/** What a picture is while it comes: coming, here, or why not, in the words the Mac uses. */
internal sealed interface Shown {
    data object Coming : Shown
    data class Here(val image: ImageBitmap) : Shown
    data class Not(val why: String) : Shown
}

/** Fetches pictures once and keeps them: in memory while the app runs (the 48 used last), on disk across
 *  launches (under PICTURES_KEPT together, the oldest going, as the Mac keeps its copies). */
internal object Pictures {
    private val held = Recent<ImageBitmap>(48)
    private const val GONE = "Not there any more"

    suspend fun load(r: PictureRef): Shown {
        held.get(r.id)?.let { return Shown.Here(it) }
        val got = withContext(Dispatchers.IO) { fetch(r) }
        if (got is Shown.Here) held.put(r.id, got.image)
        return got
    }

    private suspend fun fetch(r: PictureRef): Shown {
        val here = File(r.path)
        val m = r.machine
        if (m == null || here.exists()) return decode(here)?.let { Shown.Here(it) } ?: Shown.Not(GONE)
        val name = MessageDigest.getInstance("SHA-256").digest(r.id.toByteArray()).take(12).joinToString("") { "%02x".format(it) }
        val cache = File(Kept.images, "$name.img")
        decode(cache)?.let {
            // Used again: it is the newest, so it goes last.
            cache.setLastModified(System.currentTimeMillis())
            return Shown.Here(it)
        }
        val out = try {
            withContext(Dispatchers.Main) { m.run(Script.picture, listOf(r.path, "$PICTURE_MOST")) }
        } catch (e: SSHFailure) {
            return Shown.Not(trouble(e.message ?: "", m.name))
        }
        return when (val got = readFetch(out)) {
            Fetched.Gone -> Shown.Not(GONE)
            is Fetched.Big -> Shown.Not("Too large to show here (${sizeWords(got.bytes)})")
            is Fetched.Dir -> Shown.Not("Folder · ${got.items} ${if (got.items == 1) "item" else "items"}")
            is Fetched.Head -> Shown.Not("It is not a picture this phone can show.")
            is Fetched.Failed -> Shown.Not(got.why)
            is Fetched.Bytes -> {
                cache.writeBytes(got.data)
                val image = decode(cache)
                if (image == null) {
                    cache.delete()
                    Shown.Not("It is not a picture this phone can show.")
                } else {
                    prunePictures(Kept.images)
                    Shown.Here(image)
                }
            }
        }
    }

    private fun decode(f: File): ImageBitmap? = if (!f.exists()) null else runCatching { bitmap(ImageDecoder.createSource(f)).asImageBitmap() }.getOrNull()

    /** The picture, as large as a phone can use it. */
    private fun bitmap(from: ImageDecoder.Source): android.graphics.Bitmap = ImageDecoder.decodeBitmap(from) { d, info, _ ->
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
            else file.outputStream().use { bitmap(ImageDecoder.createSource(ByteBuffer.wrap(data))).compress(android.graphics.Bitmap.CompressFormat.JPEG, 80, it) }
            file.path
        }.getOrNull()
    }

    private const val MOST = 1_500_000
}

/** The machine and folder a reply's picture paths are read from, and its pictures, so the viewer swipes
 *  between them. */
internal class PictureBase(val machine: Machine?, val cwd: String, val all: List<PictureRef>)

internal val LocalPictures = compositionLocalOf<PictureBase?> { null }

/** One picture, wherever it is: drawn as it fits (filling its box as a thumbnail), a dither while it
 *  comes, why not when it cannot be; a tap opens the viewer on it among its message's pictures. */
@Composable
internal fun Picture(ref: PictureRef, all: List<PictureRef>, modifier: Modifier = Modifier, fill: Boolean = false) {
    val state by produceState<Shown>(Shown.Coming, ref) { value = Pictures.load(ref) }
    var open by remember { mutableStateOf(false) }
    val s = state
    val said = ref.alt.ifEmpty { "Picture" }
    if (s is Shown.Here) Image(
        s.image, said, modifier.clip(Notched()).clickable(onClickLabel = "Open it full screen") { open = true },
        contentScale = if (fill) ContentScale.Crop else ContentScale.Fit, alignment = Alignment.TopStart,
    ) else Column(
        modifier.heightIn(min = 56.dp).background(ditherBrush(if (s is Shown.Coming) 0.25 else 0.12, Ink.grain), Notched())
            .semantics(mergeDescendants = true) { contentDescription = said }.padding(6.dp),
        Arrangement.spacedBy(4.dp, Alignment.CenterVertically), Alignment.CenterHorizontally,
    ) {
        if (s is Shown.Not) {
            Mark("photo")
            if (!fill) Text(s.why, color = Ink.muted, textAlign = TextAlign.Center, style = Face.micro)
        }
    }
    if (open) {
        val list = if (ref in all) all else listOf(ref)
        PictureViewer(list, list.indexOf(ref)) { open = false }
    }
}

/** A reply's image block: one picture as wide as fits up to 400 dp tall, several side by side 200 dp
 *  tall; a picture that names no file reads as its link. */
@Composable
internal fun PictureBlock(pics: List<Pic>) {
    val base = LocalPictures.current
    val refs = pics.mapNotNull { p -> pictureAt(p.dest, base?.cwd ?: "").takeIf { it.isNotEmpty() }?.let { PictureRef(base?.machine, it, p.alt) } }
    val all = base?.all?.ifEmpty { null } ?: refs
    if (refs.size == 1) Picture(refs[0], all, Modifier.heightIn(max = 400.dp))
    else if (refs.isNotEmpty()) Row(Modifier.horizontalScroll(rememberScrollState()), Arrangement.spacedBy(8.dp)) {
        for (r in refs) Picture(r, all, Modifier.height(200.dp).widthIn(120.dp, 320.dp))
    }
    for (p in pics) if (pictureAt(p.dest, base?.cwd ?: "").isEmpty()) Text(styled("[${p.alt.ifEmpty { "image" }}](${p.dest})"), style = Face.reply)
}

/** Every picture of the phone opens here, full screen: pinch and double tap zoom, a drag pans a zoomed
 *  one, a swipe goes to its message's next, a swipe down closes. */
@Composable
private fun PictureViewer(refs: List<PictureRef>, first: Int, close: () -> Unit) {
    val pager = rememberPagerState(first) { refs.size }
    var zoomed by remember { mutableStateOf(false) }
    var drop by remember { mutableFloatStateOf(0f) }
    val far = with(LocalDensity.current) { 120.dp.toPx() }
    Dialog(close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        Box(
            Modifier.fillMaxSize().background(Color.Black.copy(alpha = 1 - (abs(drop) / (far * 4)).coerceAtMost(0.7f)))
                .draggable(rememberDraggableState { drop += it }, Orientation.Vertical, enabled = !zoomed, onDragStopped = { if (abs(drop) > far) close() else drop = 0f }),
        ) {
            HorizontalPager(pager, Modifier.fillMaxSize().graphicsLayer { translationY = drop }, userScrollEnabled = !zoomed) { i ->
                ZoomedPicture(refs[i], pager.currentPage == i) { if (pager.currentPage == i) zoomed = it }
            }
            Row(Modifier.fillMaxWidth().windowInsetsPadding(WindowInsets.safeDrawing).padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.background(Ink.input, Notched())) { IconButton("xmark", "Close", Ink.fg, onClick = close) }
                if (refs.size > 1) Text("${pager.currentPage + 1} of ${refs.size}", Modifier.weight(1f).padding(end = 48.dp), Color.White, textAlign = TextAlign.Center, style = Face.secondary.digits)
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
            is Shown.Here -> Image(s.image, ref.alt.ifEmpty { "Picture" }, Modifier.fillMaxSize().graphicsLayer { scaleX = zoom; scaleY = zoom; translationX = pan.x; translationY = pan.y }, contentScale = ContentScale.Fit)
            is Shown.Not -> Text(s.why, Modifier.padding(16.dp), Color.White, style = Face.line)
            Shown.Coming -> Spinner(ink = Color.White)
        }
    }
}
