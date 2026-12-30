package com.wannabespace.finalapp.kit

import java.security.MessageDigest
import java.util.Base64

/** What a Mac's pairing code holds (final://pair?…, machines/phones.blood's pair_link): the pairing's id, the
 *  Mac's name, the door (the machine that shows the code: its user, host, port and host key) and the
 *  pairing key's seed, good for ten minutes and one knock. [hostKey] is the door's, as an OpenSSH line:
 *  the only one this link trusts. */
class PairLink(val id: String, val mac: String, val user: String, val host: String, val port: Int, val hostKey: String, val seed: ByteArray) {
    /** The pairing key: it can only leave this phone's key on the door, once. */
    val key: DeviceKey get() = DeviceKey(seed)

    /** The door's key as known_hosts names it. */
    val hostID: String get() = hostID(host, port)

    companion object {
        private val hexID = Regex("[0-9a-fA-F]{16}")
        private val keyHead = byteArrayOf(0, 0, 0, 11) + DeviceKey.TYPE.toByteArray()

        fun of(url: String): PairLink? {
            if (!url.startsWith("final://pair?")) return null
            val items = url.substringAfter('?').split('&').associate { it.substringBefore('=') to unescapeURL(it.substringAfter('=', "")) }
            fun q(k: String) = items[k] ?: ""
            if (q("v") != "1" || !hexID.matches(q("id")) || q("u").isEmpty() || q("h").isEmpty()) return null
            val port = q("p").toIntOrNull()?.takeIf { it in 1..65535 } ?: return null
            val raw = unbase64(q("k")) ?: return null
            if (raw.size != 51 || !raw.copyOf(keyHead.size).contentEquals(keyHead)) return null
            // base64url without padding, as the Mac writes the seed.
            val seed = runCatching { Base64.getUrlDecoder().decode(q("s")) }.getOrNull()?.takeIf { it.size == 32 } ?: return null
            return PairLink(q("id"), q("mac"), q("u"), q("h"), port, "${DeviceKey.TYPE} ${q("k")}", seed)
        }
    }
}

/** The six digits the phone and the Mac both show for a knock: SHA-256 over the phone's key blob and the
 *  pairing's id, its first four bytes as a number, "482 913". */
fun pairDigits(blob: String, id: String): String {
    val raw = unbase64(blob) ?: return ""
    val h = MessageDigest.getInstance("SHA-256").digest(raw + id.toByteArray())
    val n = h.take(4).fold(0L) { n, b -> (n shl 8) or (b.toLong() and 0xff) } % 1_000_000
    return n.toString().padStart(6, '0').chunked(3).joinToString(" ")
}

/** The knock: this phone's name and its key line, one line of at most 600 bytes. */
fun knockLine(name: String, publicLine: String): String {
    val clean = name.replace(Regex("[\t\n\r]"), " ").take(60)
    return clean + "\t" + parts(publicLine, ' ').take(2).joinToString(" ") + "\n"
}

/** A machine the Mac gave this phone: how the phone reaches it and the key it shows. */
data class Granted(val name: String, val user: String, val host: String, val port: Int, val provider: Provider, val reach: String, val hostKey: String) {
    /** Where the phone keeps it: ssh://user@host[:port]. */
    val remote: Remote get() = Remote("$user@$host" + if (port == 22) "" else ":$port")
}

private const val GRANT = "final-machines 1\t"

/** The Mac's answer (machines/phones.blood's grant_text): its name, then a machine a line. */
fun parseGrant(text: String): Pair<String, List<Granted>>? {
    val lines = parts(text, '\n')
    val head = lines.firstOrNull()?.takeIf { it.startsWith(GRANT) } ?: return null
    return head.removePrefix(GRANT) to lines.drop(1).mapNotNull { l ->
        val f = l.split('\t')
        val port = f.getOrNull(3)?.toIntOrNull()
        if (f.size < 7 || port == null || f[1].isEmpty() || f[2].isEmpty() || !f[6].startsWith("ssh-")) null
        else Granted(f[0], f[1], f[2], port, Provider.of(f[4]), f[5], f[6])
    }
}

/** How a pairing ended. */
sealed class PairOutcome {
    data class Added(val mac: String, val machines: List<String>) : PairOutcome()
    data object Denied : PairOutcome()
    data object Expired : PairOutcome()
    data object Used : PairOutcome()
    data class Failed(val why: String) : PairOutcome()

    val words: String
        get() = when (this) {
            is Added -> if (machines.isEmpty()) "The Mac gave no machine." else "Added " + machines.joinToString(", ") + "."
            Denied -> "The Mac said no."
            Expired -> "The code expired."
            Used -> "This code was used already."
            is Failed -> why
        }
}

/** Where the machines given are kept, and their keys trusted: the device's store, or a test's. */
interface PairStore {
    fun keep(machine: Kept.Machine)
    fun trust(host: String, key: String)
}

object DeviceStore : PairStore {
    override fun keep(machine: Kept.Machine) {
        if (Kept.machines.none { it.address == machine.address }) Kept.machines = listOf(machine) + Kept.machines
    }
    override fun trust(host: String, key: String) = KnownHosts.trust(host, key)
}

/** Reads what the door printed and keeps what it gave. */
fun takeAnswer(out: String, store: PairStore): PairOutcome {
    if ("final-denied" in out) return PairOutcome.Denied
    if ("final-expired" in out) return PairOutcome.Expired
    if ("final-used" in out) return PairOutcome.Used
    val at = out.indexOf(GRANT)
    val (mac, machines) = (if (at < 0) null else parseGrant(out.substring(at))) ?: return PairOutcome.Failed(lastLine(out).ifEmpty { "The Mac did not answer." })
    for (m in machines) {
        store.keep(Kept.Machine(m.remote.machine.address, m.provider))
        store.trust(m.remote.hostID, m.hostKey)
    }
    return PairOutcome.Added(mac, machines.map { it.name })
}

/** The door, reached with the pairing key: it takes the knock and answers once the Mac has. */
interface Door {
    suspend fun knock(line: String): String
}

/** The door over ssh: only the host key in the link is trusted, and the one command it runs is the knock. */
class SSHDoor(private val link: PairLink) : Door {
    override suspend fun knock(line: String): String {
        val keys = object : HostKeys {
            override fun known(host: String): String? = link.hostKey.takeIf { host == link.hostID }
        }
        val conn = SSHConnection.connect(link.host, link.port, link.user, link.key, keys)
        try {
            val ch = conn.open("final-knock")
            ch.write(line)
            return collect(ch, 1_000_000)
        } finally {
            conn.close()
        }
    }
}

/** Pairs: knocks on the door with this phone's name and key, waits for the Mac's answer and keeps it. */
suspend fun pair(link: PairLink, name: String, publicLine: String, door: Door, store: PairStore): PairOutcome = try {
    takeAnswer(door.knock(knockLine(name, publicLine)), store)
} catch (e: SSHFailure.Refused) {
    PairOutcome.Failed("The code expired, or was used already.")
} catch (e: SSHFailure) {
    PairOutcome.Failed("${link.host} cannot be reached from here (${e.message}). Turn Tailscale on, or join its network.")
}
