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
import kotlinx.coroutines.sync.Semaphore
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
class Machine(remote: Remote, val provider: Provider, title: String = "", private val door: Machine? = null) : Watched() {
    val remote: Remote = remote.machine
    var state: LinkState by watched<LinkState>(LinkState.Idle)

    /** The folders the server there has chats in, newest first; null until asked. */
    var projects: List<ProjectAt>? by watched<List<ProjectAt>?>(null)

    /** The worktree folders of chats there that are gone (App.folder_gone), each asked once a session,
     *  all those asked at once in one call (Script.goneAll). */
    var gone: Set<String> by watched<Set<String>>(emptySet())
        private set

    /** Files fetched at once from here ([ask] in Copies.kt): sshd opens ten channels on one connection as
     *  it ships, and the links and the other scripts take some of them. One reached through another machine takes
     *  of that one's. */
    internal val fetches: Semaphore = door?.fetches ?: Semaphore(4)

    /** Answers scripts without a link (the demo). */
    var canned: ((String) -> String)? = null

    val id: String get() = remote.address
    /** Its name; [door] is the machine it is reached through (final --through), for one only that machine reaches. */
    val name: String = title.ifEmpty { remote.name }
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
            val out = run(Script.projects)
            unreadChats(out)?.let { throw SSHFailure.Other(it) }
            projects = parseProjects(out)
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
        val out = run(Script.folders, listOf(path) + projects.orEmpty().map { it.path })
        return parseFolders(out) ?: throw SSHFailure.Other(lastLine(out))
    }

    /** Runs [command] there, its output as it comes. */
    suspend fun open(command: String): Exec = door?.open(throughCommand(remote.address, command)) ?: connection().open(command)

    fun drop() {
        conn?.close()
        conn = null
    }
}

/** Where a message stands in its chat's log: how many turns the person began up to it, and how many
 *  messages were queued in that turn up to it (Spot in server/chats/unsure_messages.blood). */
data class Spot(val turn: Int = 0, val n: Int = 0) : Comparable<Spot> {
    fun next(mid: Boolean) = if (mid) copy(n = n + 1) else Spot(turn + 1)
    override fun compareTo(other: Spot) = compareValuesBy(this, other, { it.turn }, { it.n })
}

/** A "send" line handed to the server and not yet echoed back: the lines just before it that say what
 *  its chat is, where its chat's last message stood then, and whether its link was lost since, so only
 *  the chat's log says if it arrived (Unsure in server/chats/unsure_messages.blood). One not [given] was not
 *  handed over: it waits in the outbox (Unsent.kt). */
internal data class Unsure(val chat: String, val line: String, val setup: List<String> = emptyList(), val after: Spot = Spot(), val doubt: Boolean = false, val given: Boolean = true) {
    /** Whether [text], as the log has a message, is the one it sent (a fork's first is led by the server's words). */
    fun sent(text: String): Boolean {
        val words = decodeAll(fields(line.removeSuffix("\n"), 4).getOrElse(3) { "" }).firstOrNull() ?: ""
        return text == words || text.endsWith("\n\n" + words)
    }
}

/** A chat of another folder on the machine, as its server tells of it (brief in server/server.blood):
 *  its id, folder, title, state ("working", "unseen", "failed", "idle") when it was last active
 *  (wall nanoseconds) and its project's folder. */
data class Brief(val id: String, val cwd: String, val title: String, val state: String, val active: Double, val home: String) {
    /** Whether it is in folder [path] or one of its worktrees. */
    fun within(path: String): Boolean = cwd == path || home == path

    companion object {
        fun of(p: List<String>): Brief? = if (p.size < 6) null else Brief(p[0], p[1], p[2], p[3], p[4].toDoubleOrNull() ?: 0.0, p[5])
    }
}

/** The number of the server's lines and records this app speaks (LINES in server/serve.blood). */
const val SERVER_LINES = 8

/** What to say when [answer], a server's to "build", is one of other lines than this app's, "" when it
 *  is not (other_final): which of the two has to be updated. */
internal fun otherFinal(answer: String, machine: String): String {
    val theirs = fields(answer, 3).getOrNull(2)?.toIntOrNull() ?: 0
    return if (theirs == SERVER_LINES) "" else if (theirs > SERVER_LINES) "Update Final on this phone." else "Update Final on $machine."
}

/** One project on a machine as a window sees it (window/app.blood's App): its server's chats, kept by a
 *  final --attach link that is made again whenever it drops. [path] is the folder on the machine, [store] the file
 *  what was not sent yet is kept in, none for a link nothing is sent on (Unsent.kt). */
class Project(val machine: Machine, val path: String, private val scope: CoroutineScope = MainScope(), internal val store: File? = null) : Watched() {
    var chats: List<Chat> by watched<List<Chat>>(emptyList())

    /** What the machine's server listed, else what the Mac starts with (startingModels). */
    var models: List<Model> by watched<List<Model>>(startingModels)
    /** The chat and the message asked back into the draft, till its server gives it; called with them then. */
    private var taking: Pair<String, String>? = null
    var gaveBack: ((String, Item) -> Unit)? = null
    /** Called as a machine a Mac gave this phone came into its list, or is to go from it. */
    var given: ((GivenOutcome) -> Unit)? = null
    /** This phone's link to another machine whose server started a chat on this one, and keeps a copy of it. */
    var through: ((String) -> Project?)? = null
    /** This phone's own way to the machine at an address, while it is linked there. */
    var linkedTo: ((String) -> Machine?)? = null
    /** The machines only this one's server is known to reach, by their addresses ([holder]). */
    internal val beyond = HashMap<String, Machine>()
    private var link: LinkState by watched<LinkState>(LinkState.Idle)
    var state: LinkState
        get() = link
        set(v) { link = v; showUnsent() }

    /** Whether the server has replayed its chats since the link was made. */
    var ready: Boolean by watched<Boolean>(false)

    /** The chat on screen, which is looked at while the app is in front ([seen]). */
    var watching: String? by watched<String?>(null)

    /** Whether the server said the rows it sent on this link are whole ("whole"). */
    var found: Boolean by watched<Boolean>(false)
        private set

    /** What works or ended unseen in the machine's other folders, as its server tells it. */
    var elsewhere: List<Brief> by watched<List<Brief>>(emptyList())
        private set

    /** What the server's start did to its store ("store"), shown till the person closes it. */
    var note: String by watched<String>("")
    /** What the machine's server says of each CLI's limits there ("limits" lines, asked with "limits"). */
    var limits: List<Limits> by watched<List<Limits>>(emptyList())
        internal set

    /** The CLIs' sign-ins there ("accounts"), and how each agent's list stands (parseAgentStates). */
    var accounts: List<Account> by watched<List<Account>>(emptyList())
        internal set
    /** The sign-in picked here last for new chats of a CLI (last_accounts). */
    internal var picked: Map<Agent, String> by watched<Map<Agent, String>>(emptyMap())
    var agentStates: List<String> by watched<List<String>>(emptyList())
        private set

    /** The last four of each CLI's API key on this machine, by its command ("keys"): never a key. */
    var keys: Map<String, String> by watched<Map<String, String>>(emptyMap())
        private set

    /** What the server found for the search [hitsFor] in transcripts this device does not hold
     *  ("found"): the chats' ids. */
    private var hitsFor: String by watched<String>("")
    private var hits: List<String> by watched<List<String>>(emptyList())

    /** The line each was found in, for the search [linesFor] ("lines"). */
    private var linesFor = ""
    private var hitLines: Map<String, String> by watched<Map<String, String>>(emptyMap())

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
    internal var unsure: List<Unsure> = emptyList()
    /** What of both is kept in [store]. */
    internal var kept: List<Unsure> = emptyList()
    /** The new chats whose worktree is being made, and why that of one could not be ([newTree]). */
    var making: Set<String> by watched<Set<String>>(emptySet())
        internal set
    var unmade: Map<String, String> by watched<Map<String, String>>(emptyMap())
    internal var replaying = false
        private set
    internal var channel: Exec? = null
    internal var loop: Running? = null
    internal var fails = 0
    private var kick: CompletableDeferred<Unit>? = null
    private val seed = System.currentTimeMillis().toString()
    private var made = 0

    init { takeUnsent() }

    val id: String get() = machine.id + path
    val address: String get() = machine.remote.at(path)
    val name: String get() = folderName(path)

    private fun index(id: String): Int = chats.indexOfFirst { it.id == id }

    /** Changes a copy of chat [i] and puts it in its place: what a screen holds is never changed. */
    internal inline fun change(i: Int, f: Chat.() -> Unit) {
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
            working > 0 && kidWaiting(b) == null -> BotState.Waiting
            needsYou(b) -> BotState.NeedsYou
            else -> BotState.Idle
        }
        return st to working
    }

    /** Whether chat [c] waits on the person, for bots and chats alike (App.needs_you in bots/bots.blood): nothing it
     *  started still works, and it asks the person something (asksAs) until it is answered, seen or not, or it is a bot
     *  (which reports back) that ended unseen. A subagent it was told of that still asks waits on the person here,
     *  whatever else works, and never in the subagent's own chat too. */
    fun needsYou(c: Chat): Boolean {
        if (c.busy || c.unsent.isNotEmpty() || c.hold != null || chats.any { it.id == c.parent && it.isBot }) return false
        if (kidWaiting(c) != null) return true
        if (kids(c.id).any { it.busy || it.unsent.isNotEmpty() }) return false
        return c.asksAs.isNotEmpty() || c.unread && c.isBot
    }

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

    /** Asks for its rows anew on a new connection: one that was joined may have died with the app away, and says
     *  nothing of what ended since. [looked] says when it is over. */
    fun lookAgain() {
        found = false
        if (state != LinkState.Joined) return retry()
        channel?.close()
        machine.drop()
    }

    /** Whether its rows came since [lookAgain], or it could not be reached. */
    val looked: Boolean get() = state is LinkState.NewHost || found || fails > 0

    private suspend fun pause(seconds: Long) {
        val k = CompletableDeferred<Unit>()
        kick = k
        withTimeoutOrNull(seconds * 1000) { k.await() }
        kick = null
    }

    /** What the machine's server knows this link by, however often it is made: the one before it is over then, and
     *  nothing that still comes by it counts (`link` in server/server.blood). */
    private val word = java.util.UUID.randomUUID().toString()

    private suspend fun run() {
        while (true) {
            var joined = false
            var said = StringBuilder()
            var plain = false
            try {
                if (state !is LinkState.Failed) state = LinkState.Connecting("Connecting to ${machine.name}…")
                val ch = machine.open("bash -ls")
                channel = ch
                try {
                    ch.write(Script.attach)
                    val buf = LineBuffer()
                    read@ for (b in ch.output) for (l in buf.take(b)) {
                        if (joined) {
                            if (l == "whole") settle() else receive(l)
                        } else if (l == Script.ATTACHED) {
                            // Its build first, whose answer says whether the two speak the same lines.
                            ch.write("link\t$word\nbuild\t0\nstore\nkeys\nlimits\naccounts\nhello\t$path\n")
                            // Who this phone is, by the link of the machine's every chat alone.
                            if (path == "*") ch.write(deviceLine(Kept.deviceName, KeyStore.publicLine, Kept.version))
                        } else if (l.startsWith("build\t")) {
                            said = StringBuilder(otherFinal(l, machine.name))
                            if (said.isNotEmpty()) { plain = true; break@read }
                            joined = true
                            fails = 0
                            state = LinkState.Joined
                            rejoin()
                            flush()
                        } else if (l.startsWith(Script.NEED)) {
                            plain = true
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
            val why = if (plain) out else trouble(out.ifEmpty { "connection closed" }, machine.name)
            fails += 1
            state = LinkState.Failed(why, lasting(why))
            pause(if (lasting(why)) 3600 else minOf(60L, 5L shl (minOf(fails, 5) - 1)))
        }
    }

    /** Hands [line] to the server, now or once it is joined. */
    internal fun say(line: String) {
        outbox = outbox + (line + "\n")
        flush()
    }

    /** Says of chat [id] what its agent's server can do too: to that one, and true, while this machine is out of reach
     *  and that one is not (App.line_machine). Never a message: only this server's log says whether one arrived. */
    private fun sayThrough(line: String, id: String): Boolean {
        val p = if (state == LinkState.Joined) null else through?.invoke(id)
        (p ?: this).say(line)
        return p != null
    }

    /** Whether this link's server started chat [id] on another machine, and is in reach. */
    fun passes(id: String): Boolean = state == LinkState.Joined && chat(id)?.far == true

    /** Writes what waits for the server, once it is joined. */
    internal fun flush() {
        // The demo has no server: what is sent is taken at once ([offline]), and nothing waits for a link.
        if (offline != null) outbox = emptyList()
        val ch = channel
        if (state != LinkState.Joined || ch == null || outbox.isEmpty()) return keepUnsent()
        // A message, with what its chat is sent after it, waits while an earlier one is in doubt or the
        // chat's log is not in, which says where it stands (App.hand_over_to).
        val held = unsure.filter { it.doubt }.map { it.chat }.toMutableSet()
        val keep = mutableListOf<String>()
        val out = mutableListOf<String>()
        for (line in outbox) {
            val f = fields(line.removeSuffix("\n"), 3)
            val id = f.getOrElse(1) { "" }
            if (f[0] == "send" && id !in held && (replaying || chat(id)?.whole == false)) {
                held += id
                // What says what its chat is waits with it.
                keep += takeSetup(out, id)
                if (!replaying && wantsLog(id)) out += "open\t$id\n"
            }
            if (id in held && f[0] != "open" && f[0] != "page") keep += line else out += line
        }
        outbox = keep
        for ((i, line) in out.withIndex()) if (line.startsWith("send\t")) {
            val id = fields(line, 3)[1]
            unsure = unsure + Unsure(id, line, setup(out, i), chat(id)?.spot ?: Spot())
        }
        // Noted as handed over before it is: the app may end at any line.
        keepUnsent()
        for (line in out) {
            if (line.startsWith("send\t")) {
                // The images it names go first, for a server that cannot read this device's files.
                for (path in decodeAll(fields(line.removeSuffix("\n"), 4)[3]).drop(1)) {
                    val data = runCatching { File(path).readBytes() }.getOrNull() ?: continue
                    ch.write("image\t${folderName(path)}\t${Base64.getEncoder().encodeToString(data)}\n")
                }
            }
            ch.write(line)
        }
    }

    /** Starts over on a new link, which replays every chat: what was not sent yet is kept. */
    internal fun rejoin() {
        unsure = unsure.map { it.copy(doubt = true) }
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

    /** Whether chat [id]'s log is to be asked for: not when it is on its way (App.want_log). */
    private fun wantsLog(id: String): Boolean {
        if (askedOpen == id || id in opening) return false
        opening = opening + id
        return true
    }

    /** Chat [id]'s messages in doubt that its log does not have past where they were sent go again,
     *  first (settle_doubts). */
    private fun sendAgain(id: String) {
        val spots = chat(id)?.spots ?: emptyList()
        val again = mutableListOf<String>()
        var from = Spot()
        for (u in unsure.filter { it.chat == id && it.doubt }) {
            val s = spots.firstOrNull { it.first > maxOf(from, u.after) && u.sent(it.second) }
            if (s != null) from = s.first else again += u.setup + u.line
        }
        unsure = unsure.filterNot { it.chat == id && it.doubt }
        outbox = again + outbox
    }

    /** The chats with a message still on its way. */
    private val waiting: Set<String> get() = (unsure.map { it.chat } + outbox.filter { it.startsWith("send\t") }.map { fields(it, 3)[1] }).toSet()

    /** The server has replayed its chats: a message it shows no sign of getting goes again, once its
     *  chat's log is in to say so ("shown"). */
    internal fun settle() {
        replaying = false
        ready = true
        found = true
        ask()
        startPending()
        for (id in unsure.filter { it.doubt }.map { it.chat }.toSet()) {
            if (chat(id)?.whole == false) { if (wantsLog(id)) outbox = outbox + "open\t$id\n" } else sendAgain(id)
        }
        flush()
        caughtUp(waiting)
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
        return if (c.whole && c.earlier == 0) c.says(Wanted(f)) else hitsFor == f && c.id in hits
    }

    /** The line chat [c] was found in, for its row to show in place of its second line, when [find] finds
     *  it by what was said in it and not by its title (App.found_in); "" otherwise. */
    fun foundIn(c: Chat, find: String): String {
        val f = find.trim()
        if (f.isEmpty() || containsFolded(c.title, f)) return ""
        return if (c.whole && c.earlier == 0) c.said(Wanted(f)) else if (linesFor == f) hitLines[c.id] ?: "" else ""
    }

    /** Whether chats the search [find] asks for may still come (App.still_finding): the list is not in, or the
     *  server has not answered for those this device does not hold whole. A link that failed brings none. */
    fun looking(find: String): Boolean =
        state !is LinkState.Failed && (!ready || hitsFor != find.trim() && chats.any { !it.whole || it.earlier > 0 })

    /** The search typed: the server is asked what its transcripts hold ("find") when some chat here is
     *  not held whole. */
    fun search(find: String) {
        val f = find.trim()
        if (f == askedFind) return
        askedFind = f
        if (f.isNotEmpty() && chats.any { !it.whole || it.earlier > 0 }) {
            say(record("find", f))
        }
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
            id == "models" -> {
                parseModels(rec).let { if (it.isNotEmpty()) models = it }
                agentStates = parseAgentStates(rec)
            }
            id == "accounts" -> accounts = Account.list(decodeAll(rec))
            id == "given" -> {
                val p = decodeAll(rec)
                val all = Kept.machines
                if (p.size == 5) say("took\t${jsonString(p[0])}\t${jsonString(p[2])}")
                all.firstOrNull { it.address == machine.id }?.let { by -> takeGiven(rec, by, all, KnownHosts::known, DeviceStore) }?.let { given?.invoke(it) }
            }
            id == "store" -> note = decodeAll(rec).firstOrNull() ?: note
            id == "keys" -> keys = parseKeys(rec)
            // What the machine's server says of a CLI's limits there, in place of what it said before.
            id == "limits" -> Limits.of(decodeAll(rec))?.let { l -> limits = limits.filter { it.agent != l.agent || it.via != l.via } + l }
            // The server's answer to an edit: "<id>\tscheduled", or "<id>\trefused\t<why>".
            rec == "scheduled" -> refused = refused - id
            rec.startsWith("refused\t") -> refused = refused + (id to (decodeAll(rec.drop(8)).firstOrNull() ?: ""))
            id == "lines" -> decodeAll(rec).let {
                if (it.isNotEmpty()) {
                    linesFor = it[0]
                    hitLines = it.drop(1).chunked(2).filter { p -> p.size == 2 }.associate { p -> p[0] to p[1] }
                }
            }
            id == "found" -> decodeAll(rec).let {
                if (it.isNotEmpty()) {
                    hitsFor = it[0]
                    hits = it.drop(1)
                }
            }
            // A chat of another folder.
            id == "brief" -> {
                val b = Brief.of(decodeAll(rec)) ?: return
                elsewhere = elsewhere.filter { it.id != b.id } + if (b.state == "idle") emptyList() else listOf(b)
            }
            else -> receive(id, rec)
        }
    }

    private fun receive(id: String, rec: String) {
        // A message's echo (take_echo): the oldest it repeats got there, those after it stand past it.
        val mid = rec.startsWith("queued\t")
        if (!replaying && id !in opening && (mid || rec.startsWith("user\t"))) {
            val text = decodeAll(fields(rec, 2)[1]).firstOrNull()
            val k = if (text == null) -1 else unsure.indexOfFirst { it.chat == id && !it.doubt && it.sent(text) }
            val at = (chat(id)?.spot ?: Spot()).next(mid)
            unsure = unsure.filterIndexed { j, _ -> j != k }.map { if (it.chat == id && !it.doubt) it.copy(after = at) else it }
            if (kept.isNotEmpty()) keepUnsent()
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
        val gone = chats[i].gone.size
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
        val back = chats[i].gone.lastOrNull()
        if (chats[i].gone.size > gone && back != null && taking == id to back.text) {
            taking = null
            gaveBack?.invoke(id, back)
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
            "earlier" -> change(i) { beginsAt(firstNumber(rest)) }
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
                change(i) { prepend(before, firstNumber(rest)) }
            }
            "shown" -> {
                change(i) { whole = true }
                opening = opening - id
                if (unsure.any { it.chat == id && it.doubt }) {
                    sendAgain(id)
                    caughtUp(waiting)
                }
                flush()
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
        // Its server says its project once it has it; till then it is of the folder it was picked in.
        if (chat(id) == null) chats = chats + Chat(id, place, repo = if (place == path || place.startsWith(path + WORKTREES)) "" else path, machine = machine.id)
        val i = index(id)
        val c = chats[i]
        if (c.blank) {
            // A new bot is made first.
            if (c.isBot) {
                val name = c.bot.trim().ifEmpty { spriteName(c.seed) }
                outbox = outbox + (records("bot\t$id\t$place", listOf(name, "${c.seed}")) + "\n")
                // Its folders past the first, as the Mac sends them once it is made.
                if (c.folders.isNotEmpty()) outbox = outbox + (records("folders\t$id", c.places) + "\n")
            }
            if (pick.isNotEmpty()) {
                change(i) { this.pick = pick }
                outbox = outbox + (records("pick\t$id\t$place", listOf(pick)) + "\n")
            }
            val who = nextAccount(chats[i].agent)
            if (who.isNotEmpty()) {
                change(i) { account = who }
                outbox = outbox + (records("account\t$id\t$place", listOf(who)) + "\n")
            }
        }
        sent(chats[i], images.size)
        outbox = outbox + (records("send\t$id\t$place", listOf(text) + images) + "\n")
        // With no link it has not gone, and nothing works on it: it shows as not sent ([showUnsent]).
        if (state == LinkState.Joined) change(i) {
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
        val said = "Not reached: it may still work on ${machine.name}."
        if (sayThrough("stop\t$id", id)) change(i) { fail(said, "") }
    }

    /** Whether chat [id] can go on with the turn the person stopped (App.can_resume). */
    fun canResume(id: String): Boolean {
        val c = chat(id) ?: return false
        return state == LinkState.Joined && c.paused > 0 && c.cwd !in machine.gone
    }

    /** Continue: its server goes on with that turn. Not within half a second of its end: that tap was Stop's,
     *  which stood in the same place. */
    fun resume(id: String) {
        val c = chat(id) ?: return
        if (!canResume(id) || c.rested?.let { it.plusMillis(500).isAfter(Instant.now()) } == true) return
        trackChat(Usage.Name.TurnContinue, c)
        say("resume\t$id")
    }

    /** After a turn that failed (App.retry): one the server's end cut or whose agent was missing goes on, a message its agent may not
     *  have read is that one, and else the last is sent again. */
    fun again(id: String) {
        val c = chat(id) ?: return
        if (c.busy || c.unsent.isNotEmpty()) return
        if (c.items.lastOrNull()?.let { it.stop == Stop.Cut.word || it.kind == Kind.Error && agentMissing(it.text) } == true) return say("resume\t$id")
        val k = c.queue.indexOfFirst { it.lot == Lot.Doubt }
        if (k >= 0) return interrupt(id, k)
        c.lastSent?.let { send(id, it.text, it.images) }
    }

    /** Whether queued message [k] of chat [id] is still Final's to put in at once or give back (App.can_unqueue). */
    fun canUnqueue(id: String, k: Int): Boolean =
        state == LinkState.Joined && chat(id)?.queue?.getOrNull(k)?.let { it.lot != Lot.Given } == true

    /** Interrupt beside queued message [k]: it is read now, the running step stopped for it, and the others wait
     *  on. */
    fun interrupt(id: String, k: Int) {
        val c = chat(id) ?: return
        if (!canUnqueue(id, k) || c.queue[k].now) return
        trackChat(Usage.Name.QueueInterrupt, c)
        say(records("now\t$id\t$k", listOf(c.queue[k].text)))
    }

    /** Takes queued message [k] back, into the draft with [edit], else for good. */
    fun unqueue(id: String, k: Int, edit: Boolean) {
        val c = chat(id) ?: return
        if (!canUnqueue(id, k)) return
        trackChat(if (edit) Usage.Name.QueueEdit else Usage.Name.QueueRemove, c)
        taking = if (edit) id to c.queue[k].text else null
        say(records("unqueue\t$id\t$k", listOf(c.queue[k].text)))
    }

    /** Whether chat [id] can be compacted now, because the person asks (App.can_compact). */
    fun canCompact(id: String): Boolean {
        val c = chat(id) ?: return false
        return !c.busy && !c.archived && c.hold == null && c.meter.context > 0
    }

    /** Compact Now: the server asks the model for a hand-over and begins a new session with it. */
    fun compact(id: String) { if (canCompact(id)) say("compact\t$id") }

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
            sayThrough(record("rename\t$id", t), id)
        }
    }

    fun archive(id: String) = putAway(id, true)
    fun unarchive(id: String) = putAway(id, false)

    private fun putAway(id: String, away: Boolean) {
        val i = index(id)
        if (i < 0) return
        change(i) { archived = away }
        track(if (away) Usage.Name.ChatArchive else Usage.Name.ChatUnarchive, Usage.Props(bot = chats[i].isBot))
        sayThrough((if (away) "archive\t" else "unarchive\t") + id, id)
    }

    /** Picks the model of a started chat: the next message sets it first. Another agent's is a bot's
     *  next turn's (App.set_pick). */
    fun pick(id: String, pick: String) {
        val i = index(id)
        if (i < 0 || chats[i].next.ifEmpty { chats[i].pick } == pick) return
        val c = chats[i]
        change(i) { if (Agent.of(pick) != agent) next = pick else { next = ""; this.pick = pick } }
        trackChat(Usage.Name.ModelPick, c.copy(pick = pick))
        say(records("pick\t$id\t${chats[i].cwd}", listOf(pick)))
    }

    /** The person looked at chat [id]: an end of a turn unseen there is seen, and the server told
     *  ("read"), so every window agrees. */
    fun seen(id: String) {
        val i = index(id)
        if (i < 0 || !chats[i].unread) return
        change(i) { unread = false }
        sayThrough("read\t$id", id)
    }

    /** The models a chat may pick: once it has started, only its own agent's, but a bot any. */
    fun choices(chat: Chat?): List<Model> = if (chat == null || chat.isBot || chat.items.isEmpty()) models else models.filter { it.agent == chat.agent }
}
