package com.wannabespace.finalapp.kit

/** A folder on another machine, written where a folder's path goes, as the Mac writes it
 *  (server/remote.blood): ssh://[user@]host[:port]/path; a subagent's may be through://<machine>!<host>/path, a host
 *  only that machine reaches. The phone has no folders of its own, so every
 *  project it opens is one of these. [host] is the machine as ssh takes it: [user@]host[:port]. */
data class Remote(val host: String, val path: String = "", val via: String = "ssh") {
    fun at(path: String): String = "$via://$host$path"
    val address: String get() = at(path)
    val machine: Remote get() = copy(path = "")

    /** The user before the host, "" when none is given. */
    val user: String get() = host.substringBeforeLast('@', "")

    /** The host alone, without its user and port. */
    val bare: String get() = host.substringAfterLast('@').let { if (hasPort(it)) it.substringBeforeLast(':') else it }

    val port: Int get() = if (hasPort(host)) host.substringAfterLast(':').toIntOrNull() ?: 22 else 22

    /** The name its key is trusted under, as ssh's known_hosts writes it. */
    val hostID: String get() = hostID(bare, port)

    /** The machine as the app names it: a tailnet's device without the tailnet, an OrbStack machine without its @orb. */
    val name: String get() = if (via == "through") Remote(host.substringAfter('!')).name else if (host.endsWith("@orb")) host.removeSuffix("@orb").substringAfterLast('@') else if (bare.endsWith(".ts.net")) bare.substringBefore('.') else bare

    companion object {
        /** The machine and path in [address], or null for a plain path. */
        fun of(address: String): Remote? {
            val via = listOf("ssh", "boat", "through").firstOrNull { address.startsWith("$it://") } ?: return null
            val rest = address.substringAfter("://")
            val host = rest.substringBefore('/')
            return if (host.isEmpty() || host.startsWith("-")) null else Remote(host, rest.substring(host.length), via)
        }
    }
}

internal fun hostID(host: String, port: Int): String = if (port == 22) host else "[$host]:$port"

/** Where machines come from on a phone. The Mac's providers list their machines by running a command
 *  on the Mac (tailscale status, orb list, boat list); a phone has none of those, so here a provider
 *  is what the address of a machine you name says. */
enum class Provider(val key: String, val title: String) {
    Ssh("ssh", "SSH"),
    Tailscale("tailscale", "Tailscale");

    companion object {
        fun of(key: String): Provider = if (key == Tailscale.key) Tailscale else Ssh
    }
}

fun hasPort(host: String): Boolean = digits(host.substringAfterLast(':', ""))

fun digits(s: String): Boolean = s.isNotEmpty() && s.all { it in '0'..'9' }

/** [s] as one word of a shell command. */
fun quoted(s: String): String = "'" + s.replace("'", "'\\''") + "'"

/** What is typed for a machine: its address, "" when it is none, with what of an ssh command line the
 *  phone cannot pass on. */
data class Typed(val place: String = "", val key: String = "", val jump: String = "", val opts: Boolean = false) {
    /** What to do with what an ssh command line gave that the phone does not take. */
    val hint: String
        get() {
            val r = Remote.of(place) ?: return ""
            val add = listOfNotNull("its key".takeIf { key.isNotEmpty() }, "a jump host".takeIf { jump.isNotEmpty() })
            if (add.isEmpty() && !opts) return ""
            val what = if (add.isEmpty()) "its options" else add.joinToString(" and ")
            return "This phone connects with its own key and no ssh config: ${r.name} is reached without $what."
        }
}

/** Reads what is typed for a machine (server/remote.blood's typed_of): [user@]host[:port][:/path], an
 *  address, or an ssh command line. */
fun typed(text: String): Typed {
    val words = text.trim().split(Regex("\\s+"))
    var dest = ""
    var port = ""
    var user = ""
    var key = ""
    var jump = ""
    var opts = false
    if (words[0] == "ssh") {
        var i = 1
        while (i < words.size && dest.isEmpty()) {
            val w = words[i++]
            if (!w.startsWith("-") || w.length < 2) { dest = w; continue }
            if (w[1] !in "bcDEeFIiJLlmOopQRSWw") continue
            val value = if (w.length > 2) w.drop(2) else words.getOrElse(i++) { "" }
            when (w[1]) {
                'p' -> port = value
                'l' -> user = value
                'i' -> key = value
                'J' -> jump = value
                else -> opts = true
            }
        }
    } else if (words.size == 1) dest = words[0]
    val none = Typed(key = key, jump = jump, opts = opts)
    if (dest.isEmpty()) return none
    if (user.isNotEmpty() && "@" !in dest && "://" !in dest) dest = "$user@$dest"
    val rest = dest.substringAfter(':', "")
    var at = when {
        "://" in dest -> dest
        ':' in dest -> if (rest.startsWith("/")) "ssh://${dest.substringBefore(':')}$rest" else if (digits(rest.substringBefore('/'))) "ssh://$dest" else return none
        '/' in dest -> return none
        else -> "ssh://$dest"
    }
    val r = Remote.of(at)
    if (port.isNotEmpty() && r != null && !hasPort(r.host)) at = "ssh://${r.host}:$port${r.path}"
    return if (Remote.of(at)?.via == "ssh") none.copy(place = at) else none
}

private val away = listOf("timed out", "timeout", "no route to host", "network is unreachable", "connection refused", "connection reset", "closed", "eof")

/** Why a connection to machine [name] failed, said as what to do about it. */
fun trouble(out: String, name: String): String {
    val s = out.lowercase()
    fun says(vararg any: String) = any.any { it in s }
    return when {
        // Boat's own words, through a Mac, are JSON.
        says("\"code\":\"not_found\"") -> "$name is gone from Boat."
        says("final-asleep", "machine_not_running") -> "$name is stopped: start it from the Mac."
        says("host key has changed", "identification has changed") -> "$name's host key has changed: check why before trusting it again."
        says("permission denied", "refused this phone") -> "$name refused this phone's key: add it to ~/.ssh/authorized_keys there."
        says("could not resolve", "nodename nor servname", "no address", "unknown host") -> "No machine is named $name."
        away.any { it in s } -> "$name does not answer; trying again."
        says("glibc_") -> "$name's Linux is too old for Final (it needs glibc 2.34)."
        else -> lastLine(out).let { if (it.isEmpty()) "$name did not answer." else "$name: $it" }
    }
}

/** Whether a failure will not mend by trying again: only a person can fix it. */
fun lasting(trouble: String): Boolean =
    listOf("refused this phone", "host key has changed", "is new to this phone", "No machine is named", "Final is not on", "is stopped: start it", "is gone from Boat").any { it in trouble }

fun lastLine(out: String): String = out.split('\n').map { it.trim() }.lastOrNull { it.isNotEmpty() } ?: ""

/** A folder the server has chats in, and how many. */
data class ProjectAt(val path: String, val chats: Int)

/** Why the folders could not be read, as Script.projects printed it (STORE_UNREAD in cli/commands.blood). */
fun unreadChats(out: String): String? = out.split('\n').firstOrNull { it.startsWith("final: could not read the chats here") }?.drop(7)

/** The folders the server has chats in, from what Script.projects printed: each project's folder once
 *  (a worktree's chats count for its repository), newest first. */
fun parseProjects(out: String): List<ProjectAt> =
    out.split('\n').filter { it.startsWith("cwd\t") }.groupingBy { it.drop(4).substringBefore(WORKTREES) }.eachCount().map { ProjectAt(it.key, it.value) }

/** Where a folder is, and the folders in it. */
data class Folders(val at: String, val folders: List<String>)

/** The folders Script.folders printed: where it is, then the folders in it. */
fun parseFolders(out: String): Folders? {
    val lines = out.split('\n').map { it.trim() }
    if (!lines[0].startsWith("/")) return null
    return Folders(lines[0], lines.drop(1).filter { it.length >= 2 && it.endsWith("/") }.map { it.dropLast(1) })
}

/** What is uncommitted in short, from the three numbers Script.scan prints (worktrees/places.blood's
 *  changes_note): the lines added and removed ("+128 −14", a side with none left out), else, when
 *  files changed with no line of them, how many ("1 file"); "" when clean. */
fun changesNote(files: String, plus: String, minus: String): String {
    val n = files.trim().toIntOrNull() ?: 0
    val p = plus.trim().toIntOrNull() ?: 0
    val m = minus.trim().toIntOrNull() ?: 0
    if (n == 0) return ""
    if (p + m == 0) return if (n == 1) "1 file" else "$n files"
    return if (m == 0) "+$p" else if (p == 0) "−$m" else "+$p −$m"
}

/** The branch and what is uncommitted ([changesNote]) in a folder. */
data class Scan(val branch: String = "", val changes: String = "")

/** What Script.scan's "branch" and "here" lines say; "" for each it does not say. */
fun scanChanges(out: String): Scan = out.split('\n').fold(Scan()) { s, l ->
    val f = l.split('\t')
    if (f[0] == "branch" && f.size > 1) s.copy(branch = f[1]) else if (f[0] == "here" && f.size > 3) s.copy(changes = changesNote(f[1], f[2], f[3])) else s
}

/** A worktree that Script.scan lists: its folder, its name and its branch (a short commit on none). */
data class TreeAt(val path: String, val name: String, val branch: String)

/** The worktrees of the repository at [root], from Script.scan's "tree" and "loose" lines. */
fun scanTrees(out: String, root: String): List<TreeAt> {
    val lines = out.split('\n').map { it.split('\t') }.filter { (it[0] == "tree" || it[0] == "loose") && it.size > 2 && it[1] != root }
    return lines.map { f -> TreeAt(f[1], treeName(f[1], root, lines.map { it[1] }), f[2]) }
}

/** What the worktree at [path] is called in the list of [root]'s (App.tree_name). */
fun treeName(path: String, root: String, among: List<String>): String {
    if (path.startsWith(root + WORKTREES)) return path.drop(root.length + WORKTREES.length)
    fun words(p: String) = p.split('/').filter { it.isNotEmpty() }
    val own = words(path)
    var n = 1
    for (o in among + root) if (o != path) while (n < own.size && own.takeLast(n) == words(o).takeLast(n)) n++
    return own.takeLast(n).joinToString("/")
}

/** What a screen reader hears for changesNote's [note] (changes_said): "128 lines added, 14 removed,
 *  uncommitted", "1 file uncommitted". */
fun changesSaid(note: String): String {
    fun lines(n: String) = if (n == "1") "1 line" else "$n lines"
    val words = parts(note, ' ')
    val plus = words.firstOrNull { it.startsWith("+") }?.drop(1)
    val minus = words.firstOrNull { it.startsWith("−") }?.drop(1)
    val said = listOfNotNull(plus?.let { "${lines(it)} added" }, minus?.let { if (plus == null) "${lines(it)} removed" else "$it removed" })
    return if (said.isEmpty()) "$note uncommitted" else said.joinToString(", ") + ", uncommitted"
}
