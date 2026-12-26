package com.wannabespace.finalapp.kit

import kotlin.test.Test

class ProtocolTests {
    @Test fun recordsRoundTrip() {
        val line = records("send\tios-1\t/home/x", listOf("hi \"there\"\n\ttab", "/img/a.png"))
        val f = fields(line, 4)
        expect(f[0] == "send")
        expect(f[1] == "ios-1")
        expect(f[2] == "/home/x")
        expect(decodeAll(f[3]) == listOf("hi \"there\"\n\ttab", "/img/a.png"))
    }

    @Test fun jsonStringsDecodeEscapes() {
        expect(decodeJSONString("\"a\\u00e9\\ud83d\\ude00b\"") == "aé😀b")
        expect(decodeJSONString("\"broken") == null)
        expect(decodeAll("\"ok\"\tnot json").isEmpty())
        expect(jsonString("\u0001") == "\"\\u0001\"")
    }

    @Test fun linesSplitKeepTheTail() {
        val buf = LineBuffer()
        expect(buf.take("a\tb\nc\npart".toByteArray()) == listOf("a\tb", "c"))
        expect(buf.tail == "part")
    }

    @Test fun streamJsonEvents() {
        val start = $$"""{"type":"stream_event","event":{"type":"content_block_start","content_block":{"type":"tool_use","id":"t1"}}}"""
        expect(parseEvents(start) == listOf(Event.ToolStart("t1")))
        val use = $$"""{"type":"assistant","parent_tool_use_id":null,"message":{"usage":{"input_tokens":10,"cache_read_input_tokens":90,"output_tokens":5},"content":[{"type":"tool_use","id":"t1","input":{"command":"ls","description":"List"}}]}}"""
        expect(parseEvents(use) == listOf(Event.Context(105), Event.ToolUse(id = "t1", description = "List", command = "ls", at = 0)))
        val sub = $$"""{"type":"assistant","parent_tool_use_id":"x","message":{"content":[]}}"""
        expect(parseEvents(sub).isEmpty())
        val result = $$"""{"type":"result","duration_ms":2500,"is_error":false,"total_cost_usd":0.1,"model_usage_since_last_result":{"m":{"inputTokens":100,"cacheReadInputTokens":50,"outputTokens":10,"costUSD":0.25,"contextWindow":200000}}}"""
        expect(parseEvents(result) == listOf(Event.Done(cost = 0.25, ms = 2500, tokens = 160, cached = 50, window = 200000, failed = false, detail = "")))
        expect(parseEvents("not json").isEmpty())
        val replay = $$"""{"type":"user","isReplay":true,"message":{"content":[{"type":"text","text":"a"},{"type":"text","text":"b"}]}}"""
        expect(parseEvents(replay) == listOf(Event.Taken(2)))
    }

    @Test fun modelsRecord() {
        val rec = records("models", listOf("", "Default", "Opus 5.5", "", "low,high", "codex:gpt-6", "GPT-6", "", "older", ""))
        val models = parseModels(fields(rec, 2)[1])
        expect(models.size == 2)
        expect(models[0].levels == listOf("low", "high"))
        expect(models[1].agent == Agent.Codex)
        expect(models[1].older)
    }

    @Test fun labels() {
        expect(modelLabel("claude-opus-5-5") == "Opus 5.5")
        expect(modelLabel("opus@xhigh") == "Opus · Extra High")
        expect(modelLabel("codex:gpt-6-luna") == "gpt-6-luna")
        expect(modelLabel("") == "Default model")
        expect(count(1234) == "1.2K")
        expect(count(2_000_000) == "2M")
        expect(count(2000) == "2K" && count(475_000) == "475K" && count(1_048_576) == "1M" && count(12_345) == "12.3K")
        expect(money(0.004) == "<\$0.01")
        expect(money(1.5) == "\$1.50")
        expect(duration(134_000) == "2m 14s")
        expect(commandLabel("cd /x && export A=1; npm test") == "npm test")
        expect(commandLabel("python3 - <<'EOF'\nprint(1)\nprint(2)\nEOF") == "python3 script · 2 lines")
        expect(firstClause("Make the tests pass: all of them") == "Make the tests pass")
        expect(chatsDir("~", "/home/u/my proj") == "~/.final/chats/-home-u-my-proj")
    }

    @Test fun termTextIsWhatATerminalShows() {
        expect(termText("plain\ntext") == "plain\ntext")
        expect(termText("A \u001B[31mred\u001B[0m word") == "A red word")
        expect(termText("10%\r50%\r100%\ndone") == "100%\ndone")
        expect(termText("Downloading\n\u001B[1A\u001B[2K\rDownloaded\nnext") == "Downloaded\nnext")
        expect(termText("abc\u0008\u0008X") == "aXc")
        expect(termText("abcdef\r\u001B[Kxy") == "xy")
        expect(termText("one\ntwo\nthree\u001B[2F\u001B[Jgone") == "gone")
        expect(termText("\u001B]0;a title\u0007hi\u001B[?25l there\u001B[?25h\u001B(B") == "hi there")
        expect(termText("see \u001B]8;;https://x.y\u001B\\the docs\u001B]8;;\u001B\\ now") == "see the docs now")
        expect(termText("line\r\nnext\r\n") == "line\nnext\n")
    }

    @Test fun toolOutputDropsNotes() {
        val (exit, text) = toolOutput("Exit code 2\nboom\nShell cwd was reset to /x\n")
        expect(exit == 2)
        expect(text == "boom")
    }
}
