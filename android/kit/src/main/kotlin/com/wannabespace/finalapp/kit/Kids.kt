package com.wannabespace.finalapp.kit

/** A message an agent sent a chat it started (server/bots/subagents.blood's `from_parent`), read back as
 *  `said_from` does: the agent's name ("" a chat that is none) and the words. */
fun saidFrom(text: String): Pair<String, String>? {
    val head = "[final] From "
    if (!text.startsWith(head)) return null
    val end = text.indexOf(":\n\n")
    if (end < 0) return null
    val who = text.substring(head.length, end)
    val rest = text.substring(end + 3)
    if (who == "the chat that started you") return "" to rest
    val tail = ", the agent that started you"
    if (!who.endsWith(tail) || who.length == tail.length) return null
    return who.dropLast(tail.length) to rest
}
