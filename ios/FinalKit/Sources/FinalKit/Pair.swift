import Foundation
import CryptoKit
import NIOSSH

/// What a Mac's pairing code holds (`final://pair?…`, phones.blood's `pair_link`): the pairing's id,
/// the Mac's name, the door (the machine that shows the code: its user, host, port and host key)
/// and the pairing key's seed, good for ten minutes and one knock.
public struct PairLink: Equatable, Sendable {
    public var id: String
    public var mac: String
    public var user: String
    public var host: String
    public var port: Int
    /// The door's host key, as an OpenSSH line: the only one this link trusts.
    public var hostKey: String
    public var seed: Data

    public init?(url: URL) {
        guard url.scheme == "final", url.host == "pair", let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        func q(_ k: String) -> String { items.first { $0.name == k }?.value ?? "" }
        guard q("v") == "1" else { return nil }
        let id = q("id"), blob = q("k")
        guard id.count == 16, id.allSatisfy({ $0.isHexDigit }), !q("u").isEmpty, !q("h").isEmpty, let port = Int(q("p")), port > 0, port < 65536 else { return nil }
        guard let raw = Data(base64Encoded: blob), raw.count == 51, raw.starts(with: [0, 0, 0, 11] + Array("ssh-ed25519".utf8)) else { return nil }
        guard let seed = Data(base64URL: q("s")), seed.count == 32 else { return nil }
        self.id = id
        mac = q("mac")
        user = q("u")
        host = q("h")
        self.port = port
        hostKey = "ssh-ed25519 " + blob
        self.seed = seed
    }

    /// The pairing key: it can only leave this phone's key on the door, once.
    public var key: Curve25519.Signing.PrivateKey? { try? Curve25519.Signing.PrivateKey(rawRepresentation: seed) }

    /// The door's key as known_hosts names it.
    public var hostID: String { port == 22 ? host : "[\(host)]:\(port)" }
}

extension Data {
    /// base64url without padding, as the Mac writes the seed.
    init?(base64URL s: String) {
        var t = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while t.count % 4 != 0 { t += "=" }
        self.init(base64Encoded: t)
    }
}

/// The six digits the phone and the Mac both show for a knock: SHA-256 over the phone's key
/// blob and the pairing's id, its first four bytes as a number, "482 913".
public func pairDigits(blob: String, id: String) -> String {
    guard let raw = Data(base64Encoded: blob) else { return "" }
    let h = Array(SHA256.hash(data: raw + Data(id.utf8)))
    let n = (UInt32(h[0]) << 24 | UInt32(h[1]) << 16 | UInt32(h[2]) << 8 | UInt32(h[3])) % 1_000_000
    let s = String(format: "%06u", n)
    return String(s.prefix(3)) + " " + String(s.suffix(3))
}

/// The knock: this phone's name and its key line, one line of at most 600 bytes.
public func knockLine(name: String, publicLine: String) -> String {
    let clean = String(name.map { $0 == "\t" || $0 == "\n" || $0 == "\r" ? " " : $0 }.prefix(60))
    let parts = publicLine.split(separator: " ")
    let key = parts.count >= 2 ? "\(parts[0]) \(parts[1])" : publicLine
    return "\(clean)\t\(key)\n"
}

/// A machine the Mac gave this phone: how the phone reaches it and the key it shows.
public struct Granted: Equatable, Sendable {
    public var name: String
    public var user: String
    public var host: String
    public var port: Int
    public var provider: Provider
    public var reach: String
    public var hostKey: String

    /// Where the phone keeps it: `ssh://user@host[:port]`.
    public var remote: Remote { Remote(host: "\(user)@\(host)" + (port == 22 ? "" : ":\(port)")) }
}

/// The Mac's answer (phones.blood's `grant_text`): its name, then a machine a line.
public func parseGrant(_ text: String) -> (mac: String, machines: [Granted])? {
    let lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
    guard let head = lines.first, head.hasPrefix("final-machines 1\t") else { return nil }
    var out: [Granted] = []
    for l in lines.dropFirst() {
        let f = l.components(separatedBy: "\t")
        guard f.count >= 7, let port = Int(f[3]), !f[1].isEmpty, !f[2].isEmpty, f[6].hasPrefix("ssh-") else { continue }
        out.append(Granted(name: f[0], user: f[1], host: f[2], port: port, provider: f[4] == "tailscale" ? .tailscale : .ssh, reach: f[5], hostKey: f[6]))
    }
    return (String(head.dropFirst("final-machines 1\t".count)), out)
}

/// How a pairing ended.
public enum PairOutcome: Equatable, Sendable {
    case added(mac: String, machines: [String])
    case denied, expired, used
    case failed(String)

    public var words: String {
        switch self {
        case let .added(_, m): m.isEmpty ? "The Mac gave no machine." : "Added " + m.joined(separator: ", ") + "."
        case .denied: "The Mac said no."
        case .expired: "The code expired."
        case .used: "This code was used already."
        case let .failed(s): s
        }
    }
}

/// Where the machines given are kept, and their keys trusted: the device's store, or a test's.
public protocol PairStore {
    func keep(_ machine: Kept.Machine)
    func trust(_ host: String, _ key: String)
}

public struct DeviceStore: PairStore {
    public init() {}
    public func keep(_ machine: Kept.Machine) {
        var all = Kept.machines
        if !all.contains(where: { $0.address == machine.address }) { all.insert(machine, at: 0) }
        Kept.machines = all
    }
    public func trust(_ host: String, _ key: String) { KnownHosts.trust(host, key) }
}

/// Reads what the door printed and keeps what it gave.
public func takeAnswer(_ out: String, store: PairStore) -> PairOutcome {
    if out.contains("final-denied") { return .denied }
    if out.contains("final-expired") { return .expired }
    if out.contains("final-used") { return .used }
    guard let start = out.range(of: "final-machines 1\t"), let g = parseGrant(String(out[start.lowerBound...])) else {
        let last = lastLine(out)
        return .failed(last.isEmpty ? "The Mac did not answer." : last)
    }
    for m in g.machines {
        let r = m.remote
        store.keep(Kept.Machine(address: r.machine.address, provider: m.provider))
        store.trust(r.hostID, m.hostKey)
    }
    return .added(mac: g.mac, machines: g.machines.map(\.name))
}

/// The door, reached with the pairing key: it takes the knock and answers once the Mac has.
public protocol Door: Sendable {
    func knock(_ line: String) async throws -> String
}

/// The door over ssh: only the host key in the link is trusted, and the one command it runs is the knock.
public struct SSHDoor: Door {
    public let link: PairLink
    public init(link: PairLink) { self.link = link }

    struct OneHost: HostKeys {
        let id: String, key: String
        func known(_ host: String) -> String? { host == id ? key : nil }
    }

    public func knock(_ line: String) async throws -> String {
        guard let key = link.key else { throw SSHFailure.other("the code holds no key") }
        let conn = try await SSHConnection.connect(host: link.host, port: link.port, user: link.user, key: key, keys: OneHost(id: link.hostID, key: link.hostKey), probe: false)
        defer { conn.close() }
        let ch = try await conn.open("final-knock")
        ch.write(line)
        var bytes: [UInt8] = []
        for await o in ch.output {
            switch o {
            case let .bytes(b): if bytes.count < 1_000_000 { bytes.append(contentsOf: b) }
            case .end: ch.close()
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }
}

/// Pairs: knocks on the door with this phone's name and key, waits for the Mac's answer and keeps it.
public func pair(link: PairLink, name: String, publicLine: String, door: Door, store: PairStore) async -> PairOutcome {
    do {
        let out = try await door.knock(knockLine(name: name, publicLine: publicLine))
        return takeAnswer(out, store: store)
    } catch let e as SSHFailure {
        if case .refused = e { return .failed("The code expired, or was used already.") }
        return .failed("\(link.host) cannot be reached from here (\(e)). Turn Tailscale on, or join its network.")
    } catch {
        return .failed(String(describing: error))
    }
}
