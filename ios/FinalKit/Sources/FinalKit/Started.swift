import Foundation

/// What an agent session began with: the server's `started` record (server/chats/session_start.blood's
/// `Started`), one JSON object. The phone keeps each one its chat's log holds (`Chat.starts`); it
/// draws none of it yet.
public struct Started: Codable, Equatable, Sendable {
    public struct Source: Codable, Equatable, Sendable {
        public var path = ""
        public var bytes = 0
    }
    public var agent = ""
    public var resumed = false
    public var prompt = ""
    public var model = ""
    public var tools: [String] = []
    public var reported = false
    public var servers: [String] = []
    public var off: [String] = []
    public var skills: [String] = []
    public var commands: [String] = []
    public var plugins: [String] = []
    public var style = ""
    public var agents: [String] = []
    public var files: [Source] = []
    public var kept: [String] = []

    public init() {}

    /// Every field may be missing (an older or newer server): it keeps its default.
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func get<T: Decodable>(_ k: CodingKeys, _ v: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? v }
        agent = get(.agent, ""); resumed = get(.resumed, false); prompt = get(.prompt, ""); model = get(.model, "")
        tools = get(.tools, []); reported = get(.reported, false); servers = get(.servers, []); off = get(.off, [])
        skills = get(.skills, []); commands = get(.commands, []); plugins = get(.plugins, []); style = get(.style, "")
        agents = get(.agents, []); files = get(.files, []); kept = get(.kept, [])
    }

    /// A record's facts; nil for one that does not read.
    public static func from(_ json: String) -> Started? { try? JSONDecoder().decode(Started.self, from: Data(json.utf8)) }

    /// What got in beyond Freehand's minimum, each as the start line names it (`Started.extras`).
    public var extras: [String] {
        func n(_ k: Int, _ one: String, _ many: String) -> String { k == 1 ? "1 \(one)" : "\(k) \(many)" }
        var out: [String] = []
        if !files.isEmpty { out.append(n(files.count, "instructions file", "instructions files")) }
        if reported && tools.count > 1 { out.append(n(tools.count - 1, "more tool", "more tools")) }
        if !servers.isEmpty { out.append(n(servers.count, "MCP server", "MCP servers")) }
        if !skills.isEmpty { out.append(n(skills.count, "skill", "skills")) }
        if !plugins.isEmpty { out.append(n(plugins.count, "plugin", "plugins")) }
        if !commands.isEmpty { out.append(n(commands.count, "slash command", "slash commands")) }
        if !style.isEmpty { out.append("an output style") }
        return out
    }

    /// The start line's words before its size is known (`start_words` with no measure).
    public var words: (String, String) {
        let n = reported && self.tools.count > 1 ? 1 : self.tools.count
        let tools = n == 1 ? "1 tool" : "\(n) tools"
        let head = resumed ? "Resumed this chat's context" : "Starting with Final's runtime note, \(agent)'s own instructions, \(tools)"
        return (head, extras.isEmpty ? "" : "and " + extras.joined(separator: ", "))
    }
}
