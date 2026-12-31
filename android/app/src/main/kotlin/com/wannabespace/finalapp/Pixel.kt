package com.wannabespace.finalapp

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Canvas as Surface
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.ImageShader
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.wannabespace.finalapp.kit.SPRITE_SIDE
import com.wannabespace.finalapp.kit.sprite
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt
import kotlinx.coroutines.delay

// Final's drawing primitives (kit/pixel.blood over lib/dither.blood): one grid of whole cells, notched
// corners, dithered fades, fields and gauges, and marks drawn from small bitmaps. Every surface takes
// the style from these, never from a hand-drawn rect.

/** [dp] in whole pixels, so every cell is as wide as the next: one cell of the grid is 1, a
 *  decorative field's 2. */
internal fun Density.cells(dp: Float): Float = max(1f, (dp * density).roundToInt().toFloat())
internal const val CELL = 1f
internal const val FIELD = 2f

/** Ordered dithering on a 4 by 4 Bayer tile: 17 levels. */
internal object Dither {
    private val bayer = intArrayOf(0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5)

    fun on(level: Double, x: Int, y: Int): Boolean {
        val steps = if (level <= 0) 0 else if (level >= 1) 16 else (level * 16 + 0.5).toInt()
        return bayer[(y and 3) * 4 + (x and 3)] < steps
    }

    /** The cells on in [rect] (a grid of [cell] pixels from the canvas's origin), each at the level
     *  [level] (row, column) gives it: one path to fill. */
    inline fun path(rect: Rect, cell: Float, level: (Int, Int) -> Double): Path {
        val p = Path()
        val x0 = (rect.left / cell).roundToInt()
        val y0 = (rect.top / cell).roundToInt()
        val cols = (rect.width / cell).roundToInt()
        for (r in 0 until (rect.height / cell).roundToInt()) {
            var start = -1
            for (c in 0..cols) {
                val lit = c < cols && on(level(r, c), x0 + c, y0 + r)
                if (lit && start < 0) start = c
                if (!lit && start >= 0) {
                    p.addRect(Rect((x0 + start) * cell, (y0 + r) * cell, (x0 + c) * cell, (y0 + r + 1) * cell))
                    start = -1
                }
            }
        }
        return p
    }
}

/** A brush of the pattern at [level] in [ink], one tile repeated. */
@Composable
internal fun ditherBrush(level: Double, ink: Color): ShaderBrush {
    val cell = LocalDensity.current.cells(CELL)
    return remember(level, ink, cell) {
        val side = (cell * 4).toInt()
        val tile = ImageBitmap(side, side)
        val c = Surface(tile)
        val paint = Paint().apply { color = ink; isAntiAlias = false }
        for (y in 0..3) for (x in 0..3) if (Dither.on(level, x, y)) c.drawRect(x * cell, y * cell, (x + 1) * cell, (y + 1) * cell, paint)
        ShaderBrush(ImageShader(tile, TileMode.Repeated, TileMode.Repeated))
    }
}

/** The picked row's fill: the grain checkerboard, notched. */
@Composable
internal fun Modifier.picked(): Modifier = background(ditherBrush(0.5, Ink.grain), Notched())

/** A dithered rule thinning out to its end, in four steps: a section label's. */
@Composable
internal fun DitherRule(modifier: Modifier = Modifier) {
    val ink = Ink.grain
    Canvas(modifier.fillMaxWidth().height(FIELD.dp)) {
        val cell = cells(FIELD)
        val cols = max((size.width / cell).toInt(), 1)
        drawPath(Dither.path(Rect(0f, 0f, size.width, cell), cell) { _, c -> 0.5 - 0.5 * (c * 4 / cols) / 4 }, ink)
    }
}

/** Chrome's corners: two cells and one knocked out of each, so the box steps in. */
internal class Notched(private val step: Dp = 1.dp) : Shape {
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline {
        val s = density.cells(step.value)
        val w = size.width
        val h = size.height
        val p = Path()
        p.moveTo(2 * s, 0f)
        for ((x, y) in listOf(
            w - 2 * s to 0f, w - 2 * s to s, w - s to s, w - s to 2 * s, w to 2 * s, w to h - 2 * s, w - s to h - 2 * s, w - s to h - s, w - 2 * s to h - s, w - 2 * s to h,
            2 * s to h, 2 * s to h - s, s to h - s, s to h - 2 * s, 0f to h - 2 * s, 0f to 2 * s, s to 2 * s, s to s, 2 * s to s,
        )) p.lineTo(x, y)
        p.close()
        return Outline.Generic(p)
    }

    override fun equals(other: Any?): Boolean = other is Notched && other.step == step
    override fun hashCode(): Int = step.hashCode()
}

/** A bitmap's rows, "#" where it is lit. */
private fun lit(rows: List<String>, x: Int, y: Int): Boolean = rows.getOrNull(y)?.getOrNull(x) == '#'

/** A bitmap at [scale] dp a cell, centered on whole pixels in a box [side] dp square. */
@Composable
internal fun Bitmap(bits: String, ink: Color, scale: Float = 1f, level: Double = 1.0, side: Dp? = null, label: String? = null) {
    val rows = remember(bits) { bits.split('|') }
    val cols = rows.maxOf { it.length }
    val said = if (label == null) Modifier else Modifier.semantics { contentDescription = label }
    Canvas((if (side == null) Modifier.size((cols * scale).dp, (rows.size * scale).dp) else Modifier.size(side)).then(said)) {
        val cell = cells(scale)
        val ox = floor((size.width - cols * cell) / 2)
        val oy = floor((size.height - rows.size * cell) / 2)
        for (y in rows.indices) for (x in 0 until cols) {
            if (lit(rows, x, y) && Dither.on(level, x, y)) drawRect(ink, Offset(ox + x * cell, oy + y * cell), Size(cell, cell))
        }
    }
}

/** A mark by its symbol's name. */
@Composable
internal fun Mark(symbol: String, ink: Color = Ink.muted, scale: Float = 1f, side: Dp? = null) {
    val logo = logos[symbol] ?: return Bitmap(marks[symbol] ?: Glyph.dot, ink, scale, side = side)
    // A letter, which grows with the text: in a box of a fixed size it would be cut.
    val fit = if (side == null) scale else scale / LocalDensity.current.fontScale
    Box(if (side == null) Modifier else Modifier.size(side), contentAlignment = Alignment.Center) { BasicText(logo, style = Face.logo(13 * fit).copy(color = ink), modifier = Modifier.clearAndSetSemantics {}) }
}

/** One mark becoming another the pixel way: at [p] each cell shows [to]'s where the dither at [p] is
 *  on and [from]'s where it is off, both centered in a box [side] cells square. */
@Composable
internal fun Morph(from: String, to: String, p: Double, ink: Color, scale: Float = 2f, side: Int = 8) {
    val a = from.split('|')
    val b = to.split('|')
    Canvas(Modifier.size((side * scale).dp)) {
        val cell = cells(scale)
        for (y in 0 until side) for (x in 0 until side) {
            val rows = if (Dither.on(p, x, y)) b else a
            if (lit(rows, x - (side - rows[0].length) / 2, y - (side - rows.size) / 2)) drawRect(ink, Offset(x * cell, y * cell), Size(cell, cell))
        }
    }
}

private val ringX = intArrayOf(0, 1, 2, 2, 2, 1, 0, 0)
private val ringY = intArrayOf(0, 0, 0, 1, 2, 2, 2, 1)

/** The working mark: a ring of eight dots, its head stepping one dot every 100 ms with a dithered
 *  tail; with no motion the ring stands at half. */
@Composable
internal fun Spinner(dot: Float = 3f, ink: Color = Ink.working) {
    val still = LocalStill.current
    var head by remember { mutableIntStateOf(0) }
    if (!still) LaunchedEffect(Unit) {
        while (true) {
            delay(100)
            head = (head + 1) % 8
        }
    }
    Canvas(Modifier.size((dot * 3 + CELL * 2).dp).semantics { contentDescription = "Working" }) {
        val cell = cells(CELL)
        val d = dot * cell
        for (k in 0..7) {
            val behind = (head + 8 - k) % 8
            val level = if (still) 0.5 else if (behind < 4) 1 - behind * 0.25 else 0.0
            if (level > 0) drawPath(Dither.path(Rect(Offset(ringX[k] * (d + cell), ringY[k] * (d + cell)), Size(d, d)), cell) { _, _ -> level }, ink)
        }
    }
}

/** A gauge whose density is its reading: solid over [share], a quarter over the rest. */
@Composable
internal fun Gauge(share: Double, ink: Color = Ink.muted, width: Dp? = 40.dp, height: Dp = 8.dp) {
    Canvas((if (width == null) Modifier.fillMaxWidth() else Modifier.width(width)).height(height)) {
        val cell = cells(FIELD)
        val cols = (size.width / cell).toInt()
        val split = (if (share > 0) min(cols, max(1, (share * cols + 0.5).toInt())) else 0) * cell
        drawRect(ink, size = Size(split, size.height))
        drawPath(Dither.path(Rect(split, 0f, size.width, size.height), cell) { _, _ -> 0.25 }, ink)
    }
}

/** The empty chat's picture: a sun half risen over its horizon, the horizon's lines thinning toward
 *  the viewer; [rise] under 1 is the sun still coming up. */
@Composable
internal fun Sunrise(modifier: Modifier, rise: Double = 1.0) {
    val ink = Ink.faint
    Canvas(modifier) { sunrise(rise, ink) }
}

private fun DrawScope.sunrise(rise: Double, ink: Color) {
    val cell = cells(FIELD)
    fun snap(x: Float) = floor(x / cell) * cell
    val horizon = snap(size.height * 0.62f)
    val radius = snap(horizon * 0.95f)
    val mid = snap(size.width / 2)
    val under = snap((1 - rise.coerceIn(0.0, 1.0)).toFloat() * radius)
    for (r in 0 until (horizon / cell).toInt()) {
        val y = r * cell
        val dy = horizon + under - (y + cell / 2)
        if (dy >= radius) continue
        val half = floor(sqrt(radius * radius - dy * dy) / cell + 0.5f) * cell
        val level = 0.2 + 0.8 * (y / horizon)
        drawPath(Dither.path(Rect(mid - half, y, mid + half, y + cell), cell) { _, _ -> level }, ink)
    }
    var y = horizon
    var gap = cell
    var level = 1.0
    var k = 0
    while (y + cell <= size.height && k < 6) {
        val at = level
        drawPath(Dither.path(Rect(0f, y, size.width, y + cell), cell) { _, _ -> at }, ink)
        y += cell + gap
        gap += cell
        level *= 0.6
        k += 1
    }
}

/** A cover in [ink] whose lower edge has come down to [front] (0..1): solid under it, dithered away
 *  over a band above it. The first launch prints the screen top to bottom through it. */
@Composable
internal fun Curtain(front: Double, ink: Color, modifier: Modifier) {
    val edgeInk = Ink.faint
    Canvas(modifier) {
        val cell = cells(FIELD)
        val rows = 24
        val band = rows * cell
        val edge = floor(front.toFloat() * (size.height + band) / cell) * cell
        val top = edge - band
        if (top >= size.height) return@Canvas
        if (edge < size.height) drawRect(ink, Offset(0f, max(0f, edge)), Size(size.width, size.height - max(0f, edge)))
        drawPath(Dither.path(Rect(0f, top, size.width, edge), cell) { r, _ -> (r + 0.5) / rows }, ink)
        if (edge < size.height) drawPath(Dither.path(Rect(0f, edge, size.width, edge + cell), cell) { _, _ -> 0.5 }, edgeInk)
    }
}

/** A bot's avatar: its seed's sprite (the kit's, the Mac's lib/sprite), in its hue, its shade cells
 *  that hue dithered half on. */
@Composable
internal fun Avatar(seed: ULong, side: Dp = 32.dp) {
    val hues = Ink.hues
    val s = remember(seed) { sprite(seed, hues.size) }
    val ink = hues[s.hue % hues.size]
    Canvas(Modifier.size(side)) {
        val fine = cells(CELL)
        val cell = max(1f, floor(size.width / SPRITE_SIDE / fine)) * fine
        for (y in 0 until SPRITE_SIDE) for (x in 0 until SPRITE_SIDE) {
            val v = s.at(x, y)
            if (v != 0) drawPath(Dither.path(Rect(Offset(x * cell, y * cell), Size(cell, cell)), fine) { _, _ -> if (v == 2) 0.5 else 1.0 }, ink)
        }
    }
}
