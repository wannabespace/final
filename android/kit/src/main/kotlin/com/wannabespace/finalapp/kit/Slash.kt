package com.wannabespace.finalapp.kit

// The composer's / list, as view/slash.blood has it: a command typed at the start of a line of the draft
// does what the phone can already do, and the person's own commands (~/.final/commands on the machine,
// read over the second channel) put their text in the draft for them to send. Nothing here reaches the
// model but what the person sends.

/** A command of the / list (view/slash.blood's Command): the word after the slash, its title ([also]:
 *  its title in its other state), its glyph, whether it is about where the chat works, and what the
 *  words typed after it are, for one that takes some. */
data class SlashCommand(val name: String, val title: String, val symbol: String, val also: String = "", val place: Boolean = false, val takes: String = "")

/** The commands the phone can do, in the Mac's order (view/slash.blood's commands), each one an action
 *  the phone has elsewhere. Left out: Compact Now (the context sheet's button), Update Agents (no agents' versions panel here), Search, Switch
 *  Project, Open Folder and Add Machine (the screens behind the back button). */
val slashCommands: List<SlashCommand> = listOf(
    SlashCommand("new", "New Chat", "square.and.pencil"),
    SlashCommand("model", "Choose Model…", "cpu", takes = "A model's name and level, or Enter for the list"),
    SlashCommand("stop", "Stop", "stop.fill"),
    SlashCommand("continue", "Continue", "play.fill"),
    SlashCommand("context", "What Fills the Context", "chart.bar"),
    SlashCommand("continue-new", "Continue in a New Chat", "arrow.uturn.forward"),
    SlashCommand("rename", "Rename Chat", "pencil", also = "Rename Agent", takes = "A new title, or Enter to edit it"),
    SlashCommand("attach", "Attach Photos…", "paperclip"),
    SlashCommand("agent", "New Agent", "person.crop.circle"),
    SlashCommand("worktree", "Branch or Worktree…", "arrow.triangle.branch", place = true),
)

/** The commands that can be done now in chat [c] (null: one not made yet), each with the title it has
 *  now, as each shortcut's "on" says on the Mac (keys.blood): Stop while it works; Continue once the
 *  person stopped it ([resumes]: Project.canResume); Context, Rename and Continue in a New Chat once it has
 *  started (a bot never that); where it works
 *  only before its first message. */
fun slashOn(c: Chat?, resumes: Boolean = false): Map<String, String> {
    val started = c != null && !c.blank
    val bot = c?.isBot == true
    val busy = c?.busy == true
    return slashCommands.filter {
        when (it.name) {
            "stop" -> busy
            "context", "rename" -> started
            "continue" -> resumes
            "continue-new" -> started && !bot
            "worktree" -> !started && !bot
            else -> true
        }
    }.associate { it.name to if (bot && it.also.isNotEmpty()) it.also else it.title }
}

/** A command being typed (view/slash.blood's SlashAt): where its slash is (in bytes of the draft, as the
 *  Mac counts), the word after it, and, once a space follows the word, what is typed after that space. */
data class SlashAt(val at: Int, val name: String, val spaced: Boolean = false, val arg: String = "")

private val slashLine = Regex("^([ \t]*)/([^ \t]*)(?:[ \t](.*))?$")

/** The command being typed at the draft's end (slash_at, with the caret at the end, where the phone's
 *  field types): a slash that is the first thing on its line, not inside a code fence, followed by a
 *  word with no slash in it. So a path, a URL or a slash mid-sentence is never one. */
fun slashAt(text: String): SlashAt? {
    val start = text.lastIndexOf('\n') + 1
    val m = slashLine.find(text.substring(start)) ?: return null
    val (blank, name, arg) = m.destructured
    val before = text.substring(0, start)
    if ("/" in name || inFence(before)) return null
    return SlashAt(before.bytes + blank.length, name, m.groups[3] != null, arg)
}

/** Whether what follows [before] is inside a fenced code block: after an odd number of fences. */
private fun inFence(before: String): Boolean =
    before.split('\n').count { l -> l.trim().let { it.startsWith("```") || it.startsWith("~~~") } } % 2 == 1

/** The draft without the command being typed, as taking it leaves the rest (take_slash). */
fun withoutSlash(text: String, t: SlashAt): String = String(text.toByteArray(), 0, t.at, Charsets.UTF_8)

/** How well [part], typed after the slash, fits a command named [name] that says [words], best first
 *  (slash_fit): the name starts with it, a word of what it says does, the name holds its letters in
 *  order, what it says holds it. Null when it does not fit. */
fun slashFit(name: String, words: String, part: String): Int? {
    val p = part.lowercase()
    val n = name.lowercase()
    val w = words.lowercase()
    if (n.startsWith(p)) return 0
    if (parts(w, ' ').any { it.startsWith(p) }) return 1
    var j = 0
    for (ch in n) if (j < p.length && ch == p[j]) j += 1
    return if (j == p.length) 2 else if (p in w) 3 else null
}

/** The person's own command (view/slash.blood's Yours): its name and the text it puts in the draft. */
data class Yours(val name: String, val text: String)

private val yourName = Regex("[A-Za-z0-9_-]+")

/** The person's own commands from their file's text (read_yours): a line a command, its name (a leading
 *  slash allowed), a space, and its text, \n a new line in it; blank lines and those starting with # are
 *  passed over. A line that is no command is left out, and a note says why. */
fun readYours(text: String): Pair<List<Yours>, List<String>> {
    val out = mutableListOf<Yours>()
    val notes = mutableListOf<String>()
    text.split('\n').forEachIndexed { i, raw ->
        val l = raw.trim()
        if (l.isEmpty() || l.startsWith("#")) return@forEachIndexed
        val said = l.takeWhile { it != ' ' && it != '\t' }
        val name = said.removePrefix("/")
        val body = l.drop(said.length).trim()
        val at = "~/.final/commands, line ${i + 1}"
        when {
            !yourName.matches(name) -> notes += "$at: “$said” is not a name."
            body.isEmpty() -> notes += "$at: /$name has no text after it."
            name in macCommandNames || out.any { it.name == name } -> notes += "$at: /$name is taken."
            else -> out += Yours(name, body.replace("\\n", "\n"))
        }
    }
    return out to notes
}

/** Every built-in name the Mac's list has, which the person's own may not take there either. */
private val macCommandNames = setOf(
    "new", "model", "update", "stop", "context", "compact", "continue", "continue-new", "rename", "attach", "search", "agent", "project", "folder", "machine", "branch", "worktree",
)

/** A row of the / list (SlashRow): a command (take its [name]), or one of the person's own. [text] is
 *  the person's own command's text; [pick] what the words after /model name. */
data class SlashRow(val name: String, val symbol: String, val words: String, val section: String = "", val text: String = "", val takes: String = "", val pick: String = "")

/** The / list's rows (slash_rows_for): every command [on] names (each with the title it has now) and the
 *  person's own when only the slash is typed, by section; those that what follows it fits, best first;
 *  or, once a command that takes words has them, that one alone with what they name ([model] reads them
 *  as the model list's search does). None when nothing fits. */
fun slashRows(t: SlashAt, on: Map<String, String>, yours: List<Yours>, model: (List<String>) -> Pair<String, String>? = { null }): List<SlashRow> {
    val all = slashCommands.filter { it.name in on }.map {
        SlashRow(it.name, it.symbol, on.getValue(it.name).removeSuffix("…"), if (it.place) "Place" else "Chat", takes = it.takes)
    } + yours.map { SlashRow(it.name, "text.quote", it.text.substringBefore('\n'), "Yours", it.text) }
    if (t.spaced) {
        val r = all.firstOrNull { it.name == t.name && it.takes.isNotEmpty() }?.copy(section = "") ?: return emptyList()
        val arg = t.arg.trim()
        if (arg.isEmpty()) return listOf(r.copy(words = r.takes))
        if (r.name != "model") return listOf(r.copy(words = "“$arg”"))
        val (pick, label) = model(parts(arg.lowercase(), ' ')) ?: return emptyList()
        return listOf(r.copy(words = label, pick = pick))
    }
    if (t.name.isEmpty()) return all
    return all.mapNotNull { r -> slashFit(r.name, r.words, t.name)?.let { it to r.copy(section = "") } }.sortedBy { it.first }.map { it.second }
}

/** The model words after /model name, as the model list's search reads them, with a reasoning level of
 *  it as the last word when there is one ("opus high") (App.model_by_words): what picking it picks and
 *  how its chip names it. [only] is a started chat's agent; a newest version before an older. */
fun modelByWords(words: List<String>, models: List<Model>, only: Agent?): Pair<String, String>? {
    val said = words.filter { it.isNotEmpty() }
    val offered = models.filter { only == null || it.agent == only }.sortedBy { it.older }
    fun named(find: List<String>) = offered.filter { find.joinToString(" ") in "${it.name} ${it.series} ${it.agent.title}".lowercase() }
    if (said.isEmpty()) return null
    named(said).firstOrNull()?.let { return it.series to it.name }
    if (said.size < 2) return null
    for (m in named(said.dropLast(1))) for (l in m.levels) if (l.lowercase() == said.last() || levelLabel(l).lowercase() == said.last()) {
        return "${m.series}@$l" to "${m.name} · ${levelLabel(l)}"
    }
    return null
}

/** A quote of [text] to put in the draft after [before] (app.blood's quote_block): set apart by a blank
 *  line, after the line naming where it is from ([head]) when there is one. */
fun quoteBlock(text: String, before: String, head: String = ""): String {
    val gap = if (before.isEmpty() || before.endsWith("\n\n")) "" else if (before.endsWith("\n")) "\n" else "\n\n"
    val named = if (head.isEmpty()) "" else "`$head`\n"
    return gap + named + text.trimEnd().split('\n').joinToString("") { if (it.isBlank()) ">\n" else "> $it\n" } + "\n"
}
