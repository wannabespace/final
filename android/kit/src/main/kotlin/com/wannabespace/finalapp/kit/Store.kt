package com.wannabespace.finalapp.kit

import java.io.File

/** Where the app keeps small things on the device, by name; null takes one away. Android's is its
 *  preferences, a test's a map. */
interface Shelf {
    val keys: Collection<String>
    operator fun get(key: String): String?
    operator fun set(key: String, value: String?)
}

/** Where the device's ssh key waits: Android's is sealed by a key of the Android Keystore. */
interface Vault {
    /** The key's seed, or null when there is none it can read. */
    fun load(): ByteArray?
    fun save(seed: ByteArray)
}

/** The device's own ssh key, made on first use, never leaving this device: only its public half is
 *  shown, to add to a machine's authorized_keys. */
object KeyStore {
    lateinit var vault: Vault

    val key: DeviceKey by lazy { vault.load()?.let(::DeviceKey) ?: DeviceKey.make().also { vault.save(it.seed) } }

    val publicLine: String get() = key.line("final@android")
}

/** What the app keeps on the device: the machines used before, the projects opened on each, their keys
 *  as this device first trusted them, the recent model picks, and each chat's draft. */
object Kept {
    lateinit var shelf: Shelf

    /** Where pasted and picked images wait before they are sent. */
    lateinit var images: File

    /** Where what was not sent yet waits, a file a project (Unsent.kt). */
    lateinit var waiting: File

    /** Where files brought from machines are kept, a folder each (Copies.kt). */
    lateinit var copies: File

    /** One a Mac's Final gave this phone (Devices.kt) has the name it has there, the machine whose server said
     *  so ([by]), and the one it is reached [through] when only that one can; "" else. */
    data class Machine(val address: String, val provider: Provider, val projects: List<String> = emptyList(), val title: String = "", val by: String = "", val through: String = "") {
        val remote: Remote get() = Remote.of(address) ?: Remote(address)
        val name: String get() = title.ifEmpty { remote.name }
    }

    data class Draft(val text: String = "", val images: List<String> = emptyList(), val pastes: List<String> = emptyList()) {
        val isEmpty: Boolean get() = text.isEmpty() && images.isEmpty() && pastes.isEmpty()
    }

    // Lists are kept as the server's records are: JSON strings, a tab between them, a line each.
    private fun load(key: String): List<List<String>> = (shelf[key] ?: "").split('\n').map(::decodeAll)
    private fun save(key: String, lines: List<List<String>>) { shelf[key] = lines.joinToString("\n") { l -> l.joinToString("\t", transform = ::jsonString) } }

    var machines: List<Machine>
        get() {
            val given = load("given").filter { it.size == 4 }.associateBy { it[0] }
            return load("machines").filter { it.size >= 2 }.map { m -> given[m[0]].let { g -> Machine(m[0], Provider.of(m[1]), m.drop(2), g?.get(1) ?: "", g?.get(2) ?: "", g?.get(3) ?: "") } }
        }
        set(v) {
            save("given", v.filter { it.by.isNotEmpty() }.map { listOf(it.address, it.title, it.by, it.through) })
            save("machines", v.map { listOf(it.address, it.provider.key) + it.projects })
        }

    /** This phone's name, as it says who it is. */
    var deviceName: String = "Phone"
    /** The app's version, told beside it. */
    var version: String = ""

    /** A machine kept, by its name; one that is not, by its address's. */
    fun name(address: String): String = (machines.firstOrNull { it.address == address } ?: Machine(address, Provider.Ssh)).name

    /** Forgets a machine: it leaves the list and its key is trusted no more, so one set up again (a new
     *  key) is asked about once, not refused for good. */
    fun forget(address: String) {
        machines = machines.filter { it.address != address }
        shelf["host." + Machine(address, Provider.Ssh).remote.hostID] = null
    }

    /** The last four model picks, newest first. */
    var recentModels: List<String>
        get() = load("recentModels")[0]
        set(v) = save("recentModels", listOf(v.take(4)))

    var lastModel: String
        get() = shelf["lastModel"] ?: ""
        set(v) { shelf["lastModel"] = v }

    /** A model picked: the last pick, and the first of the recent ones. */
    fun use(pick: String) {
        lastModel = pick
        recentModels = listOf(pick) + (recentModels - pick)
    }

    fun draft(key: String): Draft = load("draft.$key").let { l -> if (l.size == 3) Draft(l[0].firstOrNull() ?: "", l[1], l[2]) else Draft() }

    fun setDraft(key: String, d: Draft) {
        if (d.isEmpty) shelf["draft.$key"] = null else save("draft.$key", listOf(listOf(d.text), d.images, d.pastes))
    }
}

/** Machines' keys as this device first trusted them. */
object KnownHosts : HostKeys {
    override fun known(host: String): String? = Kept.shelf["host.$host"]
    fun trust(host: String, key: String) { Kept.shelf["host.$host"] = key }
}
