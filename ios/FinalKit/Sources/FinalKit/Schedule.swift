import Foundation

/// One of a bot's schedules (server/schedule.blood's `Schedule`): when it runs as written (a cron,
/// "in 30m" made into "at …", or "at YYYY-MM-DD HH:MM"), its task, its next and last runs in
/// nanoseconds, the runs it missed, and its next run on its machine's clock ("2026-12-28 09:00").
public struct Schedule: Equatable, Sendable {
    public var when: String
    public var task: String
    public var next: Int64 = 0
    public var last: Int64 = 0
    public var missed = 0
    public var local = ""

    public init(when: String, task: String, next: Int64 = 0, last: Int64 = 0, missed: Int = 0, local: String = "") {
        self.when = when; self.task = task; self.next = next; self.last = last; self.missed = missed; self.local = local
    }

    /// Whether it runs once.
    public var once: Bool { when.hasPrefix("at ") }

    /// The first line of its task.
    public var line: String { task.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "\n", omittingEmptySubsequences: false).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? "" }
}

/// The `schedules` record's parts, six a schedule (`parse_schedules`).
public func parseSchedules(_ parts: [String]) -> [Schedule] {
    var out: [Schedule] = []
    var i = 0
    while i + 6 <= parts.count {
        out.append(Schedule(when: parts[i], task: parts[i + 1], next: Int64(parts[i + 2]) ?? 0, last: Int64(parts[i + 3]) ?? 0, missed: Int(parts[i + 4]) ?? 0, local: parts[i + 5]))
        i += 6
    }
    return out
}

/// A cron expression in words where that is plain, else as written (`cron_words`).
public func cronWords(_ when: String) -> String {
    let f = when.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
    guard f.count == 5 else { return when }
    func small(_ x: String, _ hi: Int) -> Bool { x.count >= 1 && x.count <= 2 && x.allSatisfy(\.isASCII) && (Int(x) ?? 99) <= hi }
    func two(_ x: String) -> String { x.count == 1 ? "0" + x : x }
    let restAny = f[2] == "*" && f[3] == "*" && f[4] == "*"
    if f[0] == "*" && f[1] == "*" && restAny { return "Every minute" }
    if f[0].hasPrefix("*/") && f[1] == "*" && restAny && small(String(f[0].dropFirst(2)), 59) { return "Every \(f[0].dropFirst(2)) minutes" }
    guard small(f[0], 59) else { return when }
    if f[1] == "*" && restAny { return "Hourly at :" + two(f[0]) }
    guard small(f[1], 23), f[3] == "*" else { return when }
    let at = two(f[1]) + ":" + two(f[0])
    if f[2] == "*" && f[4] == "*" { return "Daily at " + at }
    if f[2] == "*" && f[4] == "1-5" { return "Weekdays at " + at }
    let days = ["Sundays", "Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays", "Sundays"]
    if f[2] == "*" && small(f[4], 7) { return days[Int(f[4]) ?? 0] + " at " + at }
    if f[4] == "*" && small(f[2], 31) && (Int(f[2]) ?? 0) >= 1 { return "Monthly on day \(f[2]) at " + at }
    return when
}

/// When a schedule runs next, short, from its machine's clock text and today's date there
/// ("2026-12-25"): the time alone today ("14:23"), else "Dec 28 at 09:00"; "" when it never does.
public func nextShort(_ local: String, today: String) -> String {
    let p = local.split(separator: " ").map(String.init)
    guard p.count == 2 else { return "" }
    if p[0] == today { return p[1] }
    let d = p[0].split(separator: "-").compactMap { Int($0) }
    guard d.count == 3, (1...12).contains(d[1]) else { return local }
    let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    let year = today.split(separator: "-").first.flatMap { Int($0) }
    return months[d[1] - 1] + " \(d[2])" + (year == d[0] ? "" : ", \(d[0])") + " at " + p[1]
}

extension Schedule {
    /// How often it runs and when next, as its row says them (`schedule_words`).
    public func words(today: String) -> String {
        let next = nextShort(local, today: today)
        if once { return "Once · " + next }
        let how = cronWords(when)
        return next.isEmpty ? how : how + " · next " + next
    }
}

extension Chat {
    /// A bot's schedules in a word: how many and when the soonest runs ("2 · next 14:23");
    /// "" when it has none (`timers_label`).
    public func timersLabel(today: String) -> String {
        guard !schedules.isEmpty else { return "" }
        var k = 0
        for i in schedules.indices where schedules[i].next > 0 && (schedules[k].next == 0 || schedules[i].next < schedules[k].next) { k = i }
        let short = nextShort(schedules[k].local, today: today)
        let at = short.range(of: " at ").map { String(short[..<$0.lowerBound]) } ?? short
        return "\(schedules.count)" + (at.isEmpty ? "" : " · next " + at)
    }
}
