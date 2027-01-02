package com.wannabespace.finalapp

import android.app.Application
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.ApplicationInfo
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.wannabespace.finalapp.kit.Project
import com.wannabespace.finalapp.kit.Arrangement as Arranged
import com.wannabespace.finalapp.kit.Brief
import com.wannabespace.finalapp.kit.GivenOutcome
import com.wannabespace.finalapp.kit.Chat
import com.wannabespace.finalapp.kit.Disk
import com.wannabespace.finalapp.kit.Kept
import com.wannabespace.finalapp.kit.LinkState
import com.wannabespace.finalapp.kit.Machine
import com.wannabespace.finalapp.kit.PairLink
import com.wannabespace.finalapp.kit.Provider
import com.wannabespace.finalapp.kit.Remote
import com.wannabespace.finalapp.kit.STORAGE_EVERY
import com.wannabespace.finalapp.kit.Script
import com.wannabespace.finalapp.kit.ShownKind
import com.wannabespace.finalapp.kit.Usage
import com.wannabespace.finalapp.kit.forgetCopies
import com.wannabespace.finalapp.kit.isBot
import com.wannabespace.finalapp.kit.levelLabel
import com.wannabespace.finalapp.kit.modelLabel
import com.wannabespace.finalapp.kit.moved
import com.wannabespace.finalapp.kit.picked
import com.wannabespace.finalapp.kit.readDisk
import com.wannabespace.finalapp.kit.splitLevel
import com.wannabespace.finalapp.kit.spread
import com.wannabespace.finalapp.kit.typed
import com.wannabespace.finalapp.kit.unsent
import com.wannabespace.finalapp.kit.unsentPlaces
import kotlin.concurrent.thread
import java.io.File
import java.time.Instant
import java.util.Locale
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

/** Where the stack of screens is: a machine, a project on it, a chat in that project. */
internal sealed interface Route {
    data class OnMachine(val address: String) : Route
    data class OnProject(val address: String) : Route
    data class OnChat(val address: String, val id: String) : Route
    /** Every chat of every machine kept, each saying where it is from. */
    data object Everywhere : Route
}

/** What goes on somewhere: how many chats work (state 0), else how many ended unseen (1, or 2 when one
 *  failed), 3 when nothing does. */
internal data class News(val count: Int, val state: Int)

/** The app's state: the machines used before, the projects open on them (each with its link to that
 *  machine's server), and being away (notifications). It lives on the main thread, as long as the
 *  process: the screens', and the background check's when Android starts the app for one. */
internal object AppModel {
    lateinit var app: Application
        private set
    private val prefs: SharedPreferences get() = app.getSharedPreferences("final", Context.MODE_PRIVATE)

    var kept: List<Kept.Machine> by mutableStateOf(emptyList())
    private val machines = HashMap<String, Machine>()
    val projects = HashMap<String, Project>()

    /** Each machine kept's every chat, as rows: one link of "*" a machine, at most eight as on the Mac. */
    val everywhere = mutableStateMapOf<String, Project>()
    val path = mutableStateListOf<Route>()

    /** What a chat not yet started will be made with: its model and its place, by "<project>#<chat>". */
    val picks = mutableStateMapOf<String, String>()
    val places = mutableStateMapOf<String, String>()

    /** Whether the app is in front, so a turn ending in the chat on screen notifies nobody. */
    var active = false

    /** The first launch's set piece is playing (once per install). */
    var hello by mutableStateOf(false)

    /** A Mac's pairing code, opened from the camera. */
    var pairing: PairLink? by mutableStateOf(null)

    /** How every chat list is arranged, as the Mac keeps it (Arrangement). */
    var arranged by mutableStateOf(Arranged())
        private set

    /** Usage analytics (Usage.kt), and whether the person shares how they use Final: null until they said.
     *  Asked once, when this build can send and the first launch's set piece is over. */
    private lateinit var usage: Usage
    var sharing: Boolean? by mutableStateOf(null)
        private set
    var canShare by mutableStateOf(false)
        private set
    val asksToShare: Boolean get() = canShare && sharing == null && !hello && pairing == null

    fun share(yes: Boolean) {
        usage.share(yes, dark, still)
        sharing = usage.agreed
    }

    private val dark: Boolean get() = app.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
    private val still: Boolean get() = Settings.Global.getFloat(app.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f

    val debuggable: Boolean get() = app.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0

    /** Where events go: usage/posthog.blood's project; a debug build only to a listener on this device that its
     *  launch extras name (usagekey, usagehost), so none reaches the project. */
    fun beginUsage(extras: Intent? = null) {
        // Once: the activity asks again each time it is made.
        if (canShare || debuggable && extras?.hasExtra("usagekey") != true) return
        val key = if (debuggable) extras?.getStringExtra("usagekey") ?: "" else Posthog.KEY
        val host = if (debuggable) (extras?.getStringExtra("usagehost") ?: "").takeIf(Usage::local) ?: "" else Posthog.HOST
        val info = app.packageManager.getPackageInfo(app.packageName, 0)
        val os = Build.VERSION.RELEASE.split('.').map { it.toIntOrNull() ?: 0 }
        usage.begin(key, host, info.versionName ?: "", info.longVersionCode.toInt(), os[0] to (os.getOrNull(1) ?: 0), Locale.getDefault().language)
        canShare = usage.available
        sharing = usage.agreed
    }

    fun start(app: Application) {
        this.app = app
        kept = Kept.machines
        usage = Usage(Kept.shelf, File(app.cacheDir, "usage"))
        Usage.shared = usage
        beginUsage()
        hello = !prefs.getBoolean("seen.hello", false)
        arranged = Arranged.read(prefs.getString("arrangement", "") ?: "")
        unfolded = prefs.getStringSet("unfolded", null)?.toSet() ?: emptySet()
        Notify.start(app)
    }

    /** The bots, by id, whose subagents are open under them in the lists: none until the person opens them. */
    var unfolded by mutableStateOf(emptySet<String>())
        private set

    fun fold(bot: String) {
        unfolded = if (bot in unfolded) unfolded - bot else unfolded + bot
        prefs.edit().putStringSet("unfolded", unfolded).apply()
    }

    fun arrange(a: Arranged) {
        arranged = a
        prefs.edit().putString("arrangement", a.text).apply()
    }

    fun seenHello() {
        hello = false
        prefs.edit().putBoolean("seen.hello", true).apply()
    }

    fun machine(address: String): Machine {
        val r = Remote.of(address) ?: Remote(address)
        val key = r.machine.address
        return machines.getOrPut(key) {
            val k = kept.firstOrNull { it.address == key }
            Machine(r, k?.provider ?: if (r.bare.endsWith(".ts.net")) Provider.Tailscale else Provider.Ssh, k?.title ?: "", k?.through?.ifEmpty { null }?.let(::machine))
        }
    }

    /** The project at [address], its link started. */
    fun project(address: String): Project = projects[address] ?: run {
        val r = Remote.of(address) ?: Remote(address)
        val p = linked(Project(machine(r.machine.address), r.path, store = Kept.unsent(address)))
        projects[address] = p
        usage.projectOpen(p.machine.provider)
        remember(address)
        p
    }

    /** A project whose turns that end ring, its link started. */
    private fun linked(p: Project): Project {
        fun rings(chat: Chat) {
            if (!(active && projects.values.any { it.machine.id == p.machine.id && it.watching == chat.id })) Notify.ring(app, chat, p)
        }
        p.given = { out ->
            when (out) {
                is GivenOutcome.Added -> { kept = Kept.machines; linkEverywhere() }
                is GivenOutcome.Gone -> { path.removeAll { r -> (r is Route.OnMachine && r.address == out.address) || (r is Route.OnProject && Remote.of(r.address)?.machine?.address == out.address) || (r is Route.OnChat && Remote.of(r.address)?.machine?.address == out.address) }; forget(out.address) }
            }
        }
        p.through = { id -> (projects.values + everywhere.values).firstOrNull { it.passes(id) } }
        p.linkedTo = { at -> (everywhere.values + projects.values).firstOrNull { it.machine.id == at && it.state == LinkState.Joined }?.machine }
        p.finished = { chat ->
            // A full context's turn goes on in a new session, unless it stays as it is.
            if (chat.full) scope.launch {
                delay(5000)
                p.chats.firstOrNull { it.id == chat.id }?.let { if (it.full) rings(it) }
            } else rings(chat)
        }
        p.start()
        return p
    }

    /** Adds a machine as typed; null when it cannot be one. */
    fun add(words: String): String? {
        val r = Remote.of(typed(words.trim()).place) ?: return null
        val key = r.machine.address
        if (kept.none { it.address == key }) {
            val provider = machine(key).provider
            keep(listOf(Kept.Machine(key, provider)) + kept)
            usage.machineAdd(provider)
        }
        if (r.path.isNotEmpty()) remember(r.address)
        linkEverywhere()
        return key
    }

    private fun keep(ms: List<Kept.Machine>) {
        kept = ms
        Kept.machines = ms
    }

    /** Links each machine kept that has no link of its every chat yet (the demo's has its own). */
    fun linkEverywhere() {
        // A link keeps a Boat sandbox running, which bills: one is linked only as it is opened.
        for (m in kept.take(TIES_MAX)) if (m.remote.via != "boat" && m.address !in everywhere && m.address != Demo.ADDRESS) everywhere[m.address] = linked(Project(machine(m.address), "*"))
        // A folder with a message the last run could not send is linked too, so it goes with no one opening it.
        for (place in Kept.unsentPlaces()) {
            val r = Remote.of(place) ?: continue
            if (place !in projects && r.via != "boat" && kept.any { it.address == r.machine.address }) project(place)
        }
    }

    /** What Final keeps on each machine, as its last Script.storage said, and when each was asked: as its
     *  screen or the machine list opens, at most every STORAGE_EVERY. Only said, never cleared from here. */
    val disks = mutableStateMapOf<String, Disk>()
    private val measured = HashMap<String, Instant>()

    /** Work that goes on when the screen that asked for it goes. */
    val scope = MainScope()

    fun measure(m: Machine) {
        val at = measured[m.id]
        if (m.id == Demo.ADDRESS || (at != null && at.plusSeconds(STORAGE_EVERY).isAfter(Instant.now()))) return
        measured[m.id] = Instant.now()
        // The app's own task: a screen that goes before the walk ends does not cut it short.
        scope.launch {
            val out = runCatching { m.run(Script.storage) }.getOrNull()
            val d = readDisk(out ?: "")
            if (d.whole) disks[m.id] = d else if (out == null || d.said) measured.remove(m.id) else disks.remove(m.id)
        }
    }

    fun fileOpen(k: ShownKind, shown: Boolean) = usage.fileOpen(k, shown)

    fun forget(address: String) {
        if (address != Demo.ADDRESS) kept.firstOrNull { it.address == address }?.let { usage.machineForget(it.provider) }
        Kept.forget(address)
        kept = Kept.machines
        for (key in projects.filterValues { it.machine.id == address }.keys.toList()) projects.remove(key)?.stop()
        for (place in Kept.unsentPlaces()) if (Remote.of(place)?.machine?.address == address) Kept.unsent(place).delete()
        everywhere.remove(address)?.stop()
        machines.remove(address)?.drop()
        thread { forgetCopies(Kept.copies, address) }
    }

    fun remember(address: String) {
        val r = Remote.of(address) ?: return
        if (r.path.isEmpty() || r.path == "*") return
        val key = r.machine.address
        keep(
            if (kept.none { it.address == key }) listOf(Kept.Machine(key, Provider.Ssh, listOf(r.path))) + kept
            else kept.map { if (it.address == key) it.copy(projects = listOf(r.path) + (it.projects - r.path)) else it },
        )
    }

    /** What a pairing kept is shown, and linked. */
    fun paired() {
        val before = kept.map { it.address }
        kept = Kept.machines
        for (m in kept) if (m.address !in before) usage.machineAdd(m.provider)
        linkEverywhere()
    }

    /** What works or ended unseen among [chats] and what other folders' servers tell of ([briefs]). */
    fun news(chats: List<Chat>, briefs: List<Brief> = emptyList()): News {
        val mine = chats.filter { !it.archived && it.parent.isEmpty() }
        val working = mine.filter { it.busy }.map { it.id } + briefs.filter { it.state == "working" }.map { it.id }
        if (working.isNotEmpty()) return News(working.distinct().size, 0)
        val unseen = mine.filter { !it.busy && it.unread }
        val others = briefs.filter { it.state != "working" }
        val ended = (unseen.map { it.id } + others.map { it.id }).distinct()
        return News(ended.size, if (ended.isEmpty()) 3 else if (unseen.any { it.failed } || others.any { it.state == "failed" }) 2 else 1)
    }

    /** What a background check does: every machine kept is linked again, and once its rows are in (or
     *  [within] seconds ran out), each chat that ended unseen and has not rung yet rings. */
    suspend fun catchUp(within: Long = 25) {
        if (active) return
        linkEverywhere()
        val links = everywhere.values.filter { it.machine.id != Demo.ADDRESS }
        for (p in links) p.lookAgain()
        withTimeoutOrNull(within * 1000) { while (links.any { !it.looked }) delay(250) }
        for (p in everywhere.values.toList()) for (c in p.chats) if (c.unread && !c.archived && !c.busy) Notify.ring(app, c, p)
    }

    /** Gone away: what usage waits is sent while Android still lets it. */
    fun away() {
        active = false
        usage.back()
    }

    /** Back in front: links that gave up for a while try again at once. */
    fun resume() {
        active = true
        usage.front(dark, still)
        linkEverywhere()
        for (p in everywhere.values + projects.values) {
            if ((p.state as? LinkState.Failed)?.lasting == false) p.retry()
            // The chat on screen is looked at again.
            p.watching?.let(p::seen)
        }
    }

    /** A chat or a bot not started yet goes to folder [address], of this machine or another: what was
     *  typed for it goes along, and it opens there, on that machine's link and with its models. */
    fun move(from: Project, id: String, address: String) {
        val c = from.chat(id)
        if (c != null && !c.blank) return
        val p = project(address)
        val new = if (c != null && c.isBot) p.newBot(c.seed).also {
            p.nameBot(it, c.bot)
            from.chats = from.chats.filter { it.id != id }
        } else p.newID()
        p.moved(new)
        val was = from.address + "#" + id
        Kept.setDraft("$address#$new", Kept.draft(was))
        Kept.setDraft(was, Kept.Draft())
        places.remove(was)
        open(address, new)
    }

    /** Picks a model for chat [id] as the model list does: a started chat's own, else what it will be
     *  made with. */
    fun choose(pick: String, id: String, p: Project) {
        if (p.chat(id)?.items?.isNotEmpty() == true) p.pick(id, pick) else {
            picks[p.address + "#" + id] = pick
            p.picked(pick, id)
        }
        Kept.use(pick)
    }

    fun open(address: String, chat: String?) {
        val r = Remote.of(address) ?: return
        go(Route.OnMachine(r.machine.address), Route.OnProject(address), if (chat == null) null else Route.OnChat(address, chat))
    }

    /** Shows [routes] alone. */
    fun go(vararg routes: Route?) {
        path.clear()
        path.addAll(routes.filterNotNull())
    }

    /** Goes one screen back. */
    fun back() { if (path.isNotEmpty()) path.removeAt(path.lastIndex) }

    /** Shows [route] in the place of the screen on top. */
    fun swap(route: Route) {
        back()
        path.add(route)
    }

    /** A final:// link: a Mac's pairing code, final://demo, or final://open?address=<address>&chat=<id>. */
    fun link(uri: Uri) {
        PairLink.of(uri.toString())?.let { pairing = it; return }
        if (uri.host == "demo") return Demo.open()
        val a = uri.takeIf { it.host == "open" }?.getQueryParameter("address") ?: return
        val key = add(a) ?: return
        val r = Remote.of(typed(a).place) ?: return
        val on = r.path.isNotEmpty()
        go(Route.OnMachine(key), if (on) Route.OnProject(r.address) else null, if (on) uri.getQueryParameter("chat")?.let { Route.OnChat(r.address, it) } else null)
    }

    private const val TIES_MAX = 8
}

/** A pick as the model list names it ("GPT-6 Luna · High"), else as the pick reads. */
internal fun Project.label(pick: String): String {
    val (series, level) = splitLevel(pick)
    val m = models.firstOrNull { it.series == series } ?: return modelLabel(pick)
    return if (level.isEmpty()) m.name else m.name + " · " + levelLabel(level)
}

/** A chat's model as the list names it: its pick, else the model it ran on. */
internal fun Project.label(c: Chat): String = label(c.chosen)

private var drawn = 0uL

/** A new seed for an avatar: different every time it is asked. */
internal fun freshSeed(): ULong {
    drawn += 1uL
    return spread(System.nanoTime().toULong() xor System.currentTimeMillis().toULong() xor (drawn * 0x9e3779b97f4a7c15uL))
}
