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

// A machine a Mac gives the phone after they paired (machines/devices.blood, server/devices.blood).

private let mini = Kept.Machine(address: "ssh://me@mini", provider: .ssh)
private func given(_ what: String, _ place: String, key: String = "", through: Bool = false, name: String = "box", by: Kept.Machine = mini, kept: [Kept.Machine] = [mini], known: [String: String] = [:], store: PairStore) -> GivenOutcome? {
    takeGiven([what, name, place, key, through ? "through" : ""].map(jsonString).joined(separator: "\t"), by: by, kept: kept, known: { known[$0] }, store: store)
}

@Test func thePhoneSaysWhoItIsAsTheMacNamesIt() {
    #expect(deviceLine(name: "Anna's\niPhone\u{202e}", publicLine: "ssh-ed25519 \(key) final@iphone", version: "0.1.6") == "device\t\"njEo9A_F\"\t\"phone\"\t\"Anna's iPhone\"\t\"ssh-ed25519 \(key)\"\t\"0.1.6\"\t\"\"\n")
    // A long name counts letters, whatever bytes they take, and is cut between words.
    #expect(safeName("Телефон Олександри для роботи й дому") == "Телефон Олександри для роботи й дому")
    #expect(safeName("Телефон Олександри для роботи й подорожей улітку") == "Телефон Олександри для роботи й")
    #expect(safeName(String(repeating: "я", count: 50)) == String(repeating: "я", count: 40))
}

@Test func aMachineGivenIsKeptWithItsKeyAndWhoGaveIt() {
    let s = Remembered(), k = "ssh-ed25519 \(door)"
    #expect(given("add", "ssh://me@box:2222", key: k, store: s) == .added("ssh://me@box:2222"))
    #expect(s.kept == [Kept.Machine(address: "ssh://me@box:2222", provider: .ssh, title: "box", by: "ssh://me@mini")])
    #expect(s.trusted == ["[box]:2222": k])
    #expect(given("add", "boat://bx_1", through: true, name: "sand\tbox", store: s) == .added("boat://bx_1"))
    #expect(s.kept.last?.through == "ssh://me@mini" && s.kept.last?.name == "sand box")
    #expect(throughCommand("boat://bx_1", "sh -c 'x'") == #"~/.local/bin/final --through 'boat://bx_1' 'sh -c '\''x'\'''"#)
}

@Test func whatAMachineMaySayOfAnotherIsBounded() {
    let s = Remembered(), k = "ssh-ed25519 \(door)"
    for place in ["ssh://me@mini", "ssh://-oProxy=x", "ssh://a b", "ssh://a;b", "ssh://box/etc", "/etc", "boat://bx_1"] { #expect(given("add", place, key: k, store: s) == nil) }
    for bad in ["", "ssh-rsa AAAA", k + " x", k + "\nssh-ed25519 \(key)"] { #expect(given("add", "ssh://box", key: bad, store: s) == nil) }
    // A key this phone knows otherwise stays the one it knows.
    #expect(given("add", "ssh://box", key: k, known: ["box": "ssh-ed25519 \(key)"], store: s) == nil)
    // No machine reached through another leads to a third.
    #expect(given("add", "boat://bx_2", through: true, by: Kept.Machine(address: "boat://bx_1", provider: .ssh, through: "ssh://me@mini"), store: s) == nil)
    #expect(s.kept.isEmpty && s.trusted.isEmpty)
    // Only who gave it takes it back.
    let box = Kept.Machine(address: "ssh://box", provider: .ssh, by: "ssh://other")
    #expect(given("gone", "ssh://box", kept: [mini, box], store: s) == nil)
    #expect(given("gone", "ssh://me@mini", kept: [mini, box], store: s) == nil)
    #expect(given("gone", "ssh://box", by: Kept.Machine(address: "ssh://other", provider: .ssh), kept: [mini, box], store: s) == .gone("ssh://box"))
}

@Test func whatBoatSaysThroughAMacReadsPlainly() {
    let stopped = trouble(#"{"code":"machine_not_running","error":"Sandbox bx_1 is stopped. Run `boat resume bx_1`, then retry.","event":"error","status":400}"#, "box")
    let gone = trouble(#"{"code":"not_found","error":"not found (404)","event":"error","status":404}"#, "box")
    #expect(stopped == "box is stopped: start it from the Mac." && lasting(stopped))
    #expect(gone == "box is gone from Boat." && lasting(gone))
}

@Test func aMachineKeptBeforeReadsStill() throws {
    let old = try JSONDecoder().decode(Kept.Machine.self, from: Data(#"{"address":"ssh://a","provider":"ssh","projects":[]}"#.utf8))
    #expect(old == Kept.Machine(address: "ssh://a", provider: .ssh) && old.name == "a")
}
