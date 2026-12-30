import Testing
import Foundation
import CryptoKit
@testable import FinalKit

// The pairing link, digits and answer as the Mac writes them (machines/phones.blood, machines/phones_tests.blood).

private let key = "AAAAC3NzaC1lZDI1NTE5AAAAIL3DZ8FXgmO+2ws7waKMmK+g0xiXWQiyCNz/njEo9A/F"
private let door = "AAAAC3NzaC1lZDI1NTE5AAAAIPnLuGUzSlbvQBvltcRCFbkUyUoxLOMhUX5MzVKCfDqe"
private let link = "final://pair?v=1&id=0123456789abcdef&mac=Valerii%27s%20MacBook&u=me&h=mini.tail1.ts.net&p=22&k=AAAAC3NzaC1lZDI1NTE5AAAAIPnLuGUzSlbvQBvltcRCFbkUyUoxLOMhUX5MzVKCfDqe&s=BwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwc"

final class Remembered: PairStore, @unchecked Sendable {
    var kept: [Kept.Machine] = []
    var trusted: [String: String] = [:]
    func keep(_ m: Kept.Machine) { kept.append(m) }
    func trust(_ host: String, _ key: String) { trusted[host] = key }
}

struct Doorstep: Door {
    let answer: String
    let heard: @Sendable (String) -> Void
    func knock(_ line: String) async throws -> String { heard(line); return answer }
}

@Test func linkReadsAsTheMacWritesIt() throws {
    let l = try #require(PairLink(url: URL(string: link)!))
    #expect(l.id == "0123456789abcdef")
    #expect(l.mac == "Valerii's MacBook")
    #expect(l.user == "me" && l.host == "mini.tail1.ts.net" && l.port == 22)
    #expect(l.hostKey == "ssh-ed25519 " + door)
    #expect(l.hostID == "mini.tail1.ts.net")
    #expect(l.seed == Data(repeating: 7, count: 32))
    // The same seed makes the key the Mac made (machines/phones_tests.blood).
    #expect(DeviceKey.authorizedLine(try #require(l.key), comment: "x") == "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOpKbGPinFIKvvVQexMuxfmVR3auvr57kkIe6mkURtIs x")
}

@Test func linksThatAreNotOnesRefused() {
    #expect(PairLink(url: URL(string: link.replacingOccurrences(of: "v=1", with: "v=2"))!) == nil)
    #expect(PairLink(url: URL(string: link.replacingOccurrences(of: "id=0123456789abcdef", with: "id=xyz"))!) == nil)
    #expect(PairLink(url: URL(string: link.replacingOccurrences(of: "&s=", with: "&s=AA"))!) == nil)
    #expect(PairLink(url: URL(string: "final://open?x=1")!) == nil)
}

@Test func digitsAsTheMacShowsThem() {
    #expect(pairDigits(blob: key, id: "0123456789abcdef") == "804 572")
}

@Test func knockIsOneLine() {
    #expect(knockLine(name: "Val\terii's\niPhone", publicLine: "ssh-ed25519 \(key) final@iphone") == "Val erii's iPhone\tssh-ed25519 \(key)\n")
}

@Test func answerKeepsEachMachineAndTrustsItsKey() async {
    let answer = "final-machines 1\tMac\nmini\tme\tmini.tail1.ts.net\t22\ttailscale\tWith Tailscale on the phone\tssh-ed25519 \(door)\nbuild\tdeploy\t203.0.113.7\t2222\tssh\t\tssh-ed25519 \(key)\n"
    let store = Remembered()
    let l = PairLink(url: URL(string: link)!)!
    let said = Locked()
    let out = await pair(link: l, name: "iPhone", publicLine: "ssh-ed25519 \(key) final@iphone", door: Doorstep(answer: answer) { said.set($0) }, store: store)
    #expect(out == .added(mac: "Mac", machines: ["mini", "build"]))
    #expect(said.value == "iPhone\tssh-ed25519 \(key)\n")
    #expect(store.kept.map(\.address) == ["ssh://me@mini.tail1.ts.net", "ssh://deploy@203.0.113.7:2222"])
    #expect(store.kept.map(\.provider) == [.tailscale, .ssh])
    #expect(store.trusted == ["mini.tail1.ts.net": "ssh-ed25519 \(door)", "[203.0.113.7]:2222": "ssh-ed25519 \(key)"])
}

@Test func refusalsInTheDoorsWords() {
    let store = Remembered()
    #expect(takeAnswer("final-denied\n", store: store) == .denied)
    #expect(takeAnswer("final-expired\n", store: store) == .expired)
    #expect(takeAnswer("final-used\n", store: store) == .used)
    #expect(takeAnswer("", store: store) == .failed("The Mac did not answer."))
    #expect(store.kept.isEmpty)
}

final class Locked: @unchecked Sendable {
    private let lock = NSLock()
    private var v = ""
    func set(_ s: String) { lock.withLock { v = s } }
    var value: String { lock.withLock { v } }
}
