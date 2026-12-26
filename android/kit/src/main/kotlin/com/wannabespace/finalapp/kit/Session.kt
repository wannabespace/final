package com.wannabespace.finalapp.kit

import java.io.File
import java.time.Instant
import java.util.Base64
import kotlin.properties.ReadWriteProperty
import kotlin.reflect.KProperty
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job as Running
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/** What a screen watches: reading a [watched] property is told to the object's [Mark], and so is every
 *  write, so whatever drew with it is drawn again (Observation, on the iPhone). */
abstract class Watched {
    interface Mark {
        fun read()
        fun changed()
    }

    companion object {
        /** Makes each object's mark: the app's, set before any is made; none in a test. */
        var marks: () -> Mark? = { null }
    }

    private val mark = marks()

    protected fun <T> watched(first: T): ReadWriteProperty<Any?, T> = object : ReadWriteProperty<Any?, T> {
        private var value = first

        override fun getValue(thisRef: Any?, property: KProperty<*>): T {
            mark?.read()
            return value
        }

        override fun setValue(thisRef: Any?, property: KProperty<*>, value: T) {
            val old = this.value
            this.value = value
            if (old !== value) mark?.changed()
        }
    }
}

/** How a link to a machine stands, said as the composer's place line says it. */
sealed interface LinkState {
    data object Idle : LinkState
    data class Connecting(val words: String) : LinkState
    data object Joined : LinkState
    /** Why it failed, and whether only a person can mend it. */
    data class Failed(val why: String, val lasting: Boolean) : LinkState
    /** The machine's key is new to this device: the person trusts it once. */
    data class NewHost(val name: String, val fingerprint: String, val key: String) : LinkState
}

private val dialer = CoroutineScope(SupervisorJob() + Dispatchers.IO)

/** One machine: its ssh connection, shared by every project open on it and by the scripts the phone runs
 *  there (folders, projects, the folder's scan). It and its projects live on the main thread. */
class Machine(remote: Remote, val provider: Provider) : Watched() {
    val remote: Remote = remote.machine
    var state: LinkState by watched<LinkState>(LinkState.Idle)

    /** The folders the server there has chats in, newest first; null until asked. */
    var projects: List<ProjectAt>? by watched<List<ProjectAt>?>(null)

    /** The worktree folders of chats there that are gone (App.folder_gone), each asked once a session,
     *  all those asked at once in one call (Script.goneAll). */
    var gone: Set<String> by watched<Set<String>>(emptySet())
        private set

    /** Answers scripts without a link (the demo). */
    var canned: ((String) -> String)? = null

    val id: String get() = remote.address
    val name: String get() = remote.name
    private var conn: SSHConnection? = null
    private var dialing: Deferred<SSHConnection>? = null
    private var looked: Set<String> = emptySet()

    /** The connection, made again when it was lost. */
    suspend fun connection(): SSHConnection {
        conn?.let { if (it.isActive) return it }
        dialing?.let { return it.await() }
        val task = dialer.async { SSHConnection.connect(remote.bare, remote.port, remote.user.ifEmpty { "root" }, KeyStore.key, KnownHosts) }
        dialing = task
        try {
            val c = task.await()
            conn = c
            if (state is LinkState.NewHost) state = LinkState.Idle
            return c
        } catch (e: SSHFailure.NewHost) {
            state = LinkState.NewHost(name, e.fingerprint, e.key)
            throw e
        } finally {
            dialing = null
        }
    }

    /** Asks which of [folders] are gone, those not asked before this session. */
    suspend fun lookGone(folders: List<String>) {
        val new = (folders.toSet() - looked).sorted()
        if (new.isEmpty()) return
        looked = looked + new
        // A list that goes before the answer comes does not cut it short.
        val out = withContext(NonCancellable) { runCatching { run(Script.goneAll, new) }.getOrNull() }
        if (out == null) looked = looked - new.toSet() else gone = gone + goneOf(out, new)
    }

    /** What the open chat's own check found of its folder. */
    fun markGone(folder: String, isGone: Boolean) {
        looked = looked + folder
        gone = if (isGone) gone + folder else gone - folder
    }

    /** Trusts the key the machine showed, from now on. */
    fun trust() {
        val st = state as? LinkState.NewHost ?: return
        KnownHosts.trust(remote.hostID, st.key)
        state = LinkState.Idle
    }

    /** Runs [script] there with [args] and gives what it printed. */
    suspend fun run(script: String, args: List<String> = emptyList()): String {
        canned?.let { return it(script) }
        val raw = collect(open(Script.command(script, args)))
        return Script.output(raw) ?: raw
    }

    /** Asks the server's machine which folders it has chats in. */
    suspend fun loadProjects() {
        try {
            projects = parseProjects(run(Script.projects))
            if (state is LinkState.Failed) state = LinkState.Idle
        } catch (e: SSHFailure.NewHost) {
            // connection() has said so in [state].
        } catch (e: SSHFailure) {
            val why = trouble(e.message ?: "", name)
            state = LinkState.Failed(why, lasting(why))
        }
    }

    /** The folders in [path] there (the home folder for ""): where that is, and its folders. */
    suspend fun folders(path: String): Folders {
        val out = run(Script.folders, listOf(path))
        return parseFolders(out) ?: throw SSHFailure.Other(lastLine(out))
    }

    /** Runs [command] there, its output as it comes. */
    suspend fun open(command: String): Exec = connection().open(command)

    fun drop() {
        conn?.close()
        conn = null
    }
}

/** A "send" line handed to the server and not yet echoed back, and how many messages its chat showed
 *  before it (app.blood's Unsure). */
private data class Unsure(val chat: String, val line: String, val had: Int)

/** A chat of another folder on the machine, as its server tells of it (brief in server/server.blood):
 *  its id, folder, title, state ("working", "unseen", "failed", "idle") and when it was last active
 *  (wall nanoseconds). */
data class Brief(val id: String, val cwd: String, val title: String, val state: String, val active: Double) {
    /** Whether it is in folder [path] or one of its worktrees. */
    fun within(path: String): Boolean = cwd == path || cwd.startsWith(path + WORKTREES)

    companion object {
        fun of(p: List<String>): Brief? = if (p.size < 5) null else Brief(p[0], p[1], p[2], p[3], p[4].toDoubleOrNull() ?: 0.0)
    }
}

/** One project on a machine as a window sees it (app.blood's App): its server's chats, kept by a
 *  final --attach link that is made again whenever it drops. [path] is the folder on the machine. */
class Project(val machine: Machine, val path: String, private val scope: CoroutineScope = MainScope()) : Watched() {
    var chats: List<Chat> by watched<List<Chat>>(emptyList())

    /** What the machine's server listed, else what the Mac starts with (startingModels). */
    var models: List<Model> by watched<List<Model>>(startingModels)
    var state: LinkState by watched<LinkState>(LinkState.Idle)

    /** Whether the server has replayed its chats since the link was made. */
    var ready: Boolean by watched<Boolean>(false)

    /** The chat on screen, which is looked at while the app is in front ([seen]). */
    var watching: String? by watched<String?>(null)

    /** Whether the server said the state it sent on this link is whole (the "brief" mark). */
    var found: Boolean by watched<Boolean>(false)
        private set

    /** What works or ended unseen in the machine's other folders, as its server tells it. */
    var elsewhere: List<Brief> by watched<List<Brief>>(emptyList())
        private set

    /** What the server's start did to its store ("store"), shown till the person closes it. */
    var note: String by watched<String>("")
    /** What the machine's server says of each CLI's limits there ("limits" lines, asked with "limits"). */
    var limits: List<Limits> by watched<List<Limits>>(emptyList())
        private set

    /** The last four of each CLI's API key on this machine, by its command ("keys"): never a key. */
    var keys: Map<String, String> by watched<Map<String, String>>(emptyMap())
        private set

    /** What the server found for the search [hitsFor] in transcripts this device does not hold
     *  ("found"): the chats' ids. */
    private var hitsFor = ""
    private var hits: List<String> by watched<List<String>>(emptyList())

    /** What a new bot's person wrote for its notes, until its first message makes it. */
    var botNotes: Map<String, String> by watched<Map<String, String>>(emptyMap())

    /** Why the server refused the last edit of a chat's ("refused", in its own words), till the next. */
    var refused: Map<String, String> by watched<Map<String, String>>(emptyMap())
        private set

    /** Usage.kt: where events go, the new chats already said, the turns this phone's messages began, and
     *  whether this link was said to have come whole. */
    internal var usage: Usage? = Usage.shared
    internal val begun = HashSet<String>()
    internal val turns = HashMap<String, Turn>()
    private var linkSaid = false

    /** Called when a turn ends live (not in a replay), for the notification. */
    var finished: ((Chat) -> Unit)? = null

    /** Takes what is sent instead of a server (the demo). */
    var offline: ((id: String, text: String) -> Unit)? = null

    /** The chat whose log was asked for ("open"), those whose log is coming in, the chat whose earlier
     *  turns were asked for ("page") and them as they come, and the search last asked. */
    private var askedOpen = ""
    private var opening: Set<String> = emptySet()
    private var paging: String by watched<String>("")
    private var pageIn: Chat? = null
    private var askedFind = ""

    internal var outbox: List<String> = emptyList()
    private var unsure: List<Unsure> = emptyList()

    /** Messages sent on the link before this one, not yet echoed: the replay says which arrived. */
    private var carried: List<Unsure> = emptyList()
    private var replaying = false
    private var channel: Exec? = null
    private var loop: Running? = null
    private var fails = 0
    private var kick: CompletableDeferred<Unit>? = null
    private val seed = System.currentTimeMillis().toString()
    private var made = 0

    val id: String get() = machine.id + path
    val address: String get() = machine.remote.at(path)
    val name: String get() = folderName(path)

    private fun index(id: String): Int = chats.indexOfFirst { it.id == id }

    /** Changes a copy of chat [i] and puts it in its place: what a screen holds is never changed. */
    private inline fun change(i: Int, f: Chat.() -> Unit) {
        val c = chats[i].copy()
        c.f()
        chats = chats.toMutableList().also { it[i] = c }
    }

    fun chat(id: String): Chat? = chats.firstOrNull { it.id == id }

    /** The chats the list shows, newest first: the plain chats, not bots, and not started by one (those
     *  show under their bot). */
    val listed: List<Chat> get() = chats.filter { !it.archived && plain(it) }.asReversed()

    /** The chats put away, newest first. */
    val archived: List<Chat> get() = chats.filter { it.archived }.asReversed()

    // Bots

    /** The bots, in the order they were made: started ones, and one being made while it is open. */
    val bots: List<Chat> get() = chats.filter { it.isBot && !it.archived && (!it.blank || it.id == watching) }

    /** The chats chat [id] started, oldest first. */
    fun kids(id: String): List<Chat> = if (id.isEmpty()) emptyList() else chats.filter { it.parent == id }

    /** Whether a chat belongs in the plain list. */
    fun plain(c: Chat): Boolean = !c.isBot && (c.parent.isEmpty() || chats.none { it.id == c.parent && it.isBot })

    /** What the chats bot [id] started have used, all together. */
    fun spent(id: String): Meter = kids(id).fold(Meter()) { m, c -> m.plus(c.meter) }

    /** A bot's state and how many of the chats it started are working. */
    fun botState(b: Chat): Pair<BotState, Int> {
        val working = kids(b.id).count { it.busy }
        val st = when {
            b.blank -> BotState.New
            b.busy -> BotState.Working
            b.failed -> BotState.Failed
            working > 0 -> BotState.Waiting
            needsYou(b) -> BotState.NeedsYou
            else -> BotState.Idle
        }
        return st to working
    }

    /** Whether chat [c] waits on the person, for bots and chats alike (App.needs_you in bots.blood): it
     *  ended unseen, nothing it started still works, and it is a bot (which reports back) or its last
     *  turn ended asking the person something (asksAs). */
    fun needsYou(c: Chat): Boolean = !c.busy && c.hold == null && c.unread && kids(c.id).none { it.busy } && (c.isBot || c.asksAs.isNotEmpty())

    /** A new bot drawn from [seed] and named from it, in this folder; made on the server with its first
     *  message. */
    fun newBot(seed: ULong): String {
        val c = Chat(newID(), path, machine = machine.id, bot = spriteName(seed), seed = seed)
        chats = chats + c
        return c.id
    }

    /** A new avatar for bot [id]; one not started yet takes the new seed's name too, unless it was named
     *  by hand. A started bot's server keeps it. */
    fun shuffle(id: String, seed: ULong) {
        val i = index(id)
        val b = chats.getOrNull(i)?.takeIf { it.isBot } ?: return
        if (!b.blank) say(records("bot\t$id\t${b.cwd}", listOf(b.bot, "$seed")))
        change(i) {
            if (blank && bot == spriteName(this.seed)) bot = spriteName(seed)
            this.seed = seed
        }
    }

    /** Names a bot not started yet. */
    fun nameBot(id: String, name: String) {
        val i = index(id)
        if (i >= 0 && chats[i].blank) change(i) { bot = name }
    }

    /** Does [op] to [path] in bot [id]'s folders (App.bot_folder): a new bot's are its own until it is
     *  made; a started one's go whole to its server ("folders <id> <paths…>"), which moves it when the
     *  first changes (a fresh session) and not while it works. */
    fun botFolder(id: String, op: FolderOp, path: String) {
        val i = index(id)
        val b = chats.getOrNull(i)?.takeIf { it.isBot } ?: return
        val list = b.foldersAfter(op, path) ?: return
        if (b.blank) {
            change(i) { cwd = list[0]; folders = list.drop(1) }
        } else if (list[0] == b.cwd || !b.busy) say(records("folders\t$id", list))
    }

    /** Removes bot [id]'s schedule [n] (0 the first), as its list's button does; the server answers
     *  "scheduled", or "refused" and why (Msg.Unschedule). */
    fun unschedule(id: String, n: Int) {
        val c = chat(id) ?: return
        if (!c.isBot || n !in c.schedules.indices) return
        refused = refused - id
        say("unschedule\t$id\t${n + 1}")
    }

    /** A new chat's id: unique to this device's run, as a window's are. */
    fun newID(): String = "$seed-${++made}"

    /** Whether [id] is a chat this device made here and has not sent yet, rather than one of the server's
     *  that its rows have not brought in. */
    fun isNew(id: String): Boolean = id.startsWith("$seed-")

    // The link

    fun start() {
        if (loop == null) loop = scope.launch { run() }
    }

    fun stop() {
        loop?.cancel()
        loop = null
        channel?.close()
        channel = null
        state = LinkState.Idle
    }

    /** Connects again now, after a failure the person has dealt with (Try Again). */
    fun retry() {
        fails = 0
        val k = kick
        if (k != null) k.complete(Unit) else start()
    }

    private suspend fun pause(seconds: Long) {
        val k = CompletableDeferred<Unit>()
        kick = k
        withTimeoutOrNull(seconds * 1000) { k.await() }
        kick = null
    }

    private suspend fun run() {
        while (true) {
            var joined = false
            var said = StringBuilder()
            try {
                if (state !is LinkState.Failed) state = LinkState.Connecting("Connecting to ${machine.name}…")
                val ch = machine.open("bash -ls")
                channel = ch
                try {
                    ch.write(Script.attach)
                    val buf = LineBuffer()
                    read@ for (b in ch.output) for (l in buf.take(b)) {
                        if (joined) {
                            if (l.startsWith("build\t")) settle() else receive(l)
                        } else if (l == Script.ATTACHED) {
                            joined = true
                            fails = 0
                            state = LinkState.Joined
                            rejoin()
                            // Each chat's row (lazy), a chat's log as it opens and its last turns first
                            // (pages), what other folders have (news) and what the start did to the store
                            // (store); build is answered after.
                            ch.write("lazy\npages\nhello\t$path\nnews\nstore\nkeys\nlimits\nbuild\t0\n")
                            flush()
                        } else if (l.startsWith(Script.NEED)) {
                            said = StringBuilder("Final is not on ${machine.name} (${l.removePrefix(Script.NEED)}): open a folder there once from Final on a Mac, which puts it there.")
                            break@read
                        } else if (l.isNotBlank()) said.append(l).append('\n')
                    }
                } finally {
                    ch.close()
                }
            } catch (e: SSHFailure.NewHost) {
                state = LinkState.NewHost(machine.name, e.fingerprint, e.key)
                pause(3600)
                continue
            } catch (e: SSHFailure) {
                said = StringBuilder(e.message ?: "")
            }
            channel = null
            ready = ready && joined
            if (joined) {
                state = LinkState.Connecting("Lost ${machine.name}, connecting again…")
                continue
            }
            val out = said.toString()
            val why = if (out.startsWith("Final is not on")) out else trouble(out.ifEmpty { "connection closed" }, machine.name)
            fails += 1
            state = LinkState.Failed(why, lasting(why))
            pause(if (lasting(why)) 3600 else minOf(60L, 5L shl (minOf(fails, 5) - 1)))
        }
    }

    /** Hands [line] to the server, now or once it is joined. */
    private fun say(line: String) {
        outbox = outbox + (line + "\n")
        flush()
    }

    /** Writes what waits for the server, once it is joined. */
    private fun flush() {
        val ch = channel ?: return
        if (state != LinkState.Joined || outbox.isEmpty()) return
        val out = outbox
        outbox = emptyList()
        for (line in out) {
            if (line.startsWith("send\t")) {
                val f = fields(line.removeSuffix("\n"), 4)
                val had = unsure.count { it.chat == f[1] } + (chat(f[1])?.said ?: 0)
                unsure = unsure + Unsure(f[1], line, had)
                // The images it names go first, for a server that cannot read this device's files.
                for (path in decodeAll(f[3]).drop(1)) {
                    val data = runCatching { File(path).readBytes() }.getOrNull() ?: continue
                    ch.write("image\t${folderName(path)}\t${Base64.getEncoder().encodeToString(data)}\n")
                }
            }
            ch.write(line)
        }
    }

    /** Starts over on a new link, which replays every chat: what was not sent yet is kept. */
    internal fun rejoin() {
        carried = unsure
        unsure = emptyList()
        replayed(null)
        // New bots are this device's alone: the server's replay does not bring them back (App.rejoin).
        chats = chats.filter { it.blank && it.isBot }
        replaying = true
        found = false
        elsewhere = emptyList()
        askedOpen = ""
        opening = emptySet()
        paging = ""
        pageIn = null
        askedFind = ""
    }

    /** The server has replayed its chats: a message it shows no sign of getting goes again. */
    internal fun settle() {
        replaying = false
        ready = true
        // Only what went on an earlier link: what was sent on this one is answered after the replay.
        outbox = carried.filter { (chat(it.chat)?.said ?: 0) <= it.had }.map { it.line } + outbox
        carried = emptyList()
        ask()
        flush()
        caughtUp((unsure.map { it.chat } + outbox.filter { it.startsWith("send\t") }.map { fields(it, 3)[1] }).toSet())
        if (path == "*" && !linkSaid) {
            linkSaid = true
            trackLink()
        }
    }

    /** What this device needs of a server that sends "list" records (App.ask): the log of the chat on
     *  screen, once. */
    private fun ask() {
        val w = watching ?: return
        val c = chat(w) ?: return
        if (c.whole || askedOpen == w) return
        askedOpen = w
        outbox = outbox + "open\t$w\n"
    }

    /** Chat [id] is on screen: it is looked at, and its log asked for when it is only a row. */
    fun show(id: String) {
        watching = id
        opened(id)
        seen(id)
        ask()
        flush()
    }

    /** Asks for the turns of chat [id] before those it holds, as its transcript nears its top (App.ask's
     *  "page"), or every one of them with [all]. */
    fun more(id: String, all: Boolean = false) {
        val c = chat(id) ?: return
        if (paging.isNotEmpty() || !c.whole || c.earlier <= 0) return
        paging = id
        say(records("page", listOf(id, "${c.earlier}") + if (all) listOf("all") else emptyList()))
    }

    /** Whether earlier turns of chat [id] are on their way. */
    fun paging(id: String): Boolean = paging == id

    /** Whether chat [c] is what the search [find] asks for (App.matches): by its title, else by what it
     *  says, which the server finds for a chat this device does not hold whole. */
    fun matches(c: Chat, find: String): Boolean {
        val f = find.trim()
        if (f.isEmpty() || containsFolded(c.title, f)) return true
        return if (c.whole && c.earlier == 0) c.says(f) else hitsFor == f && c.id in hits
    }

    /** The search typed: the server is asked what its transcripts hold ("find") when some chat here is
     *  not held whole. */
    fun search(find: String) {
        val f = find.trim()
        if (f == askedFind) return
        askedFind = f
        if (f.isNotEmpty() && chats.any { !it.whole || it.earlier > 0 }) say(record("find", f))
    }

    /** The store's note was read: no window shows it again ("store\tseen"). */
    fun closeNote() {
        note = ""
        say("store\tseen")
    }

    /** Applies one line from the server: a chat id, a tab, then a record. */
    fun receive(line: String) {
        val f = fields(line, 2)
        if (f.size != 2) return
        val (id, rec) = f
        when {
            id == "models" -> parseModels(rec).let { if (it.isNotEmpty()) models = it }
            id == "store" -> note = decodeAll(rec).firstOrNull() ?: note
            id == "keys" -> keys = parseKeys(rec)
            // What the machine's server says of a CLI's limits there, in place of what it said before.
            id == "limits" -> Limits.of(decodeAll(rec))?.let { l -> limits = limits.filter { it.agent != l.agent || it.via != l.via } + l }
            // The server's answer to an edit: "<id>\tscheduled", or "<id>\trefused\t<why>".
            rec == "scheduled" -> refused = refused - id
            rec.startsWith("refused\t") -> refused = refused + (id to (decodeAll(rec.drop(8)).firstOrNull() ?: ""))
            id == "found" -> decodeAll(rec).let {
                if (it.isNotEmpty()) {
                    hitsFor = it[0]
                    hits = it.drop(1)
                }
            }
            // Not a chat: the mark that the state is whole, after "news".
            id == "brief" -> {
                val parts = decodeAll(rec)
                if (parts == listOf("*")) found = true
                val b = Brief.of(parts) ?: return
                elsewhere = elsewhere.filter { it.id != b.id } + if (b.state == "idle") emptyList() else listOf(b)
            }
            else -> receive(id, rec)
        }
    }

    private fun receive(id: String, rec: String) {
        if (!replaying && (rec.startsWith("user\t") || rec.startsWith("queued\t"))) {
            val k = unsure.indexOfFirst { it.chat == id }
            if (k >= 0) unsure = unsure.filterIndexed { j, _ -> j != k }
        }
        val now = Instant.now()
        val i = index(id)
        if (i < 0) {
            val c = Chat(id, path, machine = machine.id)
            c.applyRecord(rec)
            if (lively(rec) && !replaying) c.active = now
            chats = chats + c
            return
        }
        if (paged(i, rec)) return
        val was = chats[i].busy
        // A log being replayed or opened says when it was active with its "at" line (App.lively_in); what
        // a working agent streams is not activity.
        val quiet = replaying || id in opening
        change(i) {
            applyRecord(rec)
            if (lively(rec) && !(rec.startsWith("claude\t") && busy) && !quiet) {
                if (started == null) started = now
                active = now
            }
            stamp(now)
        }
        if (!quiet) {
            if (rec.startsWith("user\t") || rec.startsWith("queued\t")) heard(id)
            ended(chats[i])
        }
        if (was && !chats[i].busy && !quiet) finished?.invoke(chats[i])
    }

    /** The records of a chat's log as it opens ("open" .. "shown") and of its earlier turns ("page",
     *  "before" .. "paged"), as App.receive_chat takes them; false for any other. */
    private fun paged(i: Int, rec: String): Boolean {
        val id = chats[i].id
        val f = fields(rec, 2)
        val rest = f.getOrElse(1) { "" }
        when (f[0]) {
            "open" -> {
                chats = chats.toMutableList().also { it[i] = it[i].restart() }
                opening = opening + id
                replayed(id)
            }
            "earlier" -> change(i) { earlier = firstNumber(rest) }
            "list" -> {
                if (id !in opening) return false
                // The chat as a whole after its last turns: its meter and states, keeping them.
                change(i) {
                    val held = items
                    val waits = queue
                    applyRecord(rec)
                    items = held
                    queue = waits
                }
            }
            "page" -> pageIn = Chat(id, chats[i].cwd)
            "before" -> pageIn?.applyRecord(rest)
            "paged" -> {
                val before = pageIn?.items ?: emptyList()
                pageIn = null
                paging = ""
                // Messages it already held are counted again with those before them, for the echo.
                val users = before.count { it.kind == Kind.User }
                unsure = unsure.map { if (it.chat == id) it.copy(had = it.had + users) else it }
                change(i) { prepend(before, firstNumber(rest)) }
            }
            "shown" -> {
                change(i) { whole = true }
                opening = opening - id
            }
            else -> return false
        }
        return true
    }

    // What the person does

    /** Sends [text] (and the images at [images]) in chat [id], made in [cwd] when new. While a turn runs
     *  it goes at once too: the agent takes it in at its next step. */
    fun send(id: String, text: String, images: List<String> = emptyList(), cwd: String? = null, pick: String = "") {
        if (text.isEmpty() && images.isEmpty()) return
        val place = cwd ?: chat(id)?.cwd ?: path
        if (chat(id) == null) chats = chats + Chat(id, place, machine = machine.id)
        val i = index(id)
        val c = chats[i]
        if (c.blank) {
            // A new bot is made first, with its standing instructions for its notes.
            if (c.isBot) {
                val name = c.bot.trim().ifEmpty { spriteName(c.seed) }
                outbox = outbox + (records("bot\t$id\t$place", listOf(name, "${c.seed}", (botNotes[id] ?: "").trim())) + "\n")
                botNotes = botNotes - id
                // Its folders past the first, as the Mac sends them once it is made.
                if (c.folders.isNotEmpty()) outbox = outbox + (records("folders\t$id", c.places) + "\n")
            }
            if (pick.isNotEmpty()) {
                change(i) { this.pick = pick }
                outbox = outbox + (records("pick\t$id\t$place", listOf(pick)) + "\n")
            }
        }
        sent(chats[i], images.size)
        outbox = outbox + (records("send\t$id\t$place", listOf(text) + images) + "\n")
        change(i) {
            if (!busy) waiting = true
            busy = true
            since = since ?: Instant.now()
        }
        flush()
        offline?.invoke(id, text)
    }

    fun interrupt(id: String) {
        val i = index(id)
        if (i < 0 || !chats[i].busy || chats[i].stopping) return
        change(i) { stopping = true }
        trackChat(Usage.Name.TurnStop, chats[i])
        say("stop\t$id")
    }

    fun rename(id: String, name: String) {
        val t = name.trim()
        val i = index(id)
        if (i < 0 || t.isEmpty() || t == chats[i].title) return
        track(Usage.Name.ChatRename, Usage.Props(outcome = Usage.Outcome.Ok))
        // A bot's name is its "bot" record's.
        if (chats[i].isBot) {
            change(i) { bot = t }
            say(records("bot\t$id\t${chats[i].cwd}", listOf(t, "${chats[i].seed}")))
        } else {
            change(i) { this.name = fitTitle(t) }
            say(record("rename\t$id", t))
        }
    }

    fun archive(id: String) = putAway(id, true)
    fun unarchive(id: String) = putAway(id, false)

    private fun putAway(id: String, away: Boolean) {
        val i = index(id)
        if (i < 0) return
        change(i) { archived = away }
        track(if (away) Usage.Name.ChatArchive else Usage.Name.ChatUnarchive, Usage.Props(bot = chats[i].isBot))
        say((if (away) "archive\t" else "unarchive\t") + id)
    }

    /** Picks the model of a started chat: the next message sets it first. */
    fun pick(id: String, pick: String) {
        val i = index(id)
        if (i < 0 || chats[i].pick == pick) return
        change(i) { this.pick = pick }
        trackChat(Usage.Name.ModelPick, chats[i])
        say(records("pick\t$id\t${chats[i].cwd}", listOf(pick)))
    }

    /** A fresh start for bot [id] ("fresh"): its server ends its agent session, keeping the rest. */
    fun fresh(id: String) {
        chat(id)?.let { trackChat(Usage.Name.BotFresh, it) }
        say("fresh\t$id")
    }

    /** The person looked at chat [id]: an end of a turn unseen there is seen, and the server told
     *  ("read"), so every window agrees. */
    fun seen(id: String) {
        val i = index(id)
        if (i < 0 || !chats[i].unread) return
        change(i) { unread = false }
        say("read\t$id")
    }

    /** The models a chat may pick: once it has started, only its own agent's. */
    fun choices(chat: Chat?): List<Model> = if (chat == null || chat.items.isEmpty()) models else models.filter { it.agent == chat.agent }
}
