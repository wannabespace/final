package com.wannabespace.finalapp

import android.content.Context
import android.graphics.Typeface
import android.util.TypedValue
import android.view.ActionMode
import android.widget.TextView
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import com.wannabespace.finalapp.kit.Agent
import com.wannabespace.finalapp.kit.Kept
import com.wannabespace.finalapp.kit.Machine
import com.wannabespace.finalapp.kit.Model
import com.wannabespace.finalapp.kit.Project
import com.wannabespace.finalapp.kit.SSHFailure
import com.wannabespace.finalapp.kit.Script
import com.wannabespace.finalapp.kit.Share
import com.wannabespace.finalapp.kit.WORKTREES
import com.wannabespace.finalapp.kit.accountOf
import com.wannabespace.finalapp.kit.accountsFor
import com.wannabespace.finalapp.kit.contextShares
import com.wannabespace.finalapp.kit.count
import com.wannabespace.finalapp.kit.far
import com.wannabespace.finalapp.kit.folderName
import com.wannabespace.finalapp.kit.headLeft
import com.wannabespace.finalapp.kit.heaviest
import com.wannabespace.finalapp.kit.isBot
import com.wannabespace.finalapp.kit.levelLabel
import com.wannabespace.finalapp.kit.limitLines
import com.wannabespace.finalapp.kit.limitsOf
import com.wannabespace.finalapp.kit.modelLabel
import com.wannabespace.finalapp.kit.scanChanges
import com.wannabespace.finalapp.kit.share
import com.wannabespace.finalapp.kit.splitLevel
import com.wannabespace.finalapp.kit.useAccount

/** What a sheet's list leaves at its foot. */
private val under = PaddingValues(bottom = 24.dp)

/** The model list: recent picks, then each agent's models in its own group (only the chat's agent once
 *  it has started, but a bot's every one), each model with its reasoning levels. */
@Composable
internal fun ModelPicker(project: Project, id: String, done: () -> Unit) {
    var find by remember { mutableStateOf("") }
    var older by remember { mutableStateOf(false) }
    val chat = project.chat(id)
    val current = if (chat != null) chat.chosen else AppModel.picks[project.address + "#" + id] ?: Kept.lastModel
    val choices = project.choices(chat)
    val f = find.trim().lowercase()
    val shown = choices.filter { m -> listOf(m.name, m.series, m.agent.title).any { f in it.lowercase() } }
    val recent = if (f.isEmpty()) Kept.recentModels.filter { r -> choices.any { it.series == splitLevel(r).first } } else emptyList()
    fun take(pick: String) {
        AppModel.choose(pick, id, project)
        done()
    }
    Sheet("Model", done) {
        Search(find, { find = it }, "Find a model", Modifier.padding(horizontal = Space.column))
        LazyColumn(Modifier.fillMaxWidth().padding(horizontal = Space.inset), contentPadding = under) {
            // A started chat keeps its agent, and its machine's server has not listed that agent's models.
            if (choices.isEmpty() && chat != null) item {
                Text(
                    "${chat.agent.title} has not listed its models on ${project.machine.name}. The chat goes on with ${if (chat.model.isEmpty()) "its model" else modelLabel(chat.model)}.",
                    Modifier.padding(12.dp), Ink.muted, style = Face.secondary,
                )
            }
            if (recent.isNotEmpty()) item { SectionLabel("Recent", Modifier.padding(horizontal = 12.dp), rule = false) }
            // A recent pick as the Mac's list has it: the model's name now, its agent and level beside.
            items(recent) { r ->
                val (series, level) = splitLevel(r)
                val a = Agent.of(r)
                ListRow(
                    project.models.firstOrNull { it.series == series }?.name ?: modelLabel(series), Modifier.tap { take(r) }, a.symbol,
                    if (level.isEmpty()) a.title else a.title + " · " + levelLabel(level), r == current,
                ) { Check(r == current) }
            }
            for (a in Agent.entries) {
                val ms = shown.filter { it.agent == a && (older || !it.older || f.isNotEmpty()) }
                if (ms.isEmpty()) continue
                item {
                    // A subagent's on another machine are that machine's, which this server does not tell of.
                    val left = if (chat?.far == true) "" else headLeft(project.limitsOf(a, project.accountOf(id, a)), nowNs())
                    SectionLabel(a.title, Modifier.padding(horizontal = 12.dp).padding(top = 8.dp), a.symbol, rule = false) {
                        Text(left, Modifier.weight(1f), Ink.muted, textAlign = TextAlign.End, maxLines = 1, style = Face.micro.digits)
                    }
                }
                if (a == Agent.of(current) && (chat == null || chat.blank || chat.agent == a && !chat.far)) item { AccountRow(project, id, a) }
                items(ms, { it.series.ifEmpty { "default ${a.name}" } }) { m ->
                    // A chat on its agent's default says what that turned out to be, as its chip does.
                    val ran = if (m.series.isEmpty() && splitLevel(current).first.isEmpty() && chat != null && chat.model.isNotEmpty()) modelLabel(chat.model) else m.about
                    ModelRow(m, current, ran, ::take)
                }
            }
            if (f.isEmpty() && !older && choices.any { it.older }) item { FinalButton("Older Models", ButtonKind.Ghost) { older = true } }
        }
    }
}

/** Which of CLI [a]'s sign-ins the chat runs on, where there are several. */
@Composable
private fun AccountRow(project: Project, id: String, a: Agent) {
    val all = project.accountsFor(a)
    if (all.isEmpty()) return
    val who = project.accountOf(id, a)
    var open by remember { mutableStateOf(false) }
    Box {
        ListRow("Account", Modifier.tap { open = true }, "person.crop.circle", all.firstOrNull { it.id == who }?.title ?: "") { Mark("chevron.up.chevron.down") }
        Menu(open, { open = false }, all.map { x -> Choice(x.title, picked = x.id == who) { project.useAccount(id, a, x.id) } })
    }
}

private fun nowNs(): Long = System.currentTimeMillis() * 1_000_000

/** A model: its name and what it is for; a model with reasoning levels offers them as a menu. */
@Composable
private fun ModelRow(m: Model, current: String, about: String, take: (String) -> Unit) {
    val (series, level) = splitLevel(current)
    val picked = series == m.series
    var open by remember { mutableStateOf(false) }
    Box {
        ListRow(m.name, Modifier.tap { if (m.levels.isEmpty()) take(m.series) else open = true }, detail = about, picked = picked) {
            if (picked && level.isNotEmpty()) Text(levelLabel(level), color = Ink.muted, style = Face.secondary)
            if (m.levels.isNotEmpty()) Mark("chevron.up.chevron.down") else Check(picked)
        }
        // The agent's own default first, as the Mac's level steps start from it.
        Menu(open, { open = false }, listOf(Choice("Default", picked = picked && level.isEmpty()) { take(m.series) }) + m.levels.map { l ->
            Choice(levelLabel(l), picked = picked && level == l) { take(m.series + "@" + l) }
        })
    }
}

/** Where a new chat works: the folder itself, a new worktree made from its first message, or a worktree
 *  already there; or another folder, on this machine or another, where it then starts. */
@Composable
internal fun PlacePicker(project: Project, id: String, done: () -> Unit) {
    val key = project.address + "#" + id
    val current = AppModel.places[key] ?: project.path
    // A bot not started yet picks only its folder: its turns run there, never in a worktree.
    val bot = project.chat(id)?.isBot == true
    var browsing by remember { mutableStateOf<Machine?>(null) }
    val scan by produceState<String?>(null) {
        if (!bot) value = try { project.machine.run(Script.scan, listOf(project.path)) } catch (e: SSHFailure) { "" }
    }
    val out = scan
    val branch = scanChanges(out ?: "").branch
    val git = out == null || branch.isNotEmpty()
    val trees = (out ?: "").split('\n').map { it.split('\t') }.filter { it[0] == "tree" && it.size > 2 && it[1].startsWith(project.path + WORKTREES) }

    /** Starts it in folder [address] instead, its draft going along. */
    fun go(address: String) {
        done()
        AppModel.move(project, id, address)
    }
    @Composable fun Pick(title: String, detail: String, symbol: String, value: String) =
        ListRow(title, Modifier.tap { AppModel.places[key] = value; done() }, symbol, detail, current == value) { Check(current == value) }

    Sheet(if (bot) "Folder" else "Place", done) {
        LazyColumn(Modifier.fillMaxWidth().padding(horizontal = Space.inset), contentPadding = under) {
            if (!bot) {
                item { Pick("Local", branch.ifEmpty { project.path }, "laptopcomputer", project.path) }
                if (git) item { Pick("New worktree", "A branch of its own, named from the first message", "plus", "+") }
                else item { Text("Not a git repository: chats work in the folder itself.", Modifier.padding(12.dp), Ink.muted, style = Face.secondary) }
                if (trees.isNotEmpty()) item { SectionLabel("Worktrees", Modifier.padding(horizontal = 12.dp), rule = false) }
                items(trees) { t -> Pick(folderName(t[1]), t[2], "arrow.triangle.branch", t[1]) }
                if (out == null) item { Busy("Looking…", Modifier.padding(12.dp)) }
            }
            for (k in AppModel.kept) {
                val m = AppModel.machine(k.address)
                item { SectionLabel(m.name, Modifier.padding(horizontal = 12.dp).padding(top = 8.dp), rule = false) }
                if (bot && k.address == project.machine.id) item { ListRow(folderName(project.path), Modifier, "folder", project.path, true) { Check(true) } }
                items(k.projects.filter { k.remote.at(it) != project.address }) { p -> ListRow(folderName(p), Modifier.tap { go(k.remote.at(p)) }, "folder", p.substringBeforeLast('/')) }
                item { ListRow("Other Folder…", Modifier.tap { browsing = m }, "folder.badge.plus") }
            }
        }
    }
    browsing?.let { m -> FolderBrowser(m, { browsing = null }) { go(m.remote.at(it)) } }
}

/** The meter opened: how full the context is, what fills it, the heaviest items, and Compact now. */
@Composable
internal fun MeterSheet(project: Project, id: String, done: () -> Unit) {
    val c = project.chat(id) ?: return
    val m = c.meter
    Sheet("Context", done) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(Space.column), Arrangement.spacedBy(16.dp)) {
            // Against its window when the agent says one, as the Mac's head row: else its size alone.
            Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(8.dp), Alignment.Bottom) {
                Text(if (m.window > 0) share(m.context, m.window) else count(m.context), color = if (m.fill == 2) Ink.destructive else Ink.fg, style = Face.text(34, FontWeight.Medium).digits)
                Text(if (m.window > 0) "${count(m.context)} of ${count(m.window)} tokens" else "tokens in context", Modifier.padding(bottom = 8.dp), Ink.muted, style = Face.line.digits)
            }
            if (m.window > 0) Gauge(m.share, if (m.fill == 2) Ink.destructive else Ink.fg, null, 10.dp)
            // The chat's whole reading: tokens with the cached share, cost where the agent gives one, the
            // time it worked.
            if (m.totals.isNotEmpty()) Used(if (c.isBot) "Its own turns" else "Used", m.totals)
            val spent = project.spent(id)
            if (c.isBot && spent.totals.isNotEmpty()) {
                Used("Subagents", spent.totals)
                Used("Total", m.plus(spent).totals)
            }
            SectionLabel("What fills it")
            for (s in c.contextShares) ShareRow(s, m.context)
            val heavy = c.heaviest(5)
            if (heavy.isNotEmpty()) SectionLabel("Heaviest")
            for (s in heavy) ShareRow(s, m.context)
            if (!c.far) {
                SectionLabel("Limits")
                for ((name, words) in limitLines(c.agent, project.limitsOf(c.agent, project.accountOf(id, c.agent)), nowNs())) Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(12.dp)) {
                    if (name.isNotEmpty()) Text(name, Modifier.weight(1f), Ink.fg, style = Face.line)
                    Text(words, color = Ink.muted, style = Face.secondary.digits)
                }
            }
            FinalButton("Compact now", ButtonKind.Primary, enabled = project.canCompact(id)) { done(); project.compact(id) }
            Text("A new session that starts with a hand-over. Final also compacts it by itself as it fills.", color = Ink.muted, style = Face.secondary)
            Text("The total is ${c.agent.title}'s; its parts are estimated.", color = Ink.muted, style = Face.micro)
        }
    }
}

@Composable
private fun Used(what: String, totals: String) {
    Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(12.dp)) {
        Text(what, color = Ink.muted, style = Face.secondary)
        Text(totals, Modifier.weight(1f), Ink.fg, textAlign = TextAlign.End, style = Face.secondary.digits)
    }
}

@Composable
private fun ShareRow(s: Share, context: Long) {
    Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(s.label, color = Ink.fg, maxLines = 2, overflow = TextOverflow.Ellipsis, style = Face.line)
            if (s.note.isNotEmpty()) Text(s.note, color = Ink.muted, style = Face.micro)
        }
        Gauge(if (context > 0) s.tokens.toDouble() / context else 0.0, width = 48.dp, height = 6.dp)
        Text("${count(s.tokens)} · ${share(s.tokens, context)}", Modifier.widthIn(min = 80.dp), Ink.muted, textAlign = TextAlign.End, style = Face.secondary.digits)
    }
}

/** A reply as plain text to select part of: the selection's menu and the button under it quote it into
 *  the composer, as the Mac's ⇧⌘C quotes what is selected. */
@Composable
internal fun SelectSheet(text: String, done: () -> Unit, quote: (String) -> Unit) {
    var picked by remember { mutableStateOf("") }
    val ink = Ink.fg.toArgb()
    Sheet("Select Text", done) {
        AndroidView(
            { context -> Selectable(context, { picked = it }, quote).also { it.text = text } },
            Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()).fillMaxWidth().padding(horizontal = Space.column),
        ) { it.setTextColor(ink) }
        Box(Modifier.padding(Space.column)) { FinalButton(if (picked.isEmpty()) "Quote All" else "Quote Selection", ButtonKind.Primary) { quote(picked.ifEmpty { text }) } }
    }
}

/** The platform's text view, read-only and selectable, whose selection menu has Quote. */
private class Selectable(context: Context, private val picked: ((String) -> Unit)?, quote: (String) -> Unit) : TextView(context) {
    init {
        typeface = Typeface.createFromAsset(context.assets, "Geist-Regular.ttf")
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
        setTextIsSelectable(true)
        customSelectionActionModeCallback = object : ActionMode.Callback {
            override fun onCreateActionMode(mode: ActionMode, menu: android.view.Menu): Boolean {
                menu.add(android.view.Menu.NONE, R.drawable.mark, 0, "Quote")
                return true
            }
            override fun onPrepareActionMode(mode: ActionMode, menu: android.view.Menu) = false
            override fun onActionItemClicked(mode: ActionMode, item: android.view.MenuItem): Boolean {
                if (item.itemId != R.drawable.mark) return false
                val said = selected()
                mode.finish()
                quote(said)
                return true
            }
            override fun onDestroyActionMode(mode: ActionMode) {}
        }
    }

    private fun selected(): String {
        val a = minOf(selectionStart, selectionEnd)
        val b = maxOf(selectionStart, selectionEnd)
        return if (a < 0) "" else text.substring(a, b)
    }

    // The view's own constructor calls this too, before [picked] is set.
    override fun onSelectionChanged(start: Int, end: Int) {
        super.onSelectionChanged(start, end)
        picked?.invoke(selected())
    }
}
