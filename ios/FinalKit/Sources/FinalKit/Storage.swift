import Foundation

// What Final keeps on a machine and how full its disk is (storage.blood), read as the Mac reads
// it. The phone runs the same read-only script over a machine's second channel when its screen
// opens and at most every `storageEvery`, and only says: it clears nothing.

extension Script {
    /// What Final keeps under `~/.final` there, in kilobytes: `disk <total> <free>` for the disk
    /// it is on, then `<kind> <size>` for each thing there (a kind's parts on lines of their own),
    /// then `all`, the whole folder (`STORAGE_SCRIPT`, the same text). Read only.
    public static let storage = #"""
    exec </dev/null 2>/dev/null
    cd "$HOME/.final" || exit 0
    df -kP . | awk 'NR==2 {print "disk\t" $2 "\t" $4}'
    for p in db:final.db db:final.db-wal db:final.db-shm backup:backup chats:chats bots:bots images:images pictures:pictures logs:server.log logs:server.log.1 agents:agy agents:codex agents:grok; do
      f=${p#*:}
      [ -e "$f" ] && printf '%s\t%s\n' "${p%%:*}" "$(du -sk "$f" | cut -f1)"
    done
    printf 'all\t%s\n' "$(du -sk . | cut -f1)"

    """#
}

/// How often a machine's sizes are asked again (`STORAGE_EVERY`), in seconds.
public let storageEvery: TimeInterval = 300

/// Past this, all that Final keeps on a machine is too large to pass over (`STORAGE_MOST`).
public let storageMost = 10_737_418_240
/// The share of its disk (percent) past which anything Final keeps warns (`STORAGE_SHARE`).
public let storageShare = 5
/// A disk with less free than this, or less than `freeShare` percent of it, warns (`FREE_LEAST`, `FREE_SHARE`).
public let freeLeast = 5_368_709_120
public let freeShare = 3

/// The kinds of what Final keeps, in the order the review lists them (`held_keys`).
public let heldKeys = ["db", "backup", "chats", "bots", "images", "pictures", "logs", "agents"]

/// A kind's name as the review says it (`held_name`).
public func heldName(_ key: String) -> String {
    switch key {
    case "all": "All of Final's folder"
    case "db": "Chats"
    case "backup": "Backups"
    case "chats": "Markdown copies"
    case "bots": "Bots' folders"
    case "images": "Pasted images"
    case "pictures": "Picture copies"
    case "logs": "Server log"
    case "agents": "Agents' folders"
    default: key
    }
}

/// What a kind is, whether Final needs it and what frees it, in a few words (`held_about`).
public func heldAbout(_ key: String) -> String {
    switch key {
    case "all": "Everything Final keeps"
    case "db": "Every chat you have"
    case "backup": "Copies of the chats"
    case "chats": "The chats as text"
    case "bots": "What bots keep"
    case "images": "Sent in messages"
    case "pictures": "Made again, nothing lost"
    case "logs": "Not needed, nothing lost"
    case "agents": "The agents' sessions"
    default: ""
    }
}

/// The size past which a kind warns (`held_most`).
public func heldMost(_ key: String) -> Int {
    switch key {
    case "db", "agents": 4_294_967_296
    case "backup": 8_589_934_592
    case "chats", "bots", "images": 2_147_483_648
    case "pictures": 536_870_912
    case "logs": 67_108_864
    default: storageMost
    }
}

/// A size as a person reads it, past a megabyte to a tenth (`bytes_words`, `size_words`):
/// "812 bytes", "4 KB", "1.2 MB", "3.4 GB".
public func bytesWords(_ b: Int) -> String {
    if b < 1024 { return "\(b) \(b == 1 ? "byte" : "bytes")" }
    if b < 1024 * 1024 { return "\((b + 512) / 1024) KB" }
    if b < 1_073_741_824 { let t = (b * 10 + 512 * 1024) / (1024 * 1024); return "\(t / 10).\(t % 10) MB" }
    let t = (b * 10 + 536_870_912) / 1_073_741_824
    return "\(t / 10).\(t % 10) GB"
}

/// One kind's size on a machine (`Held`).
public struct Held: Equatable, Sendable {
    public var key: String
    public var bytes: Int
}

/// What a machine said: its disk's size and free room, and what Final keeps there (`Disk`).
public struct Disk: Equatable, Sendable {
    public var total = 0
    public var free = 0
    public var held: [Held] = []
    public init() {}

    /// What kind `key` holds, 0 when nothing (`Disk.of`).
    public func of(_ key: String) -> Int { held.first { $0.key == key }?.bytes ?? 0 }
    /// Whether its free room is low (`Disk.low`).
    public var low: Bool { total > 0 && (free < freeLeast || free * 100 < total * freeShare) }
    /// Whether `bytes` of kind `key` is too large: past its size, or past `storageShare` of the disk (`Disk.too_large`).
    public func tooLarge(_ key: String, _ bytes: Int) -> Bool { bytes >= heldMost(key) || (total > 0 && bytes * 100 >= total * storageShare) }
    /// Whether it said anything: a machine with no Final folder (or one that did not answer) says nothing.
    public var said: Bool { total > 0 || !held.isEmpty }
    /// Whether the script ran to its end (its last line, `all`): what was cut off is not kept.
    public var whole: Bool { held.contains { $0.key == "all" } }

    /// What warns (`overs_of`, for one machine): its disk nearly full first (`free`), then all
    /// of Final's folder, then each kind in the review's order.
    public var overs: [Held] {
        var out: [Held] = []
        if low { out.append(Held(key: "free", bytes: free)) }
        for k in ["all"] + heldKeys where of(k) > 0 && tooLarge(k, of(k)) { out.append(Held(key: k, bytes: of(k))) }
        return out
    }

    /// The review's rows (`App.storage_rows`): each kind that holds anything, then the whole folder.
    public var rows: [Held] { (heldKeys + ["all"]).filter { of($0) > 0 }.map { Held(key: $0, bytes: of($0)) } }
}

/// Reads what `Script.storage` printed, a kind's parts added up (`read_disk`).
public func readDisk(_ out: String) -> Disk {
    var d = Disk()
    for l in out.components(separatedBy: "\n") {
        let f = l.trimmingCharacters(in: .whitespaces).components(separatedBy: "\t")
        if f.count == 3 && f[0] == "disk" {
            d.total = (Int(f[1]) ?? 0) * 1024
            d.free = (Int(f[2]) ?? 0) * 1024
            continue
        }
        guard f.count == 2, let kb = Int(f[1]) else { continue }
        if let i = d.held.firstIndex(where: { $0.key == f[0] }) { d.held[i].bytes += kb * 1024 } else { d.held.append(Held(key: f[0], bytes: kb * 1024)) }
    }
    return d
}

/// What a warning says beside its machine's name, which it does not say again (`App.over_words`,
/// short): "Only 2.0 GB free", "Final keeps 12.3 GB", "Backups: 9.1 GB".
public func overShort(_ o: Held) -> String {
    let size = bytesWords(o.bytes)
    if o.key == "free" { return "Only \(size) free" }
    if o.key == "all" { return "Final keeps \(size)" }
    return "\(heldName(o.key)): \(size)"
}

/// The machine screen's row (`disk_words`, turned to what Final keeps first): "Final keeps 3.2 GB
/// · 50.0 GB free"; "" until the machine has said.
public func diskWords(_ d: Disk) -> String {
    guard d.said else { return "" }
    let kept = "Final keeps " + bytesWords(d.of("all"))
    return d.total > 0 ? kept + " · " + bytesWords(d.free) + " free" : kept
}
