package com.wannabespace.finalapp.kit

/** The agents a chat runs on. A pick's prefix names its agent ("codex:gpt-6.3"); none is Claude Code's.
 *  [login] is the agent's own sign-in, run in a terminal on the machine (server/agents/agent_kinds.blood's
 *  Agent.login); [page] its maker's on installing it (machines/cli_versions.blood); [symbol] the bitmap the Mac draws for it. */
enum class Agent(val prefix: String, val title: String, val login: String, val page: String, val symbol: String) {
    Claude("", "Claude Code", "claude auth login", "https://code.claude.com/docs/en/setup", "logo.claude"),
    Codex("codex:", "Codex", "codex login --device-auth", "https://github.com/openai/codex", "logo.openai"),
    Antigravity("agy:", "Antigravity", "agy login", "https://antigravity.google/docs/getting-started?tab=cli", "logo.antigravity"),
    Grok("grok:", "Grok", "grok login", "https://docs.x.ai/build/overview", "logo.grok");

    /** Who the composer's hint names ("Ask Claude…"). */
    val who: String get() = if (this == Claude) "Claude" else title

    /** Its command's name (Agent.command). */
    val command: String get() = login.substringBefore(' ')

    companion object {
        fun of(pick: String): Agent = entries.firstOrNull { it.prefix.isNotEmpty() && pick.startsWith(it.prefix) } ?: Claude
    }
}

/** A pick's model without its agent's prefix; "" is the agent's default. */
fun modelOf(pick: String): String = pick.drop(Agent.of(pick).prefix.length)

/** A pick's series and its reasoning level: "opus@high" is ("opus", "high"). */
fun splitLevel(pick: String): Pair<String, String> = pick.substringBefore('@') to pick.substringAfter('@', "")

internal fun upFirst(s: String): String = s.replaceFirstChar { it.uppercaseChar() }

/** A reasoning level as the list names it: "xhigh" is "Extra High". */
fun levelLabel(level: String): String = when (level) {
    "" -> "Default"
    "xhigh" -> "Extra High"
    else -> upFirst(level)
}

/** A model's name as the composer shows it: claude-opus-5-5 is Opus 5.5, opus is Opus. */
fun modelLabel(pick: String): String {
    val (m, level) = splitLevel(pick)
    val name = seriesLabel(m)
    return if (level.isEmpty()) name else "$name · ${levelLabel(level)}"
}

private fun seriesLabel(m: String): String {
    if (m.isEmpty()) return "Default model"
    if (Agent.of(m) != Agent.Claude) return modelOf(m)
    if (!m.startsWith("claude-")) return upFirst(m)
    val parts = m.drop(7).split('-')
    if (parts[0].isEmpty()) return m
    val version = parts.drop(1).filter { it.length <= 2 }
    return upFirst(parts[0]) + if (version.isEmpty()) "" else " " + version.joinToString(".")
}

/** A model the list offers (server/agents/models.blood's Model): its series (what a pick keeps), its name now,
 *  what it is for, whether it waits under "Older models", and its reasoning levels. */
data class Model(val series: String, val name: String, val about: String = "", val older: Boolean = false, val levels: List<String> = emptyList()) {
    val agent: Agent get() = Agent.of(series)
}

/** The list before any agent has told the server its own (models/models.blood's models): Claude Code's
 *  default and its three series, as the Mac's window starts with, so a new chat on a server that
 *  has not said (an agent slow to answer, or none answering) still picks one. */
val startingModels: List<Model> = listOf(
    Model("", "Default", "What Claude Code is set to use"),
    Model("opus", "Opus", "Most capable, for hard problems"),
    Model("sonnet", "Sonnet", "Fast and capable, for everyday work"),
    Model("haiku", "Haiku", "Fastest, for quick tasks"),
)

/** The models in the server's "models" record: five fields a model. */
/** How each agent's list stands on a machine ("models"' last part, read_listing), as Agent's entries go. */
fun parseAgentStates(record: String): List<String> = decodeAll(record).let { if (it.size % 5 == 1) parts(it.last(), ' ') else emptyList() }

fun parseModels(record: String): List<Model> =
    decodeAll(record).chunked(5).filter { it.size == 5 }.map { Model(it[0], it[1], it[2], it[3] == "older", parts(it[4], ',')) }
