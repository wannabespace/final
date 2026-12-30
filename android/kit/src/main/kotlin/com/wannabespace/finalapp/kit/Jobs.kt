package com.wannabespace.finalapp.kit

/** A process a command left running (server/agents/running_commands.blood's Job). */
data class Job(val pid: Int, val group: Int, val command: String, val secs: Int)

/** From what Script.jobs printed, the processes in the chat's groups whose command has returned. */
fun leftRunning(out: String): List<Job> {
    val mark = "final-ps\n"
    val at = out.indexOf(mark)
    if (at < 0) return emptyList()
    val groups = out.substring(0, at).split('\n').mapNotNull { it.trim().toIntOrNull() }.toSet()
    val rows = mutableListOf<Job>()
    val alive = mutableSetOf<Int>()
    for (line in out.substring(at + mark.length).split('\n')) {
        val f = line.trim().split(Regex(" +"), limit = 4)
        if (f.size < 4) continue
        val pid = f[0].toIntOrNull() ?: continue
        val pgid = f[1].toIntOrNull() ?: continue
        alive += pid
        if (pgid in groups) rows += Job(pid, pgid, shortCommand(f[3].trim()), etime(f[2]))
    }
    return rows.filter { it.group !in alive }
}

/** A command line with its program named, not pathed. */
fun shortCommand(command: String): String {
    val program = command.substringBefore(' ')
    return program.substringAfterLast('/') + command.substring(program.length)
}

/** ps's elapsed time ("[[dd-]hh:]mm:ss") in seconds. */
fun etime(s: String): Int {
    val days = if ('-' in s) s.substringBefore('-').toIntOrNull() ?: 0 else 0
    return days * 86400 + parts(s.substringAfter('-'), ':').fold(0) { n, p -> n * 60 + (p.toIntOrNull() ?: 0) }
}
