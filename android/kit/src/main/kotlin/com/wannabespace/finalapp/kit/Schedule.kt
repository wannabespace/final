package com.wannabespace.finalapp.kit

/** One of a bot's schedules (server/bots/schedule.blood's Schedule): when it runs as written (a cron,
 *  "in 30m" made into "at …", or "at YYYY-MM-DD HH:MM"), its task, its next and last runs in
 *  nanoseconds, the runs it missed, and its next run on its machine's clock ("2026-12-28 09:00"). */
data class Schedule(val whenText: String, val task: String, val next: Long = 0, val last: Long = 0, val missed: Int = 0, val local: String = "") {
    /** Whether it runs once. */
    val once: Boolean get() = whenText.startsWith("at ")

    /** The first line of its task. */
    val line: String get() = task.trim().substringBefore('\n').trim()

    /** How often it runs and when next, as its row says them (schedule_words). */
    fun words(today: String): String {
        val next = nextShort(local, today)
        if (once) return "Once · $next"
        val how = cronWords(whenText)
        return if (next.isEmpty()) how else "$how · next $next"
    }
}

/** The "schedules" record's parts, six a schedule (parse_schedules). */
fun parseSchedules(p: List<String>): List<Schedule> = p.chunked(6).filter { it.size == 6 }.map {
    Schedule(it[0], it[1], it[2].toLongOrNull() ?: 0, it[3].toLongOrNull() ?: 0, it[4].toIntOrNull() ?: 0, it[5])
}

/** A cron expression in words where that is plain, else as written (cron_words). */
fun cronWords(text: String): String {
    val f = parts(text, ' ')
    if (f.size != 5) return text
    fun small(x: String, hi: Int) = x.length in 1..2 && digits(x) && x.toInt() <= hi
    fun two(x: String) = x.padStart(2, '0')
    val restAny = f[2] == "*" && f[3] == "*" && f[4] == "*"
    if (f[0] == "*" && f[1] == "*" && restAny) return "Every minute"
    if (f[0].startsWith("*/") && f[1] == "*" && restAny && small(f[0].drop(2), 59)) return "Every ${f[0].drop(2)} minutes"
    if (!small(f[0], 59)) return text
    if (f[1] == "*" && restAny) return "Hourly at :" + two(f[0])
    if (!small(f[1], 23) || f[3] != "*") return text
    val at = two(f[1]) + ":" + two(f[0])
    if (f[2] == "*" && f[4] == "*") return "Daily at $at"
    if (f[2] == "*" && f[4] == "1-5") return "Weekdays at $at"
    val days = listOf("Sundays", "Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays", "Sundays")
    if (f[2] == "*" && small(f[4], 7)) return days[f[4].toInt()] + " at $at"
    if (f[4] == "*" && small(f[2], 31) && f[2].toInt() >= 1) return "Monthly on day ${f[2]} at $at"
    return text
}

private val months = listOf("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec")

/** When a schedule runs next, short, from its machine's clock text and today's date there
 *  ("2026-12-25"): the time alone today ("14:23"), else "Dec 28 at 09:00"; "" when it never does. */
fun nextShort(local: String, today: String): String {
    val p = parts(local, ' ')
    if (p.size != 2) return ""
    if (p[0] == today) return p[1]
    val d = parts(p[0], '-').mapNotNull { it.toIntOrNull() }
    if (d.size != 3 || d[1] !in 1..12) return local
    val year = today.substringBefore('-').toIntOrNull()
    return months[d[1] - 1] + " ${d[2]}" + (if (year == d[0]) "" else ", ${d[0]}") + " at " + p[1]
}

/** A bot's schedules in a word: how many and when the soonest runs ("2 · next 14:23"); "" when it
 *  has none (timers_label). */
fun Chat.timersLabel(today: String): String {
    if (schedules.isEmpty()) return ""
    val soonest = schedules.filter { it.next > 0 }.minByOrNull { it.next } ?: schedules[0]
    val at = nextShort(soonest.local, today).substringBefore(" at ")
    return "${schedules.size}" + if (at.isEmpty()) "" else " · next $at"
}
