package com.wannabespace.finalapp.kit

import java.io.File
import java.time.Instant
import kotlin.test.Test

class ArrangeTests {
    @Test fun theArrangementReadsAndWritesAsTheMacKeepsIt() {
        expect(Arrangement().text == "date active show=model,time,place")
        val a = Arrangement.read("place created show=time chats=shut")
        expect(a.group == Arrangement.Group.Place && a.created && !a.showModel && a.showTime && !a.showPlace)
        expect(a.text == "place created show=time")
        // A word it does not know leaves that choice as it is.
        expect(Arrangement.read("sideways").text == Arrangement().text)
    }

    @Test fun aRowSaysWhereItIsFromAsTheMacsRowMetaDoes() {
        var a = Chat("a", "/w/r"); a.machine = "ssh://mini"; a.applyRecord(records("user", listOf("hi")))
        var b = Chat("b", "/w/r.worktrees/fix"); b.machine = "ssh://mini"; b.applyRecord(records("user", listOf("hi")))
        var c = Chat("c", "/w/site"); c.machine = "ssh://mini"; c.applyRecord(records("user", listOf("hi")))
        val shown = Arrangement()
        // One start (a worktree counts with its repository): only a worktree says its branch.
        expect(!manyStarts(listOf(a, b)))
        expect(rowPlace(a, shown, many = false, machine = null) == "" && rowPlace(b, shown, many = false, machine = null) == "fix")
        // Two starts: every row says its folder; across machines, its machine first.
        expect(manyStarts(listOf(a, b, c)))
        expect(rowPlace(a, shown, many = true, machine = null) == "r" && rowPlace(c, shown, many = true, machine = "mini") == "mini · site")
        val off = shown.copy(showPlace = false)
        expect(rowPlace(b, off, many = true, machine = null) == "")
        // A chat not started does not count.
        var d = Chat("d", "/elsewhere"); d.machine = "ssh://mini"
        expect(!manyStarts(listOf(a, d)))
    }

    @Test fun projectsOfOneFolderNameAreToldApart() {
        val a = Chat("a", "/w/own/final", machine = "1")
        val b = Chat("b", "/w/work/final.worktrees/fix", machine = "1")
        val c = Chat("c", "/w/site", machine = "1")
        val d = Chat("d", "/w/own/final", machine = "2")
        val one = projectNames(listOf(a, b, c)) { null }
        expect(listOf(a, b, c).map { one[projectKey(it)] } == listOf("own/final", "work/final", "site"))
        val two = projectNames(listOf(a, b, d)) { if (it.machine == "1") "mini" else "box" }
        expect(listOf(a, b, d).map { two[projectKey(it)] } == listOf("mini · own/final", "mini · work/final", "box · final"))
        val far = Chat("e", "ssh://box/w/own/final", machine = "1")
        val both = projectNames(listOf(a, far)) { null }
        expect(listOf(a, far).map { both[projectKey(it)] } == listOf("final", "box · final"))
    }

    @Test fun theListGroupsAndSortsAsTheMacsShelves() {
        val now = Instant.ofEpochSecond(1_800_000_000L)
        fun chat(id: String, cwd: String, active: Long, started: Long, model: String): Chat {
            return Chat(id, cwd, active = now.minusSeconds(active), started = now.minusSeconds(started), model = model)
        }
        val x = chat("x", "/w/r", active = 60L, started = 9 * 86400L, model = "opus")
        val y = chat("y", "/w/site", active = 2 * 86400L, started = 2 * 86400L, model = "")
        val z = chat("z", "/w/r", active = 30L, started = 100L, model = "opus")
        val label = { c: Chat -> c.model }
        val place = { c: Chat -> whereFrom(c, machine = null) }
        var a = Arrangement()
        expect(shelves(listOf(x, y, z), a, model = label, place = place, now = now).map { (name, chats) -> name + ":" + chats.joinToString("") { it.id } } == listOf("Today:zx", "Previous 7 days:y"))
        a = a.copy(created = true)
        expect(shelves(listOf(x, y, z), a, model = label, place = place, now = now).map { (name, chats) -> name + ":" + chats.joinToString("") { it.id } } == listOf("Today:z", "Previous 7 days:y", "Previous 30 days:x"))
        a = a.copy(created = false, group = Arrangement.Group.Model)
        expect(shelves(listOf(x, y, z), a, model = label, place = place, now = now).map { (name, chats) -> name + ":" + chats.joinToString("") { it.id } } == listOf("opus:zx", "Default model:y"))
        a = a.copy(group = Arrangement.Group.Place)
        expect(shelves(listOf(x, y, z), a, model = label, place = place, now = now).map { (name, chats) -> name + ":" + chats.joinToString("") { it.id } } == listOf("r:zx", "site:y"))
        a = a.copy(group = Arrangement.Group.None)
        expect(shelves(listOf(x, y, z), a, model = label, place = place, now = now).map { (name, chats) -> name + ":" + chats.joinToString("") { it.id } } == listOf(":zxy"))
        // Ties go to the last made.
        val t1 = chat("t1", "/w", active = 5L, started = 5L, model = "")
        val t2 = chat("t2", "/w", active = 5L, started = 5L, model = "")
        expect(sortedChats(listOf(t1, t2), Arrangement(), now = now).map { it.id } == listOf("t2", "t1"))
    }

    @Test fun aChatInAWorktreeThatLiesElsewhereIsItsProjects() {
        val row = MutableList(LIST_FIELDS) { "" }
        row[0] = "/t/ab/r"; row[34] = "/w/r"
        val c = Chat("c", ""); c.machine = "ssh://mini"
        c.applyRecord(records("list", row))
        expect(c.cwd == "/t/ab/r" && c.home == "/w/r" && c.branch == "ab/r" && c.inWorktree && c.restart().home == "/w/r")
        expect(rowPlace(c, Arrangement(), many = false, machine = null) == "ab/r")
        c.applyRecord(records("place", listOf("/t/try", "/w/r")))
        expect(c.home == "/w/r" && c.branch == "try")
        c.applyRecord(record("place", "/n"))
        expect(c.home == "/n" && c.branch.isEmpty() && !c.inWorktree)
        expect(Brief.of(listOf("x", "/t/ab/r", "", "working", "1", "/w/r"))?.within("/w/r") == true)
    }

    // sidebar/chat_row.blood's `row_meta`: a chat whose worktree is gone says Removed where its place goes.
    @Test fun aRowWhoseWorktreeIsGoneSaysRemoved() {
        var c = Chat("a", "/r.worktrees/fix")
        c.machine = "ssh://mini"
        expect(rowPlace(c, Arrangement(), many = false, machine = null, gone = true) == "Removed")
        val off = Arrangement(showPlace = false)
        expect(rowPlace(c, off, many = false, machine = null, gone = true) == "")
        // One call says which of the rows' worktrees are gone.
        val h = folder("final-gone")
        File(h, "here").mkdirs()
        val asked = listOf(File(h, "here").path, File(h, "gone one").path)
        val out = sh(Script.goneAll, asked)
        expect(goneOf(out, asked) == setOf(asked[1]) && goneOf("gone\t/elsewhere\n", asked).isEmpty())
    }
}
