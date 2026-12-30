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

/** How a subagent's question stands (server/bots/asks.blood's AskedOf). */
enum class AskedOf { Waits, Person, Agent, Gone }

/** A question a subagent ended asking, as its agent's chat is told of it (the "asks" line): [key] is
 *  "<chat>:<place>", as the wake that tells of it names it. */
data class KidAsk(val key: String, val state: AskedOf, val said: String, val picks: List<Int>, val qs: List<Asked>) {
    val kid: String get() = askedKid(key)

    /** Who answered, as the person reads it (answered_line), with the words. */
    fun answered(agent: String): String {
        val who = when (state) {
            AskedOf.Waits -> return ""
            AskedOf.Gone -> return "Not answered"
            AskedOf.Person -> "You answered"
            AskedOf.Agent -> "${agent.ifEmpty { "The chat that started it" }} answered"
        }
        return if (said.isEmpty()) who else "$who: $said"
    }
}

/** The question an "asks" line's strings say (read_asks), null when they are not one. */
fun kidAskOf(p: List<String>): KidAsk? {
    if (p.size < 7 || (p.size - 4) % 3 != 0) return null
    val state = when (p[1]) { "waits" -> AskedOf.Waits; "person" -> AskedOf.Person; "agent" -> AskedOf.Agent; else -> AskedOf.Gone }
    return KidAsk(p[0], state, p[2], askKeys(p[3]).map { it.toIntOrNull() ?: 0 }, p.drop(4).chunked(3).map { (lead, q, cs) -> Asked(lead, q, cs.split('\n').filter { it.isNotEmpty() }) })
}

/** The chat a question's key names (asked_kid), and the keys written in [text] (ask_keys). */
fun askedKid(key: String): String = key.substringBefore(':')
fun askKeys(text: String): List<String> = text.split(' ').filter { it.isNotEmpty() }

/** Whether subagent question [a] takes an answer now: it waits, and nothing is on its way there. */
fun Project.takes(a: KidAsk): Boolean = a.state == AskedOf.Waits && chat(a.kid)?.let { !it.busy && it.hold == null } == true

/** The subagent of [c] whose question its agent was told of and left (App.kid_waiting). */
fun Project.kidWaiting(c: Chat): Chat? = c.kidAsks.firstNotNullOfOrNull { key -> chat(askedKid(key))?.takeIf { !it.archived && !it.busy && it.hold == null && it.asksAs.isNotEmpty() } }

/** What a banner says chat [c] asks: its own question, else its waiting subagent's. */
fun Project.asksNow(c: Chat): String = c.asksAs.ifEmpty { kidWaiting(c)?.let { "${it.title} asks: ${it.asksAs}" } ?: "" }
