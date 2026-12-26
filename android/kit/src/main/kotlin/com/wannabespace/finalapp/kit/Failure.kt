package com.wannabespace.finalapp.kit

// What a failed turn or a missing folder says, as the Mac says it.

/** Whether what a turn failed with says the agent is not signed in (signed_out in app.blood). */
fun signedOut(text: String): Boolean {
    val l = text.lowercase()
    return listOf("failed to authenticate", "not logged in", "please run /login", "invalid authentication", "401 unauthorized").any { it in l }
}

/** Whether a failed turn says its agent's command is not on the machine (server/server.blood's
 *  "<agent> is not installed on this machine." record). */
fun agentMissing(text: String): Boolean = text.endsWith(" is not installed on this machine.")

/** An error item's title (failure_title in app.blood): a key its maker refused when the agent ran on
 *  an API key ending [last4] ("" for none), what a sign-in that ran out says, a missing agent by the
 *  machine's name, the item's own words else. */
fun failureTitle(it: Item, agent: Agent, machine: String, last4: String = ""): String = when {
    it.kind == Kind.Error && keyTrouble(agent, last4, it.text + " " + it.detail).isNotEmpty() -> keyTrouble(agent, last4, it.text + " " + it.detail)
    it.kind == Kind.Error && signedOut(it.detail + " " + it.text) -> "${agent.title} is signed out on $machine."
    agentMissing(it.text) -> "${agent.title} is not installed on $machine."
    else -> it.text
}

/** The folders Script.goneAll said are gone, of those it was asked about. */
fun goneOf(out: String, asked: List<String>): Set<String> =
    out.split('\n').filter { it.startsWith("gone\t") }.map { it.drop(5) }.toSet().intersect(asked.toSet())

/** Whether it works in a worktree Final made (<repo>.worktrees/<name>), which can be removed under it. */
val Chat.inWorktree: Boolean get() = WORKTREES in cwd

/** Why a turn run on an API key failed, from its words (key_why in server/secret.blood). */
enum class KeyWhy { Invalid, Credit, Rate, Disabled, Other }

fun keyWhy(text: String): KeyWhy {
    val l = text.lowercase()
    return when {
        listOf("invalid api key", "invalid x-api-key", "incorrect api key", "fix external api key", "invalid_api_key").any { it in l } -> KeyWhy.Invalid
        listOf("credit balance is too low", "insufficient_quota", "exceeded your current quota", "usagelimitexceeded").any { it in l } -> KeyWhy.Credit
        listOf("organization has been disabled", "organization is disabled").any { it in l } -> KeyWhy.Disabled
        listOf("rate limit", "rate_limit", "request rejected (429)", "too many requests").any { it in l } -> KeyWhy.Rate
        else -> KeyWhy.Other
    }
}

/** A failed turn's plain cause when its CLI ran on an API key ending [last4] ("" for none) and its
 *  words say the key was the trouble; "" otherwise (key_trouble in server/secret.blood). */
fun keyTrouble(a: Agent, last4: String, text: String): String {
    if (last4.isEmpty()) return ""
    return when (keyWhy(text)) {
        KeyWhy.Invalid -> "${a.maker} refused the API key ending $last4. Replace it in Settings."
        KeyWhy.Credit -> "The API key's account is out of credit. Add funds at ${a.maker}, or remove the key to use your sign-in."
        KeyWhy.Rate -> "The API key is rate limited. Try again in a moment."
        KeyWhy.Disabled -> "The API key's organization is disabled."
        KeyWhy.Other -> ""
    }
}

/** The last four of each CLI's API key a "keys" record says is set (read_keys in
 *  server/secret.blood), by its command: never a key, only how it stands. */
fun parseKeys(rest: String): Map<String, String> {
    val p = decodeAll(rest)
    val out = mutableMapOf<String, String>()
    var i = 0
    while (i + 2 < p.size) {
        if (p[i + 1] == "set") out[p[i]] = p[i + 2]
        i += 3
    }
    return out
}

/** Who makes the keys it takes (Agent.maker in server/secret.blood). */
val Agent.maker: String get() = when (this) { Agent.Claude -> "Anthropic"; Agent.Codex -> "OpenAI"; Agent.Antigravity -> "Google"; Agent.Grok -> "xAI" }

/** Its command, as a "keys" record names it. */
val Agent.command: String get() = when (this) { Agent.Claude -> "claude"; Agent.Codex -> "codex"; Agent.Antigravity -> "agy"; Agent.Grok -> "grok" }
