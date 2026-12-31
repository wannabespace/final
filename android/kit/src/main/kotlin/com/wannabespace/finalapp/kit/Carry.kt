package com.wannabespace.finalapp.kit

// Final's own compaction as the phone reads it (server/chats/compaction.blood): the "cut", "wake … handover",
// "carried" and "uncut" records, and the row they are.

/** Where a compaction stands (Carry). */
enum class Carry { None, Cutting, Cut, Handing, Closing, Handed }

/** The most bytes of a hand-over a new session is given. */
private const val HANDOVER_MOST = 40000

/** Whether it begins a turn: the person's message, one the server began, or a hand-over (Item.opens). */
val Item.opens: Boolean get() = kind == Kind.User || kind == Kind.Wake || (kind == Kind.Carry && mid)

/** Whether it is a compaction: its row, or the notice of one that failed (Item.compacts). */
val Item.compacts: Boolean get() = kind == Kind.Carry || (kind == Kind.Notice && failed)

/** About how many tokens the new session was given of the old one (Item.given). */
internal val Item.given: Long get() = ((exit + if (detail.isEmpty()) minOf(text.bytes, HANDOVER_MOST) else 0) / 4).toLong()

/** What a compaction's row says (carry_words). */
val Item.carryWords: String
    get() {
        if (!done) return "Compacting…"
        val size = if (at > 0) " · ${count(at)} to about ${count(given)} tokens" else " · about ${count(given)} tokens kept"
        return (if (callID == "moved" || callID == "foreign") "New session" else "Compacted") + size + if (text.isEmpty() || detail.isNotEmpty()) " · no hand-over" else ""
    }
