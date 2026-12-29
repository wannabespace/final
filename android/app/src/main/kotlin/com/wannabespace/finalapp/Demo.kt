package com.wannabespace.finalapp

import com.wannabespace.finalapp.kit.Chat
import com.wannabespace.finalapp.kit.Kept
import com.wannabespace.finalapp.kit.LinkState
import com.wannabespace.finalapp.kit.Machine
import com.wannabespace.finalapp.kit.Model
import com.wannabespace.finalapp.kit.Project
import com.wannabespace.finalapp.kit.ProjectAt
import com.wannabespace.finalapp.kit.Provider
import com.wannabespace.finalapp.kit.Script
import com.wannabespace.finalapp.kit.record
import com.wannabespace.finalapp.kit.records
import java.time.Instant
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** A machine with no link, seeded with chats, for trying Final without a server (a store's review,
 *  screenshots, a first look). Sending in it plays a short canned turn. */
internal object Demo {
    const val ADDRESS = "ssh://demo@final.demo"
    private const val PATH = "/home/demo/final"

    fun open() {
        val machine = AppModel.machine(ADDRESS)
        machine.canned = ::canned
        machine.projects = listOf(ProjectAt(PATH, 4))
        val key = machine.remote.at(PATH)
        if (key !in AppModel.projects) {
            val p = seeded(machine, PATH, chats())
            p.offline = { id, text -> AppModel.scope.launch { reply(p, id, text) } }
            AppModel.projects[key] = p
            // Its every-chat list: the same chats, no link.
            AppModel.everywhere[ADDRESS] = seeded(machine, "*", p.chats)
        }
        if (AppModel.kept.none { it.address == ADDRESS }) AppModel.kept = AppModel.kept + Kept.Machine(ADDRESS, Provider.Ssh, listOf(PATH))
        AppModel.go(Route.OnMachine(ADDRESS), Route.OnProject(key))
    }

    private fun seeded(machine: Machine, path: String, chats: List<Chat>) = Project(machine, path).also {
        it.models = listOf(
            Model("claude-opus-4-5", "Claude Opus 4.5", "Most capable"),
            Model("claude-sonnet-4-5", "Claude Sonnet 4.5", "Fast and capable"),
            Model("codex:gpt-5.2-codex", "GPT-5.2 Codex", "Codex", levels = listOf("low", "medium", "high")),
            Model("grok:grok-code-fast", "Grok Code Fast", "Grok"),
        )
        it.chats = chats
        it.state = LinkState.Joined
        it.ready = true
    }

    private fun claude(json: String): String = "claude\t" + json

    private fun chat(id: String, lines: List<String>, busy: Boolean = false, ago: Long): Chat {
        val c = Chat(id, PATH, machine = ADDRESS)
        for (l in lines) c.applyRecord(l)
        c.active = Instant.now().minusSeconds(ago)
        c.busy = busy
        if (busy) c.since = Instant.now().minusSeconds(74)
        return c
    }

    private fun tool(id: String, cmd: String, desc: String, out: String, err: Boolean): List<String> = listOf(
        claude("""{"type":"assistant","message":{"content":[{"type":"tool_use","id":"$id","name":"Bash","input":{"command":"$cmd","description":"$desc"}}]}}"""),
        claude("""{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"$id","content":"$out","is_error":$err}]}}"""),
    )

    private val done = claude("""{"type":"result","subtype":"success","total_cost_usd":0.42,"duration_ms":134000,"model_usage_since_last_result":{"claude-opus-4-5":{"inputTokens":1200,"cacheReadInputTokens":38000,"cacheCreationInputTokens":4000,"outputTokens":2100,"costUSD":0.42,"contextWindow":200000}}}""")

    private fun chats(): List<Chat> {
        val a = chat("demo-1", listOf(
            record("pick", "claude-opus-4-5"),
            record("user", "Why does the login test fail on CI but not locally?"),
            claude("""{"type":"system","subtype":"init","model":"claude-opus-4-5","session_id":"s1"}"""),
            claude("""{"type":"assistant","message":{"content":[{"type":"thinking","thinking":"CI runs in UTC; the test builds a date at local midnight."}]}}"""),
        ) + tool("t1", "npm test -- login", "Run the login tests", "FAIL test/login.test.ts\\n  expired session\\n    expected 401, got 200\\nexit 1", true)
          + tool("t2", "grep -rn \\\"setHours\\\" src/session.ts", "", "42:  end.setHours(24, 0, 0, 0)", false)
          + tool("t3", "TZ=UTC npm test -- login", "Run them in UTC as CI does", "FAIL expired session", true)
          + tool("t4", "npm test -- login", "", "PASS test/login.test.ts (12 tests)", false) + listOf(
            claude("""{"type":"assistant","message":{"usage":{"input_tokens":1200,"cache_read_input_tokens":38000,"cache_creation_input_tokens":4000,"output_tokens":2100},"content":[{"type":"text","text":"The session's expiry is computed at **local midnight** (`setHours(24, 0, 0, 0)` in `src/session.ts`), so on CI, which runs in UTC, a session made late in the day expires early.\n\nI changed it to `setUTCHours`:\n\n```ts\nend.setUTCHours(24, 0, 0, 0)\n```\n\n| Where | Before | After |\n|---|---|---|\n| Local (UTC+2) | pass | pass |\n| CI (UTC) | **fail** | pass |\n\nAll 12 login tests pass both ways."}]}}"""),
            done,
        ), ago = 300)
        val b = chat("demo-2", listOf(
            record("pick", "codex:gpt-5.2-codex@high"),
            record("user", "Add a dark mode toggle to the settings page"),
            claude("""{"type":"system","subtype":"init","model":"gpt-5.2-codex","session_id":"s2"}"""),
        ) + tool("t5", "ls src/settings", "", "Page.tsx\\nTheme.ts", false) + listOf(
            claude("""{"type":"assistant","message":{"content":[{"type":"text","text":"Reading the settings page and the theme store first."}]}}"""),
            claude("""{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t6","name":"Bash","input":{"command":"sed -n 1,80p src/settings/Page.tsx","description":"Read the settings page"}}]}}"""),
        ), busy = true, ago = 10)
        val c = chat("demo-3", listOf(
            record("pick", "claude-sonnet-4-5"),
            record("user", "Deploy the preview branch"),
            records("fail", listOf("Claude Code is not signed in on this machine", "Invalid API key · Please run /login")),
        ), ago = 3600)
        c.unread = false
        val d = chat("demo-4", listOf(
            record("user", "Summarise what changed in the API this week"),
            claude("""{"type":"assistant","message":{"content":[{"type":"text","text":"Three endpoints changed: `/v2/users` gained paging, `/v2/orders` lost the `legacy` field, and `/v2/auth/refresh` now rotates tokens."}]}}"""),
            done,
        ), ago = 86400L * 2)
        d.unread = true
        val e = chat("demo-5", listOf(record("user", "Tidy up the old migration scripts"), record("archive", "yes")), ago = 86400L * 9)
        e.archived = true
        // A bot, and the agents it started: the login fix, dark mode at work, a failed deploy and
        // four small ones done, so its board shows "2 earlier".
        val small = listOf("Bump the lockfile", "Write the changelog entry", "Check the API docs build", "Rename the theme tokens").mapIndexed { i, task ->
            chat("demo-k$i", listOf(record("pick", "claude-sonnet-4-5"), record("parent", "demo-bot"), record("user", task),
                claude("""{"type":"assistant","message":{"content":[{"type":"text","text":"Done: ${task.lowercase()}, nothing else touched."}]}}"""),
                claude("""{"type":"result","subtype":"success","total_cost_usd":0.02,"duration_ms":21000,"model_usage_since_last_result":{"claude-sonnet-4-5":{"inputTokens":200,"cacheReadInputTokens":9000,"cacheCreationInputTokens":0,"outputTokens":300,"costUSD":0.02,"contextWindow":200000}}}""")),
                ago = 4000L - i * 600)
        }
        for (k in listOf(a, b, c)) k.applyRecord(record("parent", "demo-bot"))
        val bot = chat("demo-bot", listOf(
            records("bot", listOf("Miso", "42")),
            record("pick", "claude-opus-4-5"),
            record("user", "Get the release ready: the CI login test, dark mode in settings, and a preview deploy."),
            claude("""{"type":"assistant","message":{"content":[{"type":"text","text":"I split it into three subagents: the login test, dark mode, and the preview deploy, plus four small chores. I'll check each as it ends."}]}}"""),
            done,
            record("wake", "Ended: Why does the login test fail on CI"),
            claude("""{"type":"assistant","message":{"content":[{"type":"text","text":"The login fix is in: expiry now uses `setUTCHours`, and all 12 tests pass in UTC. The preview deploy failed because Claude Code is signed out on that machine; it needs you to sign in there. Dark mode is still working."}]}}"""),
            done,
        ), ago = 120)
        return small + listOf(e, d, c, b, a, bot)
    }

    private fun canned(script: String): String = when (script) {
        Script.scan -> "branch\tmain\nhere\t1\t1\t1\ntop\nborn\nhead\tmain\ntree\t$PATH\tmain\t0\t\ntree\t$PATH.worktrees/dark-mode\tdark-mode\t0\t\n"
        Script.files -> "src/session.ts\nsrc/settings/Page.tsx\nsrc/settings/Theme.ts\ntest/login.test.ts\npackage.json\nREADME.md\n"
        Script.folders -> "$PATH\nsrc/\ntest/\n"
        else -> ""
    }

    /** A canned turn: the message lands, a command runs, the reply streams in. */
    private suspend fun reply(p: Project, id: String, text: String) {
        fun say(r: String) = p.receive(id + "\t" + r)
        delay(400)
        say(record("user", text))
        say(claude("""{"type":"system","subtype":"init","model":"claude-opus-4-5","session_id":"d"}"""))
        delay(600)
        say(claude("""{"type":"assistant","message":{"content":[{"type":"tool_use","id":"x1","name":"Bash","input":{"command":"git status --short","description":"See what changed"}}]}}"""))
        delay(900)
        say(claude("""{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"x1","content":" M src/session.ts","is_error":false}]}}"""))
        val words = "This is the demo: on your own machine the agent would work on this now. One file has changed, src/session.ts: its lines show beside the composer's chips."
        say(claude("""{"type":"stream_event","event":{"type":"content_block_start","content_block":{"type":"text"}}}"""))
        for (w in words.split(' ')) {
            delay(60)
            say(claude("""{"type":"stream_event","event":{"type":"content_block_delta","delta":{"text":"$w "}}}"""))
        }
        say(claude("""{"type":"assistant","message":{"content":[{"type":"text","text":"$words"}]}}"""))
        say(claude("""{"type":"result","subtype":"success","total_cost_usd":0.03,"duration_ms":3200,"model_usage_since_last_result":{"claude-opus-4-5":{"inputTokens":300,"cacheReadInputTokens":12000,"cacheCreationInputTokens":0,"outputTokens":120,"costUSD":0.03,"contextWindow":200000}}}"""))
    }
}
