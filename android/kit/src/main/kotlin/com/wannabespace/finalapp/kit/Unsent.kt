package com.wannabespace.finalapp.kit

import java.io.File
import java.security.MessageDigest
import java.time.Instant

// The messages this device sent that its server is not known to have (the twin of FinalKit's Unsent.swift): kept on
// the disk till then, so one written with no link survives the app's end, and shown in their chat while they have
// not gone (App.show_unsent in machines/server_lines.blood). One handed to a link that was lost goes again only when
// its chat's log says it never arrived (sendAgain), after a launch as after a lost link.
//
// A link's file is the project's address, then a message a line, oldest first: "yes" when it was handed to a link,
// where its chat's last message stood then, its chat, its line and those that go before it.

/** The file of the project at [place]. */
fun Kept.unsent(place: String): File = File(waiting, MessageDigest.getInstance("SHA-256").digest(place.toByteArray()).take(12).joinToString("") { "%02x".format(it) })

/** Each file's address and messages. */
private fun Kept.unsentFiles(): List<Pair<String, List<Unsure>>> = waiting.listFiles()?.mapNotNull(::readUnsent) ?: emptyList()

private fun readUnsent(f: File): Pair<String, List<Unsure>>? {
    if (f.name.endsWith(".new")) return null
    val lines = runCatching { f.readText() }.getOrNull()?.split('\n')?.map(::decodeAll) ?: return null
    val place = lines[0].firstOrNull() ?: return null
    return place to lines.drop(1).filter { it.size >= 5 }.map { p -> Unsure(p[3], p[4], p.drop(5), Spot(p[1].toIntOrNull() ?: 0, p[2].toIntOrNull() ?: 0), given = p[0] == "yes") }
}

/** Keeps [all] as [f], whole or not at all, or takes it away when there is none. */
private fun writeUnsent(f: File, place: String, all: List<Unsure>) {
    if (all.isEmpty()) { f.delete(); return }
    val lines = listOf(listOf(place)) + all.map { listOf(if (it.given) "yes" else "", "${it.after.turn}", "${it.after.n}", it.chat, it.line) + it.setup }
    runCatching {
        f.parentFile?.mkdirs()
        val new = File(f.path + ".new")
        new.writeText(lines.joinToString("\n") { l -> l.joinToString("\t", transform = ::jsonString) })
        new.renameTo(f)
    }
}

/** The addresses of the projects with messages not sent yet. */
fun Kept.unsentPlaces(): List<String> = unsentFiles().map { it.first }

/** Drops the pictures no draft and no message not sent yet names, a day after they were attached. */
fun Kept.dropImages() {
    val drafts = shelf.keys.filter { it.startsWith("draft.") }.flatMap { draft(it.removePrefix("draft.")).images }
    val used = (drafts + unsentFiles().flatMap { (_, all) -> all.flatMap { it.item.images } }).map(::folderName).toSet()
    val old = System.currentTimeMillis() - 86_400_000
    images.listFiles { f -> f.name !in used && f.lastModified() < old }?.forEach { it.delete() }
}

/** Whether [line] says what chat [id] is, ahead of its first message. */
private fun sets(line: String, id: String): Boolean = listOf("bot", "folders", "pick", "account").any { line.startsWith("$it\t$id\t") }

/** Takes out of [lines] those that say what chat [id] is. */
internal fun takeSetup(lines: MutableList<String>, id: String): List<String> = lines.filter { sets(it, id) }.also { lines.removeAll { l -> sets(l, id) } }

/** The lines among those before [lines] [i], a "send", that say what its chat is, since the chat's last message. */
internal fun setup(lines: List<String>, i: Int): List<String> {
    val id = fields(lines[i], 3)[1]
    return lines.take(i).takeLastWhile { !it.startsWith("send\t$id\t") }.filter { sets(it, id) }
}

/** The message as its chat shows it. */
internal val Unsure.item: Item
    get() {
        val parts = decodeAll(fields(line.trimEnd('\n'), 4).getOrElse(3) { "" })
        return Item(Kind.User, parts.firstOrNull() ?: "", images = parts.drop(1), lot = if (given) Lot.Given else Lot.Waits)
    }

/** Its chat, for one its server does not have: made of what was to go before the message. */
private fun Unsure.made(machine: String): Chat {
    val c = Chat(chat, fields(line, 4).getOrElse(2) { "" }, machine = machine)
    for (l in setup) {
        val p = fields(l.trimEnd('\n'), if (l.startsWith("folders\t")) 3 else 4)
        c.applyRecord(p[0] + "\t" + p.last())
    }
    return c
}

/** The messages not known to have arrived: those handed to a link, then those that wait for one. */
internal val Project.pending: List<Unsure>
    get() = unsure + outbox.indices.filter { outbox[it].startsWith("send\t") }.map { Unsure(fields(outbox[it], 3)[1], outbox[it], setup(outbox, it), given = false) }

/** Takes up what the last run of the app had not sent. */
internal fun Project.takeUnsent() {
    val all = readUnsent(store ?: return)?.second ?: return
    unsure = all.filter { it.given }.map { it.copy(doubt = true) }
    outbox = all.filter { !it.given }.flatMap { it.setup + it.line } + outbox
    kept = pending
    showUnsent()
}

/** Notes on the disk what is not known to have arrived, before any of it is written to the link, and shows it. */
internal fun Project.keepUnsent() {
    val all = pending
    if (all != kept) {
        kept = all
        store?.let { writeUnsent(it, address, all) }
    }
    showUnsent()
}

/** Shows in each chat its messages that have not gone: every one with no link, else those that wait for their
 *  chat's log. */
internal fun Project.showUnsent() {
    val all = kept.filter { state != LinkState.Joined || !it.given || it.doubt }
    for ((i, c) in chats.withIndex()) {
        val mine = all.filter { it.chat == c.id }.map { it.item }
        if (c.unsent != mine) change(i) { unsent = mine }
    }
    // The server's rows say which chats there are, once they come.
    if (replaying) return
    for (u in all) if (chat(u.chat) == null) chats = chats + u.made(machine.id).also { it.unsent = all.filter { a -> a.chat == u.chat }.map { a -> a.item } }
}

/** Its rows are in: a chat of this device whose first message is still to go is there as one just sent. */
internal fun Project.startPending() {
    for (u in pending) {
        if (chat(u.chat)?.blank == false) continue
        if (chat(u.chat) == null) chats = chats + u.made(machine.id)
        change(chats.indexOfFirst { it.id == u.chat }) { busy = true; waiting = true; since = Instant.now() }
    }
}

/** Takes message [k] of chat [id] that has not gone back: into the draft with [edit], else for good. */
fun Project.unsend(id: String, k: Int, edit: Boolean) {
    val mine = pending.filter { it.chat == id }
    val u = mine.getOrNull(k) ?: return
    val handed = unsure.indices.filter { unsure[it].chat == id }
    if (k < handed.size) {
        unsure = unsure.filterIndexed { i, _ -> i != handed[k] }
        if (mine.size > 1) outbox = u.setup + outbox
    } else {
        val at = outbox.indices.filter { outbox[it].startsWith("send\t$id\t") }[k - handed.size]
        outbox = outbox.filterIndexed { i, _ -> i != at }
    }
    turns.remove(id)
    keepUnsent()
    // A chat made for it alone was never one.
    val c = chat(id)
    if (c != null && c.blank) {
        outbox = outbox.toMutableList().also { takeSetup(it, id) }
        if (!c.isBot) chats = chats.filter { it.id != id }
    }
    if (edit) gaveBack?.invoke(id, u.item)
}

/** Makes the worktree [name] of this folder for new chat [id] and gives where it is; with none, [Project.unmade] says
 *  why. */
suspend fun Project.newTree(name: String, id: String): String? {
    making = making + id
    unmade = unmade - id
    try {
        val (at, why) = madeTree(machine.run(Script.tree, listOf(path, path + WORKTREES + name, name, "")))
        if (at == null) unmade = unmade + (id to why)
        return at
    } catch (e: SSHFailure) {
        unmade = unmade + (id to trouble(e.message ?: "", machine.name).replace("; trying again", ""))
        return null
    } finally {
        making = making - id
    }
}

/** What Script.tree printed: where the worktree is, else git's words for why not. */
internal fun madeTree(out: String): Pair<String?, String> =
    out.split('\n').firstOrNull { it.startsWith("final-made\t") }?.let { it.removePrefix("final-made\t") to "" } ?: (null to out.trim().ifEmpty { "git did not run." })
