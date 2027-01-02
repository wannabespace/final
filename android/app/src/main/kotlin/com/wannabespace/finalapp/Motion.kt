package com.wannabespace.finalapp

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.dp
import java.time.Instant
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest

// The motion system (kit/motion.blood near appear): what the person opened fades in where it opens,
// and stepped beats for frequent acts, struck only for what the person sees. The system's own
// "remove animations" ends them at once.

/** A beat: when [value] changes, [content] is drawn at steps 0 until [steps] with what was there
 *  before, then settles (null). Striking it again starts over; with no motion the end shows at once. */
@Composable
internal fun <T> Stepped(value: T, steps: Int, content: @Composable (step: Int?, before: T?) -> Unit) {
    val still = LocalStill.current
    var step by remember { mutableStateOf<Int?>(null) }
    var before by remember { mutableStateOf<T?>(null) }
    var last by remember { mutableStateOf(value) }
    LaunchedEffect(value) {
        val was = last
        last = value
        if (still || was == value) return@LaunchedEffect
        before = was
        for (k in 0 until steps) {
            step = k
            delay(Beat.stepMs)
        }
        step = null
        before = null
    }
    content(step, before)
}

/** How far a morph is at step [k]: a quarter, a half, three quarters. */
internal fun morphAt(k: Int): Double = (k + 1).toDouble() / (Beat.morphSteps + 1)

/** Numbers that are new rise into place through a clip, 9 dp to 0 in three steps. */
@Composable
internal fun <T> Roll(value: T, content: @Composable () -> Unit) {
    Stepped(value, Beat.rollSteps) { step, _ ->
        Box(Modifier.clipToBounds()) { Box(Modifier.offset(y = if (step == null) 0.dp else (9 - 3 * (step + 1)).dp)) { content() } }
    }
}

/** Every room made for what comes and closed after what went: a spring, so one sent elsewhere goes on at its speed. */
internal fun <T> room() = spring<T>(dampingRatio = Spring.DampingRatioNoBouncy, stiffness = 440f)

/** Says that the row it is in is opened or closed from its top, which then stays under the finger (Room). */
internal val LocalStay = staticCompositionLocalOf<() -> Unit> { {} }

/** A row as tall as what is in it, by way of a spring: what comes in it is uncovered from the top down, and the rows
 *  around it move with its foot, frame for frame. [fresh]: it has just come, and opens from nothing. [hold] is told how
 *  much it grew each frame after its own line was tapped (LocalStay), to scroll by as much. */
@Composable
internal fun Room(fresh: Boolean = false, hold: (Int) -> Unit = {}, content: @Composable () -> Unit) {
    val still = LocalStill.current
    val tall = remember { Animatable(if (fresh && !still) 0f else -1f) }
    val want = remember { mutableIntStateOf(-1) }
    val held = remember { booleanArrayOf(false) }
    val holds by rememberUpdatedState(hold)
    LaunchedEffect(Unit) {
        snapshotFlow { want.intValue }.collectLatest { to ->
            if (to < 0) return@collectLatest
            if (tall.value < 0) return@collectLatest tall.snapTo(to.toFloat()).let {}
            var was = tall.value.roundToInt()
            val step = { now: Float ->
                val h = now.roundToInt()
                if (held[0] && h != was) holds(h - was)
                was = h
            }
            if (still) { tall.snapTo(to.toFloat()); step(tall.value) } else tall.animateTo(to.toFloat(), room()) { step(value) }
            held[0] = false
        }
    }
    CompositionLocalProvider(LocalStay provides { held[0] = true }) {
        Layout(content, Modifier.clipToBounds()) { inside, limits ->
            val all = inside.map { it.measure(limits.copy(minHeight = 0)) }
            val h = all.maxOfOrNull { it.height } ?: 0
            want.intValue = h
            layout(all.maxOfOrNull { it.width } ?: 0, if (tall.value < 0) h else tall.value.roundToInt().coerceAtLeast(0)) { for (p in all) p.place(0, 0) }
        }
    }
}

/** What the person opened fades in where it opens; what goes, goes at once. */
@Composable
internal fun Appear(shown: Boolean, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    AnimatedVisibility(shown, modifier, enter = fadeIn(tween(200)), exit = ExitTransition.None) { content() }
}

/** The time, again every [everyMs]. */
@Composable
internal fun now(everyMs: Long): Instant = produceState(Instant.now(), everyMs) {
    while (true) {
        value = Instant.now()
        delay(everyMs)
    }
}.value

/** The first launch's set piece, once per install: the screen prints top to bottom through a dithered
 *  curtain, the sun rises and the title sets in. A tap ends it; nothing waits for it. */
@Composable
internal fun Hello(done: () -> Unit) {
    val still = LocalStill.current
    var k by remember { mutableIntStateOf(0) }
    LaunchedEffect(Unit) {
        if (!still) for (i in 1..Beat.helloSteps) {
            delay(Beat.stepMs)
            k = i
        }
        done()
    }
    val p = k.toDouble() / Beat.helloSteps
    Box(
        Modifier.fillMaxSize().clearAndSetSemantics {}.clickable(remember { MutableInteractionSource() }, null, onClick = done),
        Alignment.Center,
    ) {
        Curtain(p, Ink.surface, Modifier.fillMaxSize())
        Column(Modifier.alpha(if (p < 0.95) 1f else 0f), Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally) {
            Sunrise(Modifier.size(240.dp, 84.dp), ((p - 0.3) / 0.5).coerceIn(0.0, 1.0))
            val set = ((p - 0.55) / 0.35).coerceIn(0.0, 1.0).toFloat()
            Text("Final", Modifier.drawWithContent { clipRect(right = size.width * set) { this@drawWithContent.drawContent() } }, Ink.fg, style = Face.pixelTitle)
        }
    }
}
