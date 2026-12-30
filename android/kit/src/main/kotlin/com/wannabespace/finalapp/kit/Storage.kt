package com.wannabespace.finalapp.kit

// What Final keeps on a machine and how full its disk is, the phone's own read (the Mac's sidebar/disk_space.blood
// now reads only the disk, for its warning). The phone runs the same read-only script (Script.storage) over a machine's second channel when its screen
// opens and at most every STORAGE_EVERY, and only says: it clears nothing.

private const val MB = 1_048_576L
private const val GB = 1_073_741_824L

/** How often a machine's sizes are asked again (STORAGE_EVERY), in seconds. */
const val STORAGE_EVERY = 300L

/** Past this, all that Final keeps on a machine is too large to pass over (STORAGE_MOST). */
private const val STORAGE_MOST = 10 * GB
/** The share of its disk (percent) past which anything Final keeps warns (STORAGE_SHARE). */
private const val STORAGE_SHARE = 5
/** A disk with less free than this, or less than FREE_SHARE percent of it, warns (FREE_LEAST, FREE_SHARE). */
private const val FREE_LEAST = 5 * GB
private const val FREE_SHARE = 3

/** The kinds of what Final keeps, in the order the review lists them (held_keys). */
val heldKeys = listOf("db", "backup", "chats", "bots", "images", "pictures", "logs", "agents")

/** Each kind's name as the review says it (held_name). */
fun heldName(key: String): String = when (key) {
    "all" -> "All of Final's folder"
    "db" -> "Chats"
    "backup" -> "Backups"
    "chats" -> "Markdown copies"
    "bots" -> "Agents' folders"
    "images" -> "Pasted images"
    "pictures" -> "Picture copies"
    "logs" -> "Server log"
    "agents" -> "CLIs' folders"
    else -> key
}

/** What a kind is, whether Final needs it and what frees it, in a few words (held_about). */
fun heldAbout(key: String): String = when (key) {
    "all" -> "Everything Final keeps"
    "db" -> "Every chat you have"
    "backup" -> "Copies of the chats"
    "chats" -> "The chats as text"
    "bots" -> "What agents keep"
    "images" -> "Sent in messages"
    "pictures" -> "Made again, nothing lost"
    "logs" -> "Not needed, nothing lost"
    "agents" -> "The CLIs' sessions"
    else -> ""
}

/** The size past which a kind warns (held_most). */
fun heldMost(key: String): Long = when (key) {
    "db", "agents" -> 4 * GB
    "backup" -> 8 * GB
    "chats", "bots", "images" -> 2 * GB
    "pictures" -> 512 * MB
    "logs" -> 64 * MB
    else -> STORAGE_MOST
}

/** A size as a person reads it, past a megabyte to a tenth (bytes_words, size_words): "812 bytes",
 *  "4 KB", "1.2 MB", "3.4 GB". */
fun bytesWords(b: Long): String {
    fun tenths(unit: Long, name: String): String {
        val t = (b * 10 + unit / 2) / unit
        return "${t / 10}.${t % 10} $name"
    }
    return when {
        b < 1024 -> if (b == 1L) "1 byte" else "$b bytes"
        b < MB -> "${(b + 512) / 1024} KB"
        b < GB -> tenths(MB, "MB")
        else -> tenths(GB, "GB")
    }
}

/** One kind's size on a machine (Held). */
data class Held(val key: String, val bytes: Long)

/** What a machine said: its disk's size and free room, and what Final keeps there (Disk). */
data class Disk(val total: Long = 0, val free: Long = 0, val held: List<Held> = emptyList()) {
    /** What kind [key] holds, 0 when nothing (Disk.of). */
    fun of(key: String): Long = held.firstOrNull { it.key == key }?.bytes ?: 0L

    /** Whether its free room is low (Disk.low). */
    val low: Boolean get() = total > 0 && (free < FREE_LEAST || free * 100 < total * FREE_SHARE)

    /** Whether [bytes] of kind [key] is too large: past its size, or past STORAGE_SHARE of the disk
     *  (Disk.too_large). */
    fun tooLarge(key: String, bytes: Long): Boolean = bytes >= heldMost(key) || (total > 0 && bytes * 100 >= total * STORAGE_SHARE)

    /** Whether it said anything: a machine with no Final folder (or one that did not answer) says nothing. */
    val said: Boolean get() = total > 0 || held.isNotEmpty()

    /** Whether the script ran to its end (its last line, all): what was cut off is not kept. */
    val whole: Boolean get() = held.any { it.key == "all" }

    /** What warns (overs_of, for one machine): its disk nearly full first ("free"), then all of Final's
     *  folder, then each kind in the review's order. */
    val overs: List<Held>
        get() = (if (low) listOf(Held("free", free)) else emptyList()) +
            (listOf("all") + heldKeys).map { Held(it, of(it)) }.filter { it.bytes > 0 && tooLarge(it.key, it.bytes) }

    /** The sheet's rows: each kind that holds anything, then the whole folder. */
    val rows: List<Held> get() = (heldKeys + "all").map { Held(it, of(it)) }.filter { it.bytes > 0 }
}

/** Reads what Script.storage printed, a kind's parts added up (read_disk). */
fun readDisk(out: String): Disk {
    var d = Disk()
    val sizes = LinkedHashMap<String, Long>()
    for (l in out.split('\n')) {
        val f = l.trim().split('\t')
        if (f.size == 3 && f[0] == "disk") {
            d = Disk((f[1].toLongOrNull() ?: 0L) * 1024, (f[2].toLongOrNull() ?: 0L) * 1024)
        } else if (f.size == 2) {
            val kb = f[1].toLongOrNull() ?: continue
            sizes[f[0]] = (sizes[f[0]] ?: 0L) + kb * 1024
        }
    }
    return d.copy(held = sizes.map { Held(it.key, it.value) })
}

/** What a warning says beside its machine's name, which it does not say again (App.over_words, short):
 *  "Only 2.0 GB free", "Final keeps 12.3 GB", "Backups: 9.1 GB". */
fun overShort(o: Held): String {
    val size = bytesWords(o.bytes)
    return when (o.key) {
        "free" -> "Only $size free"
        "all" -> "Final keeps $size"
        else -> "${heldName(o.key)}: $size"
    }
}

/** The machine screen's row (disk_words, turned to what Final keeps first): "Final keeps 3.2 GB · 50.0
 *  GB free"; "" until the machine has said. */
fun diskWords(d: Disk): String {
    if (!d.said) return ""
    return "Final keeps " + bytesWords(d.of("all")) + if (d.total > 0) " · " + bytesWords(d.free) + " free" else ""
}
