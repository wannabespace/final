package com.wannabespace.finalapp

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.wannabespace.finalapp.kit.Align
import com.wannabespace.finalapp.kit.Answered
import com.wannabespace.finalapp.kit.Block
import com.wannabespace.finalapp.kit.Tint
import com.wannabespace.finalapp.kit.parseInline
import com.wannabespace.finalapp.kit.parseMarkdown
import com.wannabespace.finalapp.kit.tick

/** Where a link of a reply goes: true when the screen took it itself (a path on the chat's machine). */
internal val LocalTake = staticCompositionLocalOf<(String) -> Boolean> { { false } }

/** Opens [url]: the screen's, else the system's. */
@Composable
private fun opener(): (String) -> Unit {
    val take = LocalTake.current
    val system = LocalUriHandler.current
    return { url -> if (!take(url)) runCatching { system.openUri(url) } }
}

/** A reply's Markdown: inline strong, struck, code on a pill and links; headings, task lists, lists and
 *  quotes keeping their indents and bars, code blocks with their language and a copy button, and tables
 *  that scroll sideways when they do not fit. Reading stays clean paper: no dither here. [answered]:
 *  the questions of this reply the person answered, whose list keeps its pick ticked. */
@Composable
internal fun MarkdownView(text: String, modifier: Modifier = Modifier, muted: Boolean = false, answered: List<Answered> = emptyList()) {
    val blocks = remember(text) { parseMarkdown(text) }
    Column(modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp)) { for (b in blocks) BlockView(b, muted, answered) }
}

/** Inline Markdown as styled text in Final's faces. */
@Composable
internal fun styled(md: String, size: Int = 16, muted: Boolean = false): AnnotatedString {
    val ink = Ink
    val open by rememberUpdatedState(opener())
    return remember(md, size, muted, ink) {
        buildAnnotatedString {
            for (r in parseInline(md)) {
                val style = SpanStyle(
                    color = if (muted) ink.muted else ink.fg,
                    fontFamily = if (r.code) Face.mono else null,
                    fontSize = if (r.code) (size - 2.5).sp else TextUnit.Unspecified,
                    fontWeight = if (r.code) null else if (r.strong) FontWeight.SemiBold else if (r.emphasis) FontWeight.Medium else null,
                    background = if (r.code) ink.pill else Color.Unspecified,
                    textDecoration = TextDecoration.combine(listOfNotNull(TextDecoration.LineThrough.takeIf { r.struck }, TextDecoration.Underline.takeIf { r.link.isNotEmpty() })),
                )
                if (r.link.isEmpty()) withStyle(style) { append(r.text) }
                else withLink(LinkAnnotation.Clickable(r.link, TextLinkStyles(style)) { open(r.link) }) { append(r.text) }
            }
        }
    }
}

@Composable
private fun BlockView(block: Block, muted: Boolean, answered: List<Answered>) {
    when (block) {
        is Block.Heading -> {
            val size = when (block.level) { 1 -> 22; 2 -> 19; 3 -> 17; else -> 16 }
            Text(
                styled(block.text, size, block.level >= 6 || muted), Modifier.padding(top = if (block.level <= 2) 6.dp else 2.dp).semantics { heading() },
                style = Face.text(size, if (block.level == 4) FontWeight.SemiBold else FontWeight.Medium),
            )
        }
        is Block.Paragraph -> Text(styled(block.text, muted = muted), style = Face.reply)
        is Block.Code -> CodeBlock(block.lang, block.text)
        is Block.Image -> PictureBlock(block.pics)
        is Block.Quote -> {
            val bar = Ink.hairlineHover
            Column(Modifier.drawBehind { drawRect(bar, size = Size(2.dp.toPx(), size.height)) }.padding(start = 14.dp), Arrangement.spacedBy(10.dp)) {
                for (b in block.blocks) BlockView(b, true, answered)
            }
        }
        is Block.Listing -> {
            // A question's choices the person answered: the pick's marker is a check, the others stay.
            val picked = tick(block.items, answered)
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                block.items.forEachIndexed { i, item ->
                    Row(if (i == picked) Modifier.semantics(mergeDescendants = true) { stateDescription = "Your answer" } else Modifier, Arrangement.spacedBy(8.dp)) {
                        Box(Modifier.widthIn(min = 18.dp).heightIn(min = 22.dp), Alignment.CenterEnd) {
                            val done = item.task
                            if (i == picked) Mark("checkmark", Ink.fg, 2f)
                            else if (done != null) Box(Modifier.semantics { contentDescription = if (done) "Done" else "Not done" }) { Mark(if (done) "checkmark.square.fill" else "square") }
                            else Text(if (block.ordered) "${block.start + i}." else "•", color = Ink.muted, style = Face.reply.digits)
                        }
                        Column(Modifier.weight(1f), Arrangement.spacedBy(6.dp)) { for (b in item.blocks) BlockView(b, muted, answered) }
                    }
                }
            }
        }
        is Block.Table -> TableBlock(block)
        Block.Rule -> HorizontalDivider(thickness = 1.dp, color = Ink.hairline)
    }
}

/** A code block: its lines and indents kept, scrolling sideways, the fence's language as a quiet label
 *  and a copy button. [tints]: a command's output's runs in a terminal's colours and marks. */
@Composable
internal fun CodeBlock(lang: String, text: String, tints: List<Tint> = emptyList()) {
    val ink = Ink
    val open by rememberUpdatedState(opener())
    val said = remember(text, tints, lang, ink) {
        if (tints.isNotEmpty()) term(text, tints, ink) { open(it) } else if (lang == "diff" || lang == "patch") tinted(text, ink) else AnnotatedString(text)
    }
    Card(Modifier.fillMaxWidth()) {
        Row(Modifier.padding(start = 12.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(lang, Modifier.weight(1f), ink.muted, maxLines = 1, style = Face.micro)
            CopyButton(text, "Copy code")
        }
        SelectionContainer(Modifier.horizontalScroll(rememberScrollState())) {
            Text(said, Modifier.padding(start = 12.dp, end = 12.dp, bottom = 12.dp), ink.fg, softWrap = false, style = Face.code)
        }
    }
}

/** A diff fence's lines tinted as the Mac's: what it adds in the done green, what it removes in red, its
 *  hunk heads quiet. */
private fun tinted(text: String, ink: Inks): AnnotatedString = buildAnnotatedString {
    text.split('\n').forEachIndexed { n, l ->
        if (n > 0) append('\n')
        val color = when {
            l.startsWith("+") && !l.startsWith("+++") -> ink.done
            l.startsWith("-") && !l.startsWith("---") -> ink.destructive
            l.startsWith("@@") -> ink.muted
            else -> ink.fg
        }
        withStyle(SpanStyle(color)) { append(l) }
    }
}

/** A command's output as a terminal shows it (chat/output_colors.blood's term_runs): the sixteen named colours
 *  are the theme's, the rest as given, moved toward the ink until they read on the card; bold is the
 *  full ink, since the mono face has no heavier weight; dim and italic read as the output's own ink;
 *  underlined text and an OSC 8 link are a link's run, struck-out text a struck one, and inverse swaps
 *  the ink and the card. */
private fun term(text: String, tints: List<Tint>, ink: Inks, open: (String) -> Unit): AnnotatedString = buildAnnotatedString {
    // The tints count code points; the text, UTF-16 units.
    val points = text.codePointCount(0, text.length)
    var at = 0
    var index = 0
    fun take(to: Int): String {
        val from = index
        index = text.offsetByCodePoints(index, to - at)
        at = to
        return text.substring(from, index)
    }
    for (t in tints) {
        val a = maxOf(t.from, at)
        val b = minOf(t.to, points)
        if (b <= a) continue
        if (a > at) append(take(a))
        val said = termColor(t.fg, ink) ?: if (t.marks and Tint.BOLD != 0) ink.fg else null
        val paper = termColor(t.bg, ink)
        val inverse = t.marks and Tint.INVERSE != 0
        val fg = if (inverse) paper ?: ink.input else said
        val bg = if (inverse) said ?: ink.fg else paper
        val style = SpanStyle(
            color = if (fg == null) Color.Unspecified else readable(fg, bg ?: ink.input, ink), background = bg ?: Color.Unspecified,
            textDecoration = TextDecoration.combine(listOfNotNull(
                TextDecoration.Underline.takeIf { t.href.isNotEmpty() || t.marks and Tint.UNDERLINE != 0 }, TextDecoration.LineThrough.takeIf { t.marks and Tint.STRUCK != 0 },
            )),
        )
        if (t.href.isEmpty()) withStyle(style) { append(take(b)) }
        else withLink(LinkAnnotation.Clickable(t.href, TextLinkStyles(style)) { open(t.href) }) { append(take(b)) }
    }
    append(text.substring(index))
}

/** A tint's colour on this theme, or none for the terminal's own (chat/output_colors.blood's term_color). */
private fun termColor(c: Int, ink: Inks): Color? {
    if (c == 0) return null
    if (c and Tint.TRUE_COLOR != 0) return Color(0xFF000000.toInt() or (c and 0xFFFFFF))
    val k = c - 1
    if (k < 16) return ink.ansi[k]
    if (k >= 232) return (8 + (k - 232) * 10).let { Color(it, it, it) }
    fun cube(x: Int) = if (x == 0) 0 else 55 + x * 40
    val n = k - 16
    return Color(cube(n / 36), cube(n / 6 % 6), cube(n % 6))
}

/** [c], moved toward the ink in quarter steps until it reads 4.5:1 on [paper], or the ink. */
private fun readable(c: Color, paper: Color, ink: Inks): Color {
    fun contrast(a: Color, b: Color): Float = (maxOf(a.luminance(), b.luminance()) + 0.05f) / (minOf(a.luminance(), b.luminance()) + 0.05f)
    val full = if (contrast(ink.fg, paper) >= contrast(ink.input, paper)) ink.fg else ink.input
    return (0..3).map { lerp(c, full, it * 0.25f) }.firstOrNull { contrast(it, paper) >= 4.5f } ?: full
}

/** A table sized to its content, each column's alignment kept, sideways when it does not fit. */
@Composable
private fun TableBlock(t: Block.Table) {
    val cols = t.header.size
    val rows = listOf(t.header) + t.rows
    val rule = Ink.hairline
    val head = Ink.hairlineHover
    Box(Modifier.horizontalScroll(rememberScrollState())) {
        Layout({
            rows.forEachIndexed { r, cells ->
                for (k in 0 until cols) {
                    val a = t.align.getOrNull(k) ?: Align.Leading
                    Text(
                        styled(cells.getOrNull(k) ?: "", 15), Modifier.padding(horizontal = 10.dp, vertical = 7.dp),
                        textAlign = when (a) { Align.Trailing -> TextAlign.End; Align.Center -> TextAlign.Center; Align.Leading -> TextAlign.Start },
                        style = Face.text(15, if (r == 0) FontWeight.Medium else FontWeight.Normal),
                    )
                }
            }
            for (r in 1 until rows.size) Box(Modifier.background(if (r == 1) head else rule))
        }) { all, _ ->
            val line = 1.dp.roundToPx()
            val cells = all.take(rows.size * cols).map { it.measure(Constraints(maxWidth = 300.dp.roundToPx())) }
            val widths = List(cols) { k -> rows.indices.maxOf { r -> cells[r * cols + k].width } }
            val heights = rows.indices.map { r -> (0 until cols).maxOf { k -> cells[r * cols + k].height } }
            val rules = all.drop(rows.size * cols).map { it.measure(Constraints.fixed(widths.sum(), line)) }
            layout(widths.sum(), heights.sum() + line * rules.size) {
                var y = 0
                for (r in rows.indices) {
                    if (r > 0) { rules[r - 1].place(0, y); y += line }
                    var x = 0
                    for (k in 0 until cols) {
                        val cell = cells[r * cols + k]
                        val room = widths[k] - cell.width
                        cell.place(x + when (t.align.getOrNull(k)) { Align.Trailing -> room; Align.Center -> room / 2; else -> 0 }, y)
                        x += widths[k]
                    }
                    y += heights[r]
                }
            }
        }
    }
}
