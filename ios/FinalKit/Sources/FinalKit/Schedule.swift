import Foundation

/// One of a bot's schedules (server/bots/schedule.blood's `Schedule`): when it runs as written (a cron,
/// "in 30m" made into "at …", or "at YYYY-MM-DD HH:MM"), its task, its next and last runs in
/// nanoseconds, the runs it missed, and its next run on its machine's clock ("2026-12-28 09:00"),
/// which says that clock's zone; the phone shows the next run on its own.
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
    stride(from: 0, to: parts.count - 5, by: 6).map { i in
        Schedule(when: parts[i], task: parts[i + 1], next: Int64(parts[i + 2]) ?? 0, last: Int64(parts[i + 3]) ?? 0, missed: Int(parts[i + 4]) ?? 0, local: parts[i + 5])
    }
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

/// When a schedule runs next (`next`, ns), short, on this phone's clock (`zone` seconds east of
/// UTC at `now`; its machine's clock runs it): "in 12 min" within the hour, else the time alone
/// today ("14:23"), else "Dec 28 at 09:00" (`next_short`); "" when it never does.
public func nextShort(_ next: Int64, now: Int64, zone: Int) -> String {
    guard next > 0 else { return "" }
    let minute: Int64 = 60_000_000_000
    let left = next - now
    if left < 60 * minute { return "in \(max((left + minute - 1) / minute, 1)) min" }
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: zone) ?? .gmt
    let at = Date(timeIntervalSince1970: Double(next / 1_000_000_000))
    let c = cal.dateComponents([.month, .day, .hour, .minute], from: at)
    let time = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    if cal.isDate(at, inSameDayAs: Date(timeIntervalSince1970: Double(now / 1_000_000_000))) { return time }
    let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    return months[max(0, min(11, (c.month ?? 1) - 1))] + " \(c.day ?? 1) at " + time
}

/// A zone's offset from UTC as a schedule's words name it: "UTC", "UTC+2", "UTC-3:30" (`zone_name`).
public func zoneName(_ off: Int) -> String {
    if off == 0 { return "UTC" }
    let a = abs(off), m = a % 3600 / 60
    return "UTC" + (off < 0 ? "-" : "+") + "\(a / 3600)" + (m == 0 ? "" : String(format: ":%02d", m))
}

extension Schedule {
    /// The offset from UTC, in seconds, of the clock of the machine that keeps it: its next run
    /// there (`local`) against that run's instant, to the quarter hour (`machine_zone`).
    public var machineZone: Int? {
        let p = local.split(separator: " ").map(String.init)
        guard p.count == 2, next > 0 else { return nil }
        let d = p[0].split(separator: "-").compactMap { Int($0) }, t = p[1].split(separator: ":").compactMap { Int($0) }
        guard d.count == 3, t.count == 2 else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .gmt
        guard let there = cal.date(from: DateComponents(year: d[0], month: d[1], day: d[2], hour: t[0], minute: t[1])) else { return nil }
        let at = next / 1_000_000_000
        let off = Int(there.timeIntervalSince1970) - Int(at - at % 60)
        return (off < 0 ? off - 450 : off + 450) / 900 * 900
    }

    /// How often it runs (on its machine's clock, named when this phone's is another) and when
    /// next, on this phone's clock, as its row says them (`schedule_words`).
    public func words(now: Int64, zone: Int) -> String {
        let soon = nextShort(next, now: now, zone: zone)
        if once { return "Once · " + soon }
        var how = cronWords(when)
        if let z = machineZone, z != zone, !how.hasPrefix("Every ") { how += " " + zoneName(z) }
        return soon.isEmpty ? how : how + " · " + (soon.hasPrefix("in ") ? "" : "next ") + soon
    }
}

extension Chat {
    /// A bot's schedules in a word: how many and when the soonest runs, on this phone's clock
    /// ("2 · next 14:23", "1 · in 2 min"); "" when it has none (`timers_label`).
    public func timersLabel(now: Int64, zone: Int) -> String {
        guard !schedules.isEmpty else { return "" }
        var k = 0
        for i in schedules.indices where schedules[i].next > 0 && (schedules[k].next == 0 || schedules[i].next < schedules[k].next) { k = i }
        let short = nextShort(schedules[k].next, now: now, zone: zone)
        let at = short.range(of: " at ").map { String(short[..<$0.lowerBound]) } ?? short
        return "\(schedules.count)" + (at.isEmpty ? "" : at.hasPrefix("in ") ? " · " + at : " · next " + at)
    }
}
