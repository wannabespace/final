import Foundation

// This phone as a device of the machines it is let in on (server/devices.blood): it says who it is, and takes
// the word a Mac's Final left there of a machine it let this phone in on (machines/devices.blood).

/// Who this phone is, said after `hello`: its key's last eight characters, as the Mac names it (`phone_id`), and the app's
/// version. Its build is no computer's (the last part).
public func deviceLine(name: String, publicLine: String, version: String) -> String {
    let f = publicLine.split(separator: " ")
    guard f.count >= 2 else { return "" }
    let id = String(f[1].suffix(8)).replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
    return records("device", [id, "phone", safeName(name), "\(f[0]) \(f[1])", version, ""]) + "\n"
}

/// A name another device gave, made safe to show and keep (`phone_name`): no control character nor one that
/// turns text around, at most forty characters, cut between words where one ends past
/// half of them.
public func safeName(_ raw: String) -> String {
    var out = String.UnicodeScalarView()
    for c in raw.unicodeScalars {
        let v = c.value
        let bad = v < 0x20 || (0x7f..<0xa0).contains(v) || (0x2028...0x202e).contains(v) || (0x2066...0x2069).contains(v) || v == 0x200e || v == 0x200f
        out.append(bad ? " " : c)
    }
    let s = Array(String(out).trimmingCharacters(in: .whitespaces).unicodeScalars)
    var cut = min(s.count, 40)
    if s.count > 40, s[40] != " ", let word = s[20..<40].lastIndex(of: " ") { cut = word }
    var name = String.UnicodeScalarView()
    name.append(contentsOf: s[..<cut])
    return String(name).trimmingCharacters(in: .whitespaces)
}

/// The machine another named, when it can be one (`safe_place`): an address with no path, of what ssh and Boat take.
func safePlace(_ address: String) -> Remote? {
    guard let r = Remote(address: address), r.path.isEmpty, r.host.utf8.count <= 255 else { return nil }
    guard r.host.utf8.allSatisfy({ c in (48...58).contains(c) || (64...90).contains(c) || (97...122).contains(c) || c == 45 || c == 46 || c == 95 }) else { return nil }
    return r.bare.isEmpty || r.bare.hasPrefix("-") ? nil : r
}

/// What came of a `given` line: a machine in this phone's list now, or off it.
public enum GivenOutcome: Equatable, Sendable { case added(String), gone(String) }

/// Takes a `given` line that came over this phone's own ssh to machine `by`: `add` or `gone`, a name, an address,
/// the host key it shows and whether it is reached only through that machine. A machine already kept, or whose
/// key this phone knows otherwise, is left as it is; only who gave one takes it back.
public func takeGiven(_ rec: String, by: Kept.Machine, kept: [Kept.Machine], known: (String) -> String?, store: PairStore) -> GivenOutcome? {
    let p = decodeAll(rec)
    guard p.count == 5, let r = safePlace(p[2]) else { return nil }
    let had = kept.first { $0.address == r.address }
    if p[0] == "gone" { return had?.by == by.address ? .gone(r.address) : nil }
    guard p[0] == "add", had == nil else { return nil }
    let name = safeName(p[1])
    if p[4] == "through" {
        guard p[3].isEmpty, by.through == nil else { return nil }
        store.keep(Kept.Machine(address: r.address, provider: .ssh, title: name, by: by.address, through: by.address))
        return .added(r.address)
    }
    let key = p[3].split(separator: " ", omittingEmptySubsequences: false)
    guard r.via == "ssh", key.count == 2, key[0] == "ssh-ed25519", let raw = Data(base64Encoded: String(key[1])), raw.count == 51 else { return nil }
    if let k = known(r.hostID), k != p[3] { return nil }
    store.keep(Kept.Machine(address: r.address, provider: r.bare.hasSuffix(".ts.net") || r.bare.hasPrefix("100.") ? .tailscale : .ssh, title: name, by: by.address))
    store.trust(r.hostID, p[3])
    return .added(r.address)
}

/// What runs on the machine a kept one is reached through (`final --through`, cli/through.blood).
func throughCommand(_ address: String, _ command: String) -> String { "~/.local/bin/final --through \(quoted(address)) \(quoted(command))" }
