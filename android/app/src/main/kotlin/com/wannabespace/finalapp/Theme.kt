package com.wannabespace.finalapp

import android.content.res.AssetManager
import android.provider.Settings
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

internal val LocalInks = staticCompositionLocalOf { lightInks }

/** The theme's colours (kit/theme.blood): every colour comes from here. */
internal val Ink: Inks @Composable @ReadOnlyComposable get() = LocalInks.current

/** Only what a finger needs that a pointer does not is set here: a press must read under the finger. */
internal val Inks.pressed: Color get() = fg.copy(alpha = if (dark) 0.10f else 0.14f)

/** Whether the person asked the system for no motion. */
internal val LocalStill = staticCompositionLocalOf { false }

/** The type scale (kit/theme.blood's TEXT_*), set for a phone held at arm's length: the Mac's 14-point
 *  replies are 16 here, and every size follows the system's font size. */
internal object Face {
    lateinit var sans: FontFamily
    lateinit var mono: FontFamily
    lateinit var pixel: FontFamily
    lateinit var marks: FontFamily

    fun load(a: AssetManager) {
        sans = FontFamily(
            Font("Geist-Regular.ttf", a, FontWeight.Normal),
            Font("Geist-Medium.ttf", a, FontWeight.Medium),
            Font("Geist-SemiBold.ttf", a, FontWeight.SemiBold),
            Font("Geist-Bold.ttf", a, FontWeight.Bold),
        )
        mono = FontFamily(Font("GeistMono-Regular.ttf", a, FontWeight.Normal))
        pixel = FontFamily(Font("GeistPixel-Square.ttf", a, FontWeight.Normal))
        marks = FontFamily(Font("FinalMarks.ttf", a, FontWeight.Normal))
    }

    private fun style(size: Double, weight: FontWeight = FontWeight.Normal, family: FontFamily = sans) =
        TextStyle(fontFamily = family, fontWeight = weight, fontSize = size.sp, lineHeight = (size * 1.4).sp)

    fun logo(size: Float) = TextStyle(fontFamily = marks, fontSize = size.sp, lineHeight = size.sp)

    fun text(size: Int, weight: FontWeight = FontWeight.Normal) = style(size.toDouble(), weight)

    val reply by lazy { style(16.0) }
    val row by lazy { style(16.0) }
    val line by lazy { style(15.0) }
    val lineStrong by lazy { style(15.0, FontWeight.Medium) }
    val secondary by lazy { style(13.0) }
    val secondaryStrong by lazy { style(13.0, FontWeight.Medium) }
    val micro by lazy { style(12.0, FontWeight.Medium) }
    val code by lazy { style(13.5, family = mono) }
    val command by lazy { style(13.0, family = mono) }

    /** Geist Pixel Square at the size where one of its pixels is one dp (38 units an em), for one role
     *  only: the empty chat's title. It stays that size, so its pixels stay whole. */
    val pixelTitle: TextStyle
        @Composable get() = with(LocalDensity.current) { TextStyle(fontFamily = pixel, fontSize = 26.31579.dp.toSp()) }
}

/** Numbers of one width, so they do not jump as they change. */
internal val TextStyle.digits: TextStyle get() = copy(fontFeatureSettings = "tnum")

/** The heights of controls, one a size, the same on the iPhone: a mark in a line of text or on a picture,
 *  a small button or a chip, any other button and a field. The least of one with words in it, which grow. */
internal object Tall {
    val mini = 28.dp
    val small = 36.dp
    val control = 44.dp
}

/** Spacing: the Mac's INSET, the transcript's rhythm (16 between its pieces), and the least heights of
 *  rows: a section's label, one line, two lines. */
internal object Space {
    val inset = 8.dp
    val item = 16.dp
    val label = 32.dp
    val row = 48.dp
    val tall = 56.dp
    val column = 16.dp
}

@Composable
internal fun FinalTheme(content: @Composable () -> Unit) {
    val dark = isSystemInDarkTheme()
    val ink = if (dark) darkInks else lightInks
    val context = LocalContext.current
    val still = remember { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
    // What the platform draws (its sheets, menus and dialogs) on the same paper.
    val scheme = (if (dark) darkColorScheme() else lightColorScheme()).copy(
        primary = ink.button, onPrimary = ink.buttonFg, background = ink.body, onBackground = ink.fg, surface = ink.body, onSurface = ink.fg,
        onSurfaceVariant = ink.muted, surfaceContainer = ink.input, surfaceContainerLow = ink.body, surfaceContainerHigh = ink.input,
        surfaceContainerHighest = ink.input, outline = ink.hairlineHover, outlineVariant = ink.hairline, error = ink.destructive,
    )
    CompositionLocalProvider(LocalInks provides ink, LocalStill provides still) { MaterialTheme(colorScheme = scheme, content = content) }
}
