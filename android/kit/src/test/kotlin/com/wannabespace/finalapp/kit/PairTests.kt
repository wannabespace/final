package com.wannabespace.finalapp.kit

import kotlin.test.Test
import kotlinx.coroutines.runBlocking

class PairTests {
    // The pairing link, digits and answer as the Mac writes them (machines/phones.blood, machines/phones_tests.blood).

    private val key = "AAAAC3NzaC1lZDI1NTE5AAAAIL3DZ8FXgmO+2ws7waKMmK+g0xiXWQiyCNz/njEo9A/F"
    private val doorKey = "AAAAC3NzaC1lZDI1NTE5AAAAIPnLuGUzSlbvQBvltcRCFbkUyUoxLOMhUX5MzVKCfDqe"
    private val link = "final://pair?v=1&id=0123456789abcdef&mac=Valerii%27s%20MacBook&u=me&h=mini.tail1.ts.net&p=22&k=AAAAC3NzaC1lZDI1NTE5AAAAIPnLuGUzSlbvQBvltcRCFbkUyUoxLOMhUX5MzVKCfDqe&s=BwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwc"

    private class Remembered : PairStore {
        val kept = mutableListOf<Kept.Machine>()
        val trusted = mutableMapOf<String, String>()
        override fun keep(machine: Kept.Machine) { kept += machine }
        override fun trust(host: String, key: String) { trusted[host] = key }
    }

    private class Doorstep(val answer: String) : Door {
        var heard = ""
        override suspend fun knock(line: String): String { heard = line; return answer }
    }

    @Test fun linkReadsAsTheMacWritesIt() {
        val l = PairLink.of(link)!!
        expect(l.id == "0123456789abcdef")
        expect(l.mac == "Valerii's MacBook")
        expect(l.user == "me" && l.host == "mini.tail1.ts.net" && l.port == 22)
        expect(l.hostKey == "ssh-ed25519 " + doorKey)
        expect(l.hostID == "mini.tail1.ts.net")
        expect(l.seed.contentEquals(ByteArray(32) { 7 }))
        // The same seed makes the key the Mac made (machines/phones_tests.blood).
        expect(l.key.line("x") == "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOpKbGPinFIKvvVQexMuxfmVR3auvr57kkIe6mkURtIs x")
    }

    @Test fun linksThatAreNotOnesRefused() {
        expect(PairLink.of(link.replace("v=1", "v=2")) == null)
        expect(PairLink.of(link.replace("id=0123456789abcdef", "id=xyz")) == null)
        expect(PairLink.of(link.replace("&s=", "&s=AA")) == null)
        expect(PairLink.of("final://open?x=1") == null)
    }

    @Test fun digitsAsTheMacShowsThem() {
        expect(pairDigits(key, "0123456789abcdef") == "804 572")
    }

    @Test fun knockIsOneLine() {
        expect(knockLine("Val\terii's\niPhone", publicLine = "ssh-ed25519 ${key} final@iphone") == "Val erii's iPhone\tssh-ed25519 ${key}\n")
    }

    @Test fun answerKeepsEachMachineAndTrustsItsKey() = runBlocking {
        val answer = "final-machines 1\tMac\nmini\tme\tmini.tail1.ts.net\t22\ttailscale\tWith Tailscale on the phone\tssh-ed25519 ${doorKey}\nbuild\tdeploy\t203.0.113.7\t2222\tssh\t\tssh-ed25519 ${key}\n"
        val store = Remembered()
        val l = PairLink.of(link)!!
        val door = Doorstep(answer)
        val out = pair(link = l, name = "iPhone", publicLine = "ssh-ed25519 ${key} final@iphone", door = door, store = store)
        expect(out == PairOutcome.Added(mac = "Mac", machines = listOf("mini", "build")))
        expect(door.heard == "iPhone\tssh-ed25519 ${key}\n")
        expect(store.kept.map { it.address } == listOf("ssh://me@mini.tail1.ts.net", "ssh://deploy@203.0.113.7:2222"))
        expect(store.kept.map { it.provider } == listOf(Provider.Tailscale, Provider.Ssh))
        expect(store.trusted == mapOf("mini.tail1.ts.net" to "ssh-ed25519 ${doorKey}", "[203.0.113.7]:2222" to "ssh-ed25519 ${key}"))
    }

    @Test fun refusalsInTheDoorsWords() {
        val store = Remembered()
        expect(takeAnswer("final-denied\n", store = store) == PairOutcome.Denied)
        expect(takeAnswer("final-expired\n", store = store) == PairOutcome.Expired)
        expect(takeAnswer("final-used\n", store = store) == PairOutcome.Used)
        expect(takeAnswer("", store = store) == PairOutcome.Failed("The Mac did not answer."))
        expect(store.kept.isEmpty())
    }

    // A machine a Mac gives the phone after they paired (machines/devices.blood, server/devices.blood).

    private val mini = Kept.Machine("ssh://me@mini", Provider.Ssh)
    private fun given(what: String, place: String, store: PairStore, key: String = "", through: Boolean = false, name: String = "box", by: Kept.Machine = mini, kept: List<Kept.Machine> = listOf(mini), known: Map<String, String> = emptyMap()) =
        takeGiven(listOf(what, name, place, key, if (through) "through" else "").joinToString("\t", transform = ::jsonString), by, kept, known::get, store)

    @Test fun thePhoneSaysWhoItIsAsTheMacNamesIt() {
        expect(deviceLine("Anna's\niPhone\u202e", "ssh-ed25519 $key final@android", "0.1.6") == "device\t\"njEo9A_F\"\t\"phone\"\t\"Anna's iPhone\"\t\"ssh-ed25519 $key\"\t\"0.1.6\"\t\"\"\n")
        // A long name counts letters, whatever bytes they take, and is cut between words.
        expect(safeName("Телефон Олександри для роботи й дому") == "Телефон Олександри для роботи й дому")
        expect(safeName("Телефон Олександри для роботи й подорожей улітку") == "Телефон Олександри для роботи й")
        expect(safeName("я".repeat(50)) == "я".repeat(40))
    }

    @Test fun aMachineGivenIsKeptWithItsKeyAndWhoGaveIt() {
        val s = Remembered()
        val k = "ssh-ed25519 $doorKey"
        expect(given("add", "ssh://me@box:2222", s, k) == GivenOutcome.Added("ssh://me@box:2222"))
        expect(s.kept == listOf(Kept.Machine("ssh://me@box:2222", Provider.Ssh, title = "box", by = "ssh://me@mini")))
        expect(s.trusted == mapOf("[box]:2222" to k))
        expect(given("add", "boat://bx_1", s, through = true, name = "sand\tbox") == GivenOutcome.Added("boat://bx_1"))
        expect(s.kept.last().through == "ssh://me@mini" && s.kept.last().name == "sand box")
        expect(throughCommand("boat://bx_1", "sh -c 'x'") == "~/.local/bin/final --through 'boat://bx_1' 'sh -c '\\''x'\\'''")
    }

    @Test fun whatAMachineMaySayOfAnotherIsBounded() {
        val s = Remembered()
        val k = "ssh-ed25519 $doorKey"
        for (place in listOf("ssh://me@mini", "ssh://-oProxy=x", "ssh://a b", "ssh://a;b", "ssh://box/etc", "/etc", "boat://bx_1")) expect(given("add", place, s, k) == null)
        for (bad in listOf("", "ssh-rsa AAAA", "$k x", "$k\nssh-ed25519 $key")) expect(given("add", "ssh://box", s, bad) == null)
        // A key this phone knows otherwise stays the one it knows.
        expect(given("add", "ssh://box", s, k, known = mapOf("box" to "ssh-ed25519 $key")) == null)
        // No machine reached through another leads to a third.
        expect(given("add", "boat://bx_2", s, through = true, by = Kept.Machine("boat://bx_1", Provider.Ssh, through = "ssh://me@mini")) == null)
        expect(s.kept.isEmpty() && s.trusted.isEmpty())
        // Only who gave it takes it back.
        val box = Kept.Machine("ssh://box", Provider.Ssh, by = "ssh://other")
        expect(given("gone", "ssh://box", s, kept = listOf(mini, box)) == null)
        expect(given("gone", "ssh://me@mini", s, kept = listOf(mini, box)) == null)
        expect(given("gone", "ssh://box", s, by = Kept.Machine("ssh://other", Provider.Ssh), kept = listOf(mini, box)) == GivenOutcome.Gone("ssh://box"))
    }

    @Test fun whatBoatSaysThroughAMacReadsPlainly() {
        val stopped = trouble("""{"code":"machine_not_running","error":"Sandbox bx_1 is stopped.","event":"error","status":400}""", "box")
        val gone = trouble("""{"code":"not_found","error":"not found (404)","event":"error","status":404}""", "box")
        expect(stopped == "box is stopped: start it from the Mac." && lasting(stopped))
        expect(gone == "box is gone from Boat." && lasting(gone))
    }
}
