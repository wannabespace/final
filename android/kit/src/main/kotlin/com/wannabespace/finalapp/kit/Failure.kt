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

/** An error item's title (failure_title in app.blood): what a sign-in that ran out says, a missing
 *  agent by the machine's name, the item's own words else. */
fun failureTitle(it: Item, agent: Agent, machine: String): String = when {
    it.kind == Kind.Error && signedOut(it.detail + " " + it.text) -> "${agent.title} is signed out on $machine."
    agentMissing(it.text) -> "${agent.title} is not installed on $machine."
    else -> it.text
}

/** The folders Script.goneAll said are gone, of those it was asked about. */
fun goneOf(out: String, asked: List<String>): Set<String> =
    out.split('\n').filter { it.startsWith("gone\t") }.map { it.drop(5) }.toSet().intersect(asked.toSet())

/** Whether it works in a worktree Final made (<repo>.worktrees/<name>), which can be removed under it. */
val Chat.inWorktree: Boolean get() = WORKTREES in cwd
