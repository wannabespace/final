import Testing
@testable import FinalKit

// The twin of server/chats/session_start_tests.blood's reading of a session's start.

@Test func startedReadsTheServersRecord() {
    let json = #"{"agent":"Claude Code","resumed":false,"prompt":"You are a coding agent.","model":"claude-opus-5-5","tools":["Bash","Read","Edit"],"reported":true,"servers":["github","linear"],"off":[],"skills":["pdf"],"commands":[],"plugins":[],"style":"","agents":["Explore"],"files":[{"path":"/Users/me/.codex/AGENTS.md","bytes":40}],"kept":["x"]}"#
    let st = Started.from(json)
    #expect(st?.agent == "Claude Code")
    #expect(st?.files == [Started.Source(path: "/Users/me/.codex/AGENTS.md", bytes: 40)])
    #expect(st?.extras == ["1 instructions file", "2 more tools", "2 MCP servers", "1 skill"])
    #expect(st?.words.1 == "and 1 instructions file, 2 more tools, 2 MCP servers, 1 skill")
}

@Test func startedOfAnotherBuildStillReads() {
    let st = Started.from(#"{"agent":"Grok","tools":["run_terminal_cmd"],"newer":1}"#)
    #expect(st?.words.0 == "Starting with Final's runtime note, Grok's own instructions, 1 tool")
    #expect(st?.extras == [])
    #expect(Started.from("not json") == nil)
}

@Test func aChatKeepsEachStart() {
    var c = Chat(id: "c", cwd: "/p")
    c.apply(record: "user\t\"hi\"")
    c.apply(record: "started\t" + #""{\"agent\":\"Codex\",\"tools\":[\"exec_command\",\"write_stdin\"]}""#)
    #expect(c.starts.count == 1)
    #expect(c.starts[0].extras == [])
}
