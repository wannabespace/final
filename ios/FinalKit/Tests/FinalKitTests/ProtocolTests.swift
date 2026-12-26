import Testing
import Foundation
@testable import FinalKit

@Test func recordsRoundTrip() {
    let line = records("send\tios-1\t/home/x", ["hi \"there\"\n\ttab", "/img/a.png"])
    let f = fields(line, 4)
    #expect(f[0] == "send")
    #expect(f[1] == "ios-1")
    #expect(f[2] == "/home/x")
    #expect(decodeAll(f[3]) == ["hi \"there\"\n\ttab", "/img/a.png"])
}

@Test func jsonStringsDecodeEscapes() {
    #expect(decodeJSONString("\"a\\u00e9\\ud83d\\ude00b\"") == "aé😀b")
    #expect(decodeJSONString("\"broken") == nil)
    #expect(decodeAll("\"ok\"\tnot json") == [])
    #expect(jsonString("\u{1}") == "\"\\u0001\"")
}

@Test func linesSplitKeepTheTail() {
    var buf = Array("a\tb\nc\npart".utf8)
    #expect(takeLines(&buf) == ["a\tb", "c"])
    #expect(String(decoding: buf, as: UTF8.self) == "part")
}

@Test func streamJsonEvents() {
    let start = #"{"type":"stream_event","event":{"type":"content_block_start","content_block":{"type":"tool_use","id":"t1"}}}"#
    #expect(parseEvents(start) == [.toolStart(id: "t1")])
    let use = #"{"type":"assistant","parent_tool_use_id":null,"message":{"usage":{"input_tokens":10,"cache_read_input_tokens":90,"output_tokens":5},"content":[{"type":"tool_use","id":"t1","input":{"command":"ls","description":"List"}}]}}"#
    #expect(parseEvents(use) == [.context(tokens: 105), .toolUse(id: "t1", description: "List", command: "ls", at: 0)])
    let sub = #"{"type":"assistant","parent_tool_use_id":"x","message":{"content":[]}}"#
    #expect(parseEvents(sub).isEmpty)
    let result = #"{"type":"result","duration_ms":2500,"is_error":false,"total_cost_usd":0.1,"model_usage_since_last_result":{"m":{"inputTokens":100,"cacheReadInputTokens":50,"outputTokens":10,"costUSD":0.25,"contextWindow":200000}}}"#
    #expect(parseEvents(result) == [.done(cost: 0.25, ms: 2500, tokens: 160, cached: 50, window: 200000, failed: false, detail: "")])
    #expect(parseEvents("not json").isEmpty)
    let replay = #"{"type":"user","isReplay":true,"message":{"content":[{"type":"text","text":"a"},{"type":"text","text":"b"}]}}"#
    #expect(parseEvents(replay) == [.taken(count: 2)])
}

@Test func modelsRecord() {
    let rec = records("models", ["", "Default", "Opus 5.5", "", "low,high", "codex:gpt-6", "GPT-6", "", "older", ""])
    let models = parseModels(fields(rec, 2)[1])
    #expect(models.count == 2)
    #expect(models[0].levels == ["low", "high"])
    #expect(models[1].agent == .codex)
    #expect(models[1].older)
    #expect(parseAgentStates(fields(rec, 2)[1]).isEmpty)
    // A newer server ends it with how each agent's list stands, which the models ignore.
    let said = records("models", ["", "Default", "Opus 5.5", "", "", "listed missing signedout asking"])
    #expect(parseModels(fields(said, 2)[1]).count == 1)
    #expect(parseAgentStates(fields(said, 2)[1]) == ["listed", "missing", "signedout", "asking"])
}

@Test func labels() {
    #expect(modelLabel("claude-opus-5-5") == "Opus 5.5")
    #expect(modelLabel("opus@xhigh") == "Opus · Extra High")
    #expect(modelLabel("codex:gpt-6-luna") == "gpt-6-luna")
    #expect(modelLabel("") == "Default model")
    #expect(count(1234) == "1.2K")
    #expect(count(2_000_000) == "2M")
    #expect(count(2000) == "2K" && count(475_000) == "475K" && count(1_048_576) == "1M" && count(12_345) == "12.3K")
    #expect(money(0.004) == "<$0.01")
    #expect(money(1.5) == "$1.50")
    #expect(duration(134_000) == "2m 14s")
    #expect(commandLabel("cd /x && export A=1; npm test") == "npm test")
    #expect(commandLabel("python3 - <<'EOF'\nprint(1)\nprint(2)\nEOF") == "python3 script · 2 lines")
    #expect(firstClause("Make the tests pass: all of them") == "Make the tests pass")
    #expect(chatsDir("~", "/home/u/my proj") == "~/.final/chats/-home-u-my-proj")
}

@Test func termTextIsWhatATerminalShows() {
    #expect(termText("plain\ntext") == "plain\ntext")
    #expect(termText("A \u{1B}[31mred\u{1B}[0m word") == "A red word")
    #expect(termText("10%\r50%\r100%\ndone") == "100%\ndone")
    #expect(termText("Downloading\n\u{1B}[1A\u{1B}[2K\rDownloaded\nnext") == "Downloaded\nnext")
    #expect(termText("abc\u{8}\u{8}X") == "aXc")
    #expect(termText("abcdef\r\u{1B}[Kxy") == "xy")
    #expect(termText("one\ntwo\nthree\u{1B}[2F\u{1B}[Jgone") == "gone")
    #expect(termText("\u{1B}]0;a title\u{7}hi\u{1B}[?25l there\u{1B}[?25h\u{1B}(B") == "hi there")
    #expect(termText("see \u{1B}]8;;https://x.y\u{1B}\\the docs\u{1B}]8;;\u{1B}\\ now") == "see the docs now")
    #expect(termText("line\r\nnext\r\n") == "line\nnext\n")
}

@Test func toolOutputDropsNotes() {
    let (exit, text) = toolOutput("Exit code 2\nboom\nShell cwd was reset to /x\n")
    #expect(exit == 2)
    #expect(text == "boom")
}
