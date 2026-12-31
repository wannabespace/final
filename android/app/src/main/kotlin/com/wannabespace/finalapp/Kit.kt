package com.wannabespace.finalapp

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay

// Final's component kit on the pixel primitives: each component's surface is written once here, so a
// screen composes components and never assembles a control's style inline.

/** What a finger presses: [fill] at rest and the pressed ink at once under the finger, its content one
 *  dp down (the pixel press: no scale), and the focus ring of a keyboard. */
@Composable
internal fun Modifier.tap(
    enabled: Boolean = true,
    label: String? = null,
    hold: (() -> Unit)? = null,
    shape: Shape = Notched(),
    fill: Color = Color.Transparent,
    held: Color = Ink.pressed,
    role: Role? = Role.Button,
    onClick: () -> Unit,
): Modifier {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val focused by source.collectIsFocusedAsState()
    return background(if (pressed) held else fill, shape)
        .then(if (focused) Modifier.border(1.dp, Ink.focus, shape) else Modifier)
        .combinedClickable(source, null, enabled, label, role, if (hold == null) null else "More", hold, onClick = onClick)
        .offset(y = if (pressed) 1.dp else 0.dp)
}

internal enum class ButtonKind { Primary, Outline, Ghost, Destructive }

/** The largest text sizes, where a line has no room for its words. */
@Composable
internal fun largest() = LocalDensity.current.fontScale >= 1.6f

/** Every button. */
@Composable
internal fun FinalButton(text: String, kind: ButtonKind = ButtonKind.Outline, small: Boolean = false, enabled: Boolean = true, hint: String? = null, onClick: () -> Unit) {
    val line = when (kind) {
        ButtonKind.Outline -> Modifier.border(1.dp, Ink.hairlineHover)
        ButtonKind.Destructive -> Modifier.border(1.dp, Ink.destructive)
        else -> Modifier
    }
    val primary = kind == ButtonKind.Primary
    Box(
        Modifier.alpha(if (enabled) 1f else 0.5f).then(line)
            .tap(enabled, hint, shape = if (primary) Notched() else RectangleShape, fill = if (primary) Ink.button else Color.Transparent, held = if (primary) Ink.buttonPress else Ink.pressed, onClick = onClick)
            .heightIn(min = if (small) Tall.small else Tall.control).padding(horizontal = if (small) 10.dp else 14.dp),
        Alignment.Center,
    ) {
        val ink = if (primary) Ink.buttonFg else if (kind == ButtonKind.Destructive) Ink.destructive else Ink.fg
        Text(text, color = ink, maxLines = if (largest()) 3 else 1, overflow = TextOverflow.Ellipsis, style = if (small) Face.secondaryStrong else Face.lineStrong)
    }
}

/** A square icon button with Final's bitmap mark; it tells a screen reader its name. Alone it is a
 *  finger's size, among others their height: Compose gives a finger 48 dp of it where there is room. */
@Composable
internal fun IconButton(symbol: String, label: String, ink: Color = Ink.muted, side: Dp = Space.row, scale: Float = 1.25f, onClick: () -> Unit) {
    Box(Modifier.size(side).semantics { contentDescription = label }.tap(onClick = onClick), Alignment.Center) { Mark(symbol, ink, scale) }
}

/** A row's words with its buttons beside them, or on a line of their own under them where the person's
 *  text size leaves the words no room ([Beside] in the iPhone's Kit). */
@Composable
internal fun Beside(modifier: Modifier = Modifier, words: @Composable RowScope.() -> Unit, acts: @Composable () -> Unit) {
    // The least the words are given beside the buttons, growing with the text.
    val least = with(LocalDensity.current) { 104.sp.toDp() }
    FlowRow(modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp), Arrangement.spacedBy(4.dp), Alignment.CenterVertically) {
        Row(Modifier.weight(1f).widthIn(min = least), Arrangement.spacedBy(8.dp), Alignment.CenterVertically, words)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) { acts() }
    }
}

/** A level 3 box: square, a one-cell hairline (tool cards, code, alerts). */
@Composable
internal fun Card(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    Column(modifier.background(Ink.input).border(1.dp, Ink.hairline), content = content)
}

/** Every failure surface: help, not an alarm. Its mark beside the plain cause, what to do in prose
 *  ([detail]), what a program said or what to run in the mono face ([raw], folding past 8 lines), and
 *  real buttons for what may help. */
@Composable
internal fun AlertCard(title: String, detail: String = "", raw: String = "", info: Boolean = false, actions: (@Composable () -> Unit)? = null) {
    var all by remember { mutableStateOf(false) }
    Card(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(14.dp), Arrangement.spacedBy(10.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Box(Modifier.padding(top = 5.dp)) { if (info) Mark("info.circle") else FailedMark() }
                SelectionContainer { Text(title, color = Ink.fg, style = Face.lineStrong) }
            }
            if (detail.isNotEmpty()) SelectionContainer { Text(detail, color = Ink.muted, style = Face.line) }
            if (raw.isNotEmpty()) {
                val lines = raw.split('\n')
                SelectionContainer { Text(if (all || lines.size <= 8) raw else lines.take(6).joinToString("\n"), color = Ink.muted, style = Face.command) }
                if (lines.size > 8 && !all) FinalButton("Show all ${lines.size} lines", ButtonKind.Ghost, small = true) { all = true }
            }
            if (actions != null) FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp), itemVerticalAlignment = Alignment.CenterVertically) { actions() }
        }
    }
}

/** What is on its way: nothing for a moment, then the spinner and words that only say something is
 *  coming; at once with [wait] false. */
@Composable
internal fun Pending(text: String, modifier: Modifier = Modifier, wait: Boolean = true) {
    var shown by remember { mutableStateOf(!wait) }
    LaunchedEffect(Unit) {
        delay(400)
        shown = true
    }
    Box(modifier.fillMaxWidth().heightIn(min = Space.row), Alignment.Center) { if (shown) Busy(text) }
}

/** The spinner and what is going on. */
@Composable
internal fun Busy(text: String, modifier: Modifier = Modifier) {
    Row(modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        Spinner()
        Text(text, color = Ink.muted, style = Face.secondary)
    }
}

/** The failed mark: a shape of its own, never only a color. */
@Composable
internal fun FailedMark() = Bitmap(Glyph.failed, Ink.destructive, label = "Failed")

/** The unread dot, in the done ink. */
@Composable
internal fun DoneDot() = Bitmap(Glyph.dot, Ink.done, 2f, label = "Finished")

/** Every list's quiet section label: uppercase muted, with a dithered rule thinning out to its end. */
@Composable
internal fun SectionLabel(text: String, modifier: Modifier = Modifier, symbol: String? = null, rule: Boolean = true, end: @Composable RowScope.() -> Unit = {}) {
    Row(modifier.heightIn(min = Space.label).semantics(mergeDescendants = true) { heading() }, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        if (symbol != null) Mark(symbol)
        Text(text.uppercase(), Modifier.semantics { contentDescription = text }, Ink.muted, maxLines = 1, style = Face.micro)
        if (rule) DitherRule(Modifier.weight(1f))
        end()
    }
}

/** A dotted rule, with or without a leading label ("Worked for 2m 14s"). */
@Composable
internal fun Separator(label: String, modifier: Modifier = Modifier) {
    Row(modifier, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        if (label.isNotEmpty()) Text(label, color = Ink.muted, style = Face.secondary.digits)
        Box(Modifier.weight(1f).height(1.dp).background(ditherBrush(0.5, Ink.hairlineHover)))
    }
}

/** A list's row: an optional muted mark, the name, a muted detail where it says something the name
 *  does not ([warn]: in the destructive ink; [under]: too long to stand beside the name), and what is at its end. Picked rows lie on the grain. */
@Composable
internal fun ListRow(title: String, modifier: Modifier = Modifier, symbol: String? = null, detail: String = "", picked: Boolean = false, warn: Boolean = false, under: Boolean = false, end: @Composable RowScope.() -> Unit = {}) {
    val under = detail.isNotEmpty() && (under || largest())
    Row((if (picked) modifier.picked() else modifier).fillMaxWidth().heightIn(min = Space.row).padding(horizontal = 12.dp, vertical = if (under) 6.dp else 0.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        if (symbol != null) Mark(symbol, side = 20.dp)
        if (under) Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
            Text(title, color = Ink.fg, maxLines = if (largest()) 2 else 1, overflow = TextOverflow.Ellipsis, style = Face.row)
            Text(detail, color = if (warn) Ink.destructive else Ink.muted, maxLines = if (largest()) 3 else 2, overflow = TextOverflow.Ellipsis, style = Face.secondary)
        } else Text(title, color = Ink.fg, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.row)
        if (!under) Text(detail, Modifier.weight(1f), if (warn) Ink.destructive else Ink.muted, maxLines = 1, overflow = TextOverflow.MiddleEllipsis, style = Face.secondary)
        end()
    }
}

/** The check of what is chosen. */
@Composable
internal fun Check(on: Boolean) { if (on) Bitmap(Glyph.check, Ink.fg, 1.25f, label = "Chosen") }

/** A line to type in, [hint] where it is empty. */
@Composable
internal fun Field(
    value: String, change: (String) -> Unit, hint: String, modifier: Modifier = Modifier, lines: Int = 1, style: TextStyle = Face.row,
    keyboard: KeyboardOptions = KeyboardOptions.Default, done: (() -> Unit)? = null,
) {
    BasicTextField(
        value, change, modifier.fillMaxWidth(), textStyle = style.copy(color = Ink.fg), cursorBrush = SolidColor(Ink.fg), keyboardOptions = keyboard,
        keyboardActions = if (done == null) KeyboardActions.Default else KeyboardActions { done() }, singleLine = lines == 1, maxLines = lines,
        decorationBox = { field ->
            Box(contentAlignment = Alignment.CenterStart) {
                if (value.isEmpty()) Text(hint, color = Ink.muted, maxLines = 1, overflow = TextOverflow.Ellipsis, style = style)
                field()
            }
        },
    )
}

/** What a machine, a path or a name is typed with: no capitals, no corrections. */
internal fun plainKeys(action: ImeAction = ImeAction.Done) = KeyboardOptions(KeyboardCapitalization.None, autoCorrectEnabled = false, keyboardType = KeyboardType.Uri, imeAction = action)

/** A list's search. */
@Composable
internal fun Search(value: String, change: (String) -> Unit, hint: String, modifier: Modifier = Modifier, done: (() -> Unit)? = null) {
    Row(modifier.fillMaxWidth().background(Ink.input, Notched()).border(1.dp, Ink.hairline, Notched()).heightIn(min = Tall.control).padding(start = 12.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        Mark("magnifyingglass")
        Field(value, change, hint, Modifier.weight(1f), style = Face.line, keyboard = plainKeys(ImeAction.Search), done = done)
        if (value.isNotEmpty()) IconButton("xmark", "Clear", side = Tall.control, scale = 1f) { change("") }
    }
}

/** A screen: its bar (Back, its title and what it says under it, its actions) over its content. */
@Composable
internal fun Page(title: @Composable () -> Unit, back: (() -> Unit)?, paper: Color = Ink.surface, actions: @Composable RowScope.() -> Unit = {}, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxSize().background(paper).windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal))) {
        Row(Modifier.fillMaxWidth().heightIn(min = Space.tall).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            if (back != null) IconButton("chevron.left", "Back", Ink.fg, onClick = back) else Spacer(Modifier.width(12.dp))
            Box(Modifier.weight(1f).padding(horizontal = 4.dp)) { title() }
            actions()
        }
        content()
    }
}

/** A bar's title, and what it says under it. */
@Composable
internal fun Title(text: String, under: String = "") {
    Column(Modifier.semantics(mergeDescendants = true) { heading() }) {
        Text(text, color = Ink.fg, maxLines = 1, overflow = TextOverflow.Ellipsis, style = if (under.isEmpty()) Face.text(18, FontWeight.Medium) else Face.lineStrong)
        if (under.isNotEmpty()) Text(under, color = Ink.muted, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.micro)
    }
}

/** What a list leaves under its last row for the system's bar. */
@Composable
internal fun foot(): PaddingValues = PaddingValues(bottom = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding() + 16.dp)

/** A sheet on paper, its title and Done over its content. */
@Composable
internal fun Sheet(title: String, done: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    ModalBottomSheet(done, shape = RectangleShape, containerColor = Ink.body, dragHandle = null) {
        Row(Modifier.fillMaxWidth().padding(start = Space.column, end = 8.dp, top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(title, Modifier.weight(1f).semantics { heading() }, Ink.fg, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.lineStrong)
            FinalButton("Done", ButtonKind.Ghost, onClick = done)
        }
        content()
    }
}

/** A menu's choice; [picked] shows its check. */
internal class Choice(val text: String, val symbol: String? = null, val picked: Boolean = false, val enabled: Boolean = true, val act: () -> Unit)

/** The platform's menu, opened on what is above it, [note] under its choices. */
@Composable
internal fun Menu(open: Boolean, close: () -> Unit, choices: List<Choice>, note: String = "") {
    DropdownMenu(open, close, containerColor = Ink.input, shape = RectangleShape) {
        for (c in choices) DropdownMenuItem(
            { Text(c.text, style = Face.line) },
            { close(); c.act() },
            leadingIcon = if (c.symbol == null) null else ({ Mark(c.symbol, side = 20.dp) }),
            trailingIcon = if (c.picked) ({ Check(true) }) else null,
            enabled = c.enabled,
        )
        if (note.isNotEmpty()) Text(note, Modifier.padding(12.dp), Ink.muted, style = Face.micro)
    }
}

/** Asks before something is done; null [act] only closes. */
@Composable
internal fun Ask(title: String, text: String, act: String, close: () -> Unit, destructive: Boolean = false, body: (@Composable () -> Unit)? = null, go: () -> Unit) {
    AlertDialog(
        onDismissRequest = close,
        confirmButton = { FinalButton(act, if (destructive) ButtonKind.Destructive else ButtonKind.Primary) { close(); go() } },
        dismissButton = { FinalButton("Cancel", ButtonKind.Ghost, onClick = close) },
        title = { Text(title, style = Face.lineStrong) },
        text = { if (body != null) body() else Text(text, style = Face.line) },
        shape = RectangleShape,
        containerColor = Ink.body,
    )
}

/** Renames a chat or a bot. */
@Composable
internal fun RenameDialog(title: String, agent: Boolean, close: () -> Unit, rename: (String) -> Unit) {
    var text by remember { mutableStateOf(title) }
    Ask(if (agent) "Rename Agent" else "Rename Chat", "", "Rename", close, body = {
        Card { Field(text, { text = it }, "Title", Modifier.heightIn(min = Tall.control).padding(horizontal = 12.dp)) }
    }) { rename(text) }
}

/** A chip over the composer: a mark, a word, the pop-up chevron. */
@Composable
internal fun Chip(symbol: String, label: String, said: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Row(modifier.semantics(mergeDescendants = true) { contentDescription = said }.tap(onClick = onClick).heightIn(min = Tall.control).padding(horizontal = 6.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
        Mark(symbol, side = 14.dp)
        Text(label, Modifier.weight(1f, fill = false), Ink.muted, maxLines = 1, overflow = TextOverflow.Ellipsis, style = Face.secondaryStrong)
        Mark("chevron.up.chevron.down")
    }
}

/** A copy button that answers with a check where the tap was, held for a moment. */
@Composable
internal fun CopyButton(text: String, label: String = "Copy") {
    val context = LocalContext.current
    var copied by remember { mutableStateOf(false) }
    LaunchedEffect(copied) {
        if (copied) {
            delay(Beat.holdMs)
            copied = false
        }
    }
    IconButton(if (copied) "checkmark" else "doc.on.doc", if (copied) "Copied" else label, if (copied) Ink.fg else Ink.muted, side = Tall.small, scale = 1f) {
        context.copy(text)
        copied = true
    }
}

internal fun Context.copy(text: String) = getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("Final", text))

internal fun Context.share(text: String) =
    startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null))
