import Testing
import Foundation
@testable import FinalKit

private struct TrustAll: HostKeys { func known(_ host: String) -> String? { nil } }
private struct Trust: HostKeys { let key: String; func known(_ host: String) -> String? { key } }

/// A real machine, only when FINAL_LIVE_KEY names an OpenSSH key file and FINAL_LIVE_HOST an
/// address (`ssh://user@host:port/path`) whose server it may join.
@Test(.enabled(if: ProcessInfo.processInfo.environment["FINAL_LIVE_KEY"] != nil))
func joinsARealServer() async throws {
    let env = ProcessInfo.processInfo.environment
    let pem = try String(contentsOfFile: env["FINAL_LIVE_KEY"]!, encoding: .utf8)
    let key = try #require(DeviceKey.fromOpenSSH(pem))
    let r = try #require(Remote(address: env["FINAL_LIVE_HOST"]!))
    // The first connect learns the machine's key; the second trusts it.
    var hostKey = ""
    do { _ = try await SSHConnection.connect(host: r.bare, port: r.port, user: r.user, key: key, keys: TrustAll()) } catch let SSHFailure.newHost(_, k) { hostKey = k } catch { print("live first: \(type(of: error)) \(error)") }
    #expect(!hostKey.isEmpty)
    let conn = try await SSHConnection.connect(host: r.bare, port: r.port, user: r.user, key: key, keys: Trust(key: hostKey))
    let uname = try await conn.run(Script.command("uname -sm"))
    #expect(Script.output(uname)?.isEmpty == false)
    let ch = try await conn.open("bash -ls")
    ch.write(Script.attach)
    var buf: [UInt8] = []
    var joined = false
    var lines: [String] = []
    loop: for await o in ch.output {
        guard case let .bytes(b) = o else { break }
        buf += b
        for l in takeLines(&buf) {
            if !joined, l == Script.attached { joined = true; ch.write("hello\t\(r.path)\nbuild\t0\n"); continue }
            if joined { lines.append(l) }
            if l.hasPrefix("build\t") { break loop }
        }
    }
    ch.close()
    conn.close()
    #expect(joined)
    #expect(lines.contains { $0.hasPrefix("models\t") })
    var chats: [String: Chat] = [:]
    for l in lines {
        let f = fields(l, 2)
        guard f.count == 2, f[0] != "models", f[0] != "build" else { continue }
        chats[f[0], default: Chat(id: f[0], cwd: r.path)].apply(record: f[1])
    }
    print("live: \(chats.count) chats, \(lines.count) lines; titles: \(chats.values.map(\.title))")
}
