package com.wannabespace.finalapp.kit

// Whether a reply ends by asking the person something, read from its Markdown text alone: the twin
// of the Mac's lib/asks.blood, read conservatively: only how the reply ends counts, and only a
// question plainly put to the person.

const val QUESTION_MAX = 160
const val CHOICES_MAX = 6
private const val CHOICE_MAX = 90
private const val ENDING_MAX = 4000

/** The question [text] ends asking (its last sentence, plain, cut at QUESTION_MAX), or "" (question_of). */
fun questionOf(text: String): String {
    val blocks = asksBlocks(ending(text))
    val last = blocks.lastOrNull() ?: return ""
    if (listItems(last).size < 2) return asked(last)
    val first = last.substringBefore('\n')
    val lead = if (!listItem(first)) first else blocks.getOrElse(blocks.size - 2) { "" }
    return if (choices(last).isEmpty()) "" else asked(lead)
}

/** The choices the reply offers with its question (choices_of): a list of two to CHOICES_MAX short
 *  ones right before or after it, or "…: A or B?"; each as the person would answer it. */
fun choicesOf(text: String): List<String> {
    if (questionOf(text).isEmpty()) return emptyList()
    val blocks = asksBlocks(ending(text))
    val last = blocks.last()
    val after = choices(last)
    if (after.isNotEmpty()) return after
    if (blocks.size >= 2) {
        val before = choices(blocks[blocks.size - 2])
        if (before.isNotEmpty() && last.split('\n').size <= 2) return before
    }
    return either(questionOf(text))
}

/** One of several questions a reply ends asking (Asked): its words as the reply puts them, the
 *  question itself and its choices. */
data class Asked(val lead: String, val question: String, val choices: List<String>)

/** The questions [text] ends asking when it asks several, each with its own choices, in order
 *  (questions_of); none for one, or for anything else at the end. */
fun questionsOf(text: String): List<Asked> = severalAt(text).first

/** [questionsOf] and how many of the reply's last blocks they take. */
private fun severalAt(text: String): Pair<List<Asked>, Int> {
    val blocks = asksBlocks(ending(text))
    val back = mutableListOf<Asked>()
    var k = blocks.size
    while (k > 0) {
        val b = blocks[k - 1]
        val nested = nestedQuestions(b)
        if (nested.isNotEmpty()) { back += nested.asReversed(); k -= 1; continue }
        val cs = choices(b)
        if (cs.isEmpty()) break
        val first = b.substringBefore('\n')
        val lead = if (!listItem(first)) first else if (k >= 2) blocks[k - 2] else break
        val q = asked(lead)
        if (q.isEmpty()) break
        back += Asked(unmark(lead.replace("\n", " ")), q, cs)
        k -= if (listItem(first)) 2 else 1
    }
    return if (back.size < 2) emptyList<Asked>() to 0 else back.asReversed().toList() to blocks.size - k
}

private fun nestedQuestions(b: String): List<Asked> {
    val out = mutableListOf<Asked>()
    var lead = ""
    var cs = listOf<String>()
    fun keep(): Boolean {
        val q = asked(lead)
        if (q.isEmpty() || cs.size !in 2..CHOICES_MAX || cs.any { it.isEmpty() || it.bytes > CHOICE_MAX }) return false
        out += Asked(unmark(lead), q, cs)
        return true
    }
    for (l in b.split('\n')) {
        if (!listItem(l)) return emptyList()
        val t = l.trim()
        if (!l.startsWith(' ') && !l.startsWith('\t')) {
            if (lead.isNotEmpty() && !keep()) return emptyList()
            if (itemText(t) == t || l.first() !in '0'..'9') return emptyList()
            lead = itemText(t)
            cs = emptyList()
        } else {
            if (lead.isEmpty()) return emptyList()
            cs = cs + unmark(itemText(t))
        }
    }
    return if (lead.isEmpty() || !keep()) emptyList() else out
}

/** The person's one message answering several questions (answers_text): a line each, in order. */
fun answersText(qs: List<Asked>, picks: List<String>): String =
    qs.mapIndexed { i, q -> "${i + 1}. ${stripEnd(q.question, listOf("?", "？", "؟", " "))}: ${picks.getOrElse(i) { "" }}" }.joinToString("\n")

/** The picks a message of the person's made of questions [qs] (picks_of); none unless every line is one. */
fun picksOf(qs: List<Asked>, said: String): List<Int> {
    val lines = said.trim().split('\n')
    if (lines.size != qs.size) return emptyList()
    val out = qs.mapIndexed { i, q -> q.choices.indexOfFirst { lines[i].trim().endsWith(": $it") } }
    return if (-1 in out) emptyList() else out
}

private fun ending(text: String): String {
    val b = text.toByteArray()
    if (b.size <= ENDING_MAX) return text
    val tail = String(b, b.size - ENDING_MAX, ENDING_MAX, Charsets.UTF_8)
    val nl = tail.indexOf('\n')
    return if (nl < 0) tail else tail.substring(nl)
}

private fun fence(t: String) = t.startsWith("```") || t.startsWith("~~~")

/** The reply's blocks, blank lines apart, trimmed; none when it ends in a code block. */
private fun asksBlocks(text: String): List<String> {
    val out = mutableListOf<String>()
    val cur = mutableListOf<String>()
    fun close() {
        val t = cur.joinToString("\n").trim()
        if (t.isNotEmpty()) out += t
        cur.clear()
    }
    var fenced = false
    var lastFenced = false
    for (raw in text.split('\n')) {
        val line = raw.trimEnd()
        if (fence(line.trimStart())) {
            fenced = !fenced
            lastFenced = true
            close()
        } else if (!fenced) {
            if (line.isBlank()) { close(); continue }
            lastFenced = false
            cur += line
        }
    }
    close()
    return if (fenced || lastFenced) emptyList() else out
}

private val closing = listOf(")", "\"", "'", "”", "»", "*", "_", " ")

private fun asked(b: String): String {
    val t = b.trim()
    if (t.isEmpty()) return ""
    val line = t.substringAfterLast('\n')
    if (t[0] in "#>|" || listItem(line)) return ""
    // A question mark inside code is the code's.
    if (stripEnd(line, closing).endsWith("`")) return ""
    val end = stripEnd(unmark(line), closing)
    if (end.isEmpty() || end.last() !in "?？؟") return ""
    // An address's query is not a question.
    if ("://" in end.substringAfterLast(' ')) return ""
    val q = lastSentence(end)
    if (closer(q)) return ""
    return if (q.bytes > QUESTION_MAX) cutBytes(q, QUESTION_MAX - 1) + "…" else q
}

private fun lastSentence(t: String): String {
    val body = t.dropLast(1)
    val at = listOf(". ", "! ", "? ", "。", "！", "？").mapNotNull { sep ->
        body.lastIndexOf(sep).takeIf { it >= 0 }?.let { it + sep.length }
    }.filter { it < body.length }.maxOrNull() ?: 0
    return t.substring(at).trim()
}

private val closers = listOf(
    "let me know", "feel free", "anything else", "any other questions", "any questions", "what else can i", "how else can i", "something else i can",
    "need anything else", "hope this helps", "make sense?", "does that help", "does this help", "sound good?", "sounds good?", "happy to help",
)

private fun closer(q: String): Boolean = q.lowercase().let { l -> closers.any { it in l } }

private fun choices(b: String): List<String> {
    val items = listItems(b)
    return if (items.size !in 2..CHOICES_MAX || items.any { it.isEmpty() || it.bytes > CHOICE_MAX }) emptyList() else items
}

private fun listItems(b: String): List<String> {
    val out = mutableListOf<String>()
    b.split('\n').forEachIndexed { i, raw ->
        val l = raw.trim()
        if (listItem(l)) out += unmark(itemText(l)) else if (i > 0) return emptyList()
    }
    return out
}

private fun listItem(l: String): Boolean = l.trim().let { itemText(it) != it }

private val itemMark = Regex("^(?:- \\[ \\] |[-*+•] |(?:[0-9]{1,3}|[a-hA-H])[.)] )")

private fun itemText(l: String): String = itemMark.find(l)?.let { l.substring(it.value.length) } ?: l

private fun words(s: String): Int = parts(s, ' ').size

private fun either(q: String): List<String> {
    val body = stripEnd(q, listOf("?", "？", " "))
    val or = body.indexOf(", or ")
    if (or >= 0) {
        val a = body.substring(0, or)
        val b = body.substring(or + 5)
        return if (words(a) <= 6 && words(b) <= 6 && " or " !in b) listOf(upperFirst(a), upperFirst(b)) else emptyList()
    }
    val at = listOf(": ", ", ", " — ", " - ").mapNotNull { sep -> body.lastIndexOf(sep).takeIf { it >= 0 }?.let { it + sep.length } }.maxOrNull() ?: return emptyList()
    val sides = body.substring(at).split(" or ")
    if (sides.size != 2) return emptyList()
    val a = sides[0].trim().removePrefix("(")
    val b = stripEnd(sides[1].trim(), listOf(")"))
    if (a.isEmpty() || b.isEmpty() || words(a) > 4 || words(b) > 4) return emptyList()
    return listOf(upperFirst(a), upperFirst(b))
}

private fun upperFirst(s: String): String = if (s.isNotEmpty() && s[0] in 'a'..'z') upFirst(s) else s

private val written = Regex("\\[([^\\[]*?)\\]\\([^)]*\\)")

internal fun unmark(s: String): String =
    // A link reads as its words.
    s.replace("**", "").replace("__", "").replace("`", "").replace(written) { it.groupValues[1] }.trim()

private fun stripEnd(s: String, ends: List<String>): String {
    var out = s
    while (true) out = out.removeSuffix(ends.firstOrNull { out.endsWith(it) } ?: return out)
}

/** What the end of a reply asks, as the transcript shows it. [body]: the reply's text without the
 *  choices' lists, or without the several questions. [choices]: one question's. [several]: several
 *  questions, one at a time. */
data class Asking(val body: String, val choices: List<String>, val several: List<Asked>)

/** What reply [text] asks, for a reply the chat waits on (Chat.asking on the Mac: the last turn's
 *  final reply, the turn neither failed nor stopped); null when it asks nothing to pick. */
fun askingOf(text: String): Asking? {
    val (several, taken) = severalAt(text)
    if (several.isNotEmpty()) return Asking(dropBlocks(text, taken, null), emptyList(), several)
    val cs = choicesOf(text)
    if (cs.isEmpty()) return null
    val blocks = asksBlocks(ending(text))
    val last = blocks.last()
    // The list is the last block (under its question line, kept when its items go), or the one before
    // a short question line.
    val lead = last.substringBefore('\n')
    if (choices(last) == cs) return Asking(dropBlocks(text, 1, lead.takeIf { !listItem(it) }), cs, emptyList())
    if (blocks.size >= 2 && choices(blocks[blocks.size - 2]) == cs) return Asking(dropBlocks(text, 2, null) + "\n\n" + last, cs, emptyList())
    return Asking(text, cs, emptyList())
}

/** [text] without its last [n] blocks (as asksBlocks reads them), [keep] put back in their place. */
private fun dropBlocks(text: String, n: Int, keep: String?): String {
    var lines = text.split('\n').dropLastWhile { it.isBlank() }
    repeat(n) { lines = lines.dropLastWhile { it.isNotBlank() }.dropLastWhile { it.isBlank() } }
    val out = lines.joinToString("\n")
    return if (keep == null) out else if (out.isEmpty()) keep else "$out\n\n$keep"
}

/** The last turn's final reply: none for a turn that failed or was stopped. */
private val Chat.finalReply: Item?
    get() {
        for (it in items.asReversed()) {
            if (it.kind == Kind.Error || it.stopped || it.kind == Kind.User || it.kind == Kind.Wake) return null
            if (it.kind == Kind.Assistant && it.text.isNotBlank()) return it
        }
        return null
    }

/** The question the last turn's final reply ends asking (server/chats/chat.blood's Chat.asking), read from
 *  its items as its turn ends. The server's own reading comes in each "list" record (asksAs), so a
 *  chat not opened has it too. */
internal fun Chat.endsAsking(): String = finalReply?.let { questionOf(it.text) } ?: ""

/** The reply the chat waits on the person for, by its id, with what it asks to pick: the last turn's
 *  final reply, when the chat asks (asksAs, the one reading of whether it does) and the question
 *  comes with something to pick; null while the chat works. */
val Chat.asking: Pair<Int, Asking>?
    get() {
        if (busy || unsent.isNotEmpty() || !whole || asksAs.isEmpty()) return null
        val it = finalReply ?: return null
        return askingOf(it.text)?.let { ask -> it.id to ask }
    }

/** The choice of a question the person's next message answered with, word for word (chosen_of). */
fun chosenOf(reply: String, said: String): Int? {
    if (said.bytes > CHOICE_MAX * 4 || questionOf(reply).isEmpty()) return null
    return choicesOf(reply).indexOf(said.trim()).takeIf { it >= 0 }
}

/** A question the person answered, read back from the transcript, never kept: the choices it offered
 *  and which of them was picked. */
data class Answered(val choices: List<String>, val pick: Int)

/** The choice of item [i]'s question that the person's next message answered with, word for word
 *  (chosen_of in chat/questions.blood): none when another reply came between. */
fun Chat.chosen(i: Int): Int? {
    if (i !in items.indices) return null
    for (it in items.drop(i + 1)) {
        if (it.kind == Kind.User) return chosenOf(items[i].text, saidFrom(it.text)?.text ?: it.text)
        if (it.kind == Kind.Assistant && it.text.isNotBlank()) return null
    }
    return null
}

/** What reply [i]'s questions were answered with (chosen_parts in window/app.blood): its one question's pick,
 *  or one for each of several, parsed back from the one message that answered them all (picksOf);
 *  none when it was not answered with its choices. */
fun Chat.answered(i: Int): List<Answered> {
    if (i !in items.indices || items[i].kind != Kind.Assistant) return emptyList()
    val text = items[i].text
    chosen(i)?.let { return listOf(Answered(choicesOf(text), it)) }
    val qs = questionsOf(text)
    if (qs.size < 2) return emptyList()
    val said = items.drop(i + 1).firstOrNull { it.kind == Kind.User } ?: return emptyList()
    val picks = picksOf(qs, said.text)
    return if (picks.size == qs.size) qs.zip(picks) { q, p -> Answered(q.choices, p) } else emptyList()
}

/** The item of a list that was picked, when the list is a question's choices (its items read as
 *  choicesOf reads them): the one the transcript draws with a check in place of its marker. */
fun tick(items: List<ListItem>, answered: List<Answered>): Int? {
    val said = items.map { item -> (item.blocks.firstOrNull() as? Block.Paragraph)?.let { unmark(it.text) } ?: "" }
    return answered.firstOrNull { it.choices == said && it.pick < said.size }?.pick
}
