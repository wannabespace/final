package com.wannabespace.finalapp.kit

// This phone as a device of the machines it is let in on (server/devices.blood): it says who it is, and
// takes the word a Mac's Final left there of a machine it let this phone in on (machines/devices.blood).

/** Who this phone is, said after hello: its key's last eight characters, as the Mac names it (phone_id), and
 * the app's version. Its build is no computer's (the last part). */
fun deviceLine(name: String, publicLine: String, version: String): String {
    val f = parts(publicLine, ' ')
    if (f.size < 2) return ""
    val id = f[1].takeLast(8).replace('+', '-').replace('/', '_')
    return "device\t" + listOf(id, "phone", safeName(name), "${f[0]} ${f[1]}", version, "").joinToString("\t", transform = ::jsonString) + "\n"
}

private val unsafe = Regex("[\\u0000-\\u001f\\u007f-\\u009f\\u2028-\\u202e\\u2066-\\u2069\\u200e\\u200f]")

/** A name another device gave, made safe to show and keep (phone_name): no control character nor one that
 *  turns text around, at most forty characters, cut between words where one ends past half of them. */
fun safeName(raw: String): String {
    val s = raw.replace(unsafe, " ").trim()
    if (s.codePointCount(0, s.length) <= 40) return s
    val end = s.offsetByCodePoints(0, 40)
    val word = s.lastIndexOf(' ', end)
    return s.substring(0, if (word >= s.offsetByCodePoints(0, 20)) word else end).trim()
}

private val hostChars = Regex("[A-Za-z0-9._@:-]{1,255}")

/** The machine another named, when it can be one (safe_place): an address with no path, of what ssh and Boat take. */
internal fun safePlace(address: String): Remote? =
    Remote.of(address)?.takeIf { it.path.isEmpty() && hostChars.matches(it.host) && it.bare.isNotEmpty() && !it.bare.startsWith("-") }

/** What came of a given line: a machine in this phone's list now, or off it. */
sealed class GivenOutcome {
    data class Added(val address: String) : GivenOutcome()
    data class Gone(val address: String) : GivenOutcome()
}

/** Takes a given line that came over this phone's own ssh to machine [by]: "add" or "gone", a name, an
 *  address, the host key it shows and whether it is reached only through that machine. A machine already
 *  kept, or whose key this phone knows otherwise, is left as it is; only who gave one takes it back. */
fun takeGiven(rec: String, by: Kept.Machine, kept: List<Kept.Machine>, known: (String) -> String?, store: PairStore): GivenOutcome? {
    val p = decodeAll(rec)
    if (p.size != 5) return null
    val r = safePlace(p[2]) ?: return null
    val had = kept.firstOrNull { it.address == r.address }
    if (p[0] == "gone") return if (had != null && had.by == by.address) GivenOutcome.Gone(r.address) else null
    if (p[0] != "add" || had != null) return null
    val name = safeName(p[1])
    if (p[4] == "through") {
        if (p[3].isNotEmpty() || by.through.isNotEmpty()) return null
        store.keep(Kept.Machine(r.address, Provider.Ssh, title = name, by = by.address, through = by.address))
        return GivenOutcome.Added(r.address)
    }
    val key = p[3].split(' ')
    if (r.via != "ssh" || key.size != 2 || key[0] != DeviceKey.TYPE || unbase64(key[1])?.size != 51) return null
    if (known(r.hostID).let { it != null && it != p[3] }) return null
    store.keep(Kept.Machine(r.address, if (r.bare.endsWith(".ts.net") || r.bare.startsWith("100.")) Provider.Tailscale else Provider.Ssh, title = name, by = by.address))
    store.trust(r.hostID, p[3])
    return GivenOutcome.Added(r.address)
}

/** What runs on the machine a kept one is reached through (final --through, cli/through.blood). */
internal fun throughCommand(address: String, command: String): String = "~/.local/bin/final --through ${quoted(address)} ${quoted(command)}"
