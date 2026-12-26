// A bot's avatar (lib/sprite.blood), ported exactly: a seed draws the same 8 by 8 creature,
// mirrored down its middle, on the Mac and here. Cells are off, ink or shade.

public let spriteSide = 8
public let spriteTries: UInt64 = 24

public struct Sprite: Equatable, Sendable {
    /// Row by row from the top: 0 off, 1 ink, 2 shade.
    public var cells: [UInt8]
    public var hue: UInt64
    public func at(_ x: Int, _ y: Int) -> UInt8 { cells[y * spriteSide + x] }
}

/// SplitMix64.
public func spread(_ x: UInt64) -> UInt64 {
    var z = x &+ 11400714819323198485
    z = (z ^ (z >> 30)) &* 13787848793156543929
    z = (z ^ (z >> 27)) &* 10723151780598845931
    return z ^ (z >> 31)
}

let body: [UInt64] = [
    10, 25, 45, 55,
    20, 45, 65, 75,
    30, 60, 75, 80,
    40, 65, 70, 70,
    40, 65, 70, 70,
    30, 55, 65, 70,
    20, 40, 50, 55,
    10, 30, 35, 35,
]

public func sprite(_ seed: UInt64, hues: UInt64) -> Sprite {
    let h = spread(seed)
    let hue = hues == 0 ? 0 : (spread(h ^ 0x5bd1e995) >> 8) % hues
    var cells: [UInt8] = []
    for t in 0..<spriteTries {
        cells = drawCells(spread(h &+ (t &* 0x9e3779b97f4a7c15)))
        if spriteReads(cells) { break }
    }
    return Sprite(cells: cells, hue: hue)
}

func drawCells(_ h: UInt64) -> [UInt8] {
    var out = [UInt8](repeating: 0, count: spriteSide * spriteSide)
    var r = h
    for y in 0..<spriteSide {
        for x in 0..<spriteSide / 2 {
            r = spread(r)
            let on = r % 100 < body[y * 4 + x]
            let cell: UInt8 = !on ? 0 : (r >> 32) % 100 < 22 ? 2 : 1
            out[y * spriteSide + x] = cell
            out[y * spriteSide + spriteSide - 1 - x] = cell
        }
    }
    return out
}

public func spriteReads(_ cells: [UInt8]) -> Bool {
    let n = spriteSide
    let on = cells.filter { $0 != 0 }.count
    if on * 3 < n * n || on * 10 > n * n * 7 { return false }
    var wide = 0
    for y in 0..<n {
        var first = n, last = 0
        for x in 0..<n where cells[y * n + x] != 0 {
            if first == n { first = x }
            last = x
        }
        if first < n && last - first + 1 >= 4 { wide += 1 }
    }
    if wide < 5 { return false }
    var top = false, bottom = false
    for x in 0..<n {
        if cells[x] != 0 || cells[n + x] != 0 { top = true }
        if cells[(n - 1) * n + x] != 0 || cells[(n - 2) * n + x] != 0 { bottom = true }
    }
    if !top || !bottom { return false }
    return largestPart(cells) * 10 >= on * 9
}

public func largestPart(_ cells: [UInt8]) -> Int {
    let n = spriteSide
    var seen = [Bool](repeating: false, count: n * n)
    var best = 0
    for start in 0..<n * n {
        if seen[start] || cells[start] == 0 { continue }
        var size = 0
        var todo = [start]
        seen[start] = true
        while let i = todo.popLast() {
            size += 1
            let x = i % n, y = i / n
            var near: [Int] = []
            if x > 0 { near.append(i - 1) }
            if x + 1 < n { near.append(i + 1) }
            if y > 0 { near.append(i - n) }
            if y + 1 < n { near.append(i + n) }
            for j in near where !seen[j] && cells[j] != 0 {
                seen[j] = true
                todo.append(j)
            }
        }
        best = max(best, size)
    }
    return best
}

public let spriteNames = [
    "Pip", "Juno", "Moss", "Fig", "Wren", "Otto", "Bean", "Kiwi",
    "Mochi", "Nori", "Pixel", "Tofu", "Biscuit", "Clover", "Dot", "Echo",
    "Fern", "Gizmo", "Hazel", "Iris", "Jojo", "Koda", "Lumen", "Miso",
    "Nova", "Olive", "Pebble", "Quill", "Rumi", "Sprout", "Tiki", "Umi",
    "Vega", "Waffle", "Yuzu", "Ziggy", "Basil", "Cosmo", "Dumpling", "Ember",
    "Flint", "Ginger", "Hopper", "Indigo", "Jasper", "Kumo", "Loki", "Maple",
    "Nimbus", "Orbit", "Pippin", "Rook", "Sable", "Taro", "Ubu", "Velvet",
    "Widget", "Yoyo", "Zest", "Acorn", "Bramble", "Cinder", "Dash", "Ollie",
]

public func spriteName(_ seed: UInt64) -> String { spriteNames[Int(spread(seed ^ 0x2545f4914f6cdd1d) % 64)] }

/// Words a readable name starts with (lib/sprite.blood's NAME_WORDS).
public let nameWords = [
    "calm", "swift", "brave", "bright", "quiet", "lucky", "sunny", "misty",
    "tidy", "eager", "gentle", "jolly", "merry", "nimble", "plucky", "rosy",
    "snug", "steady", "sturdy", "witty", "zesty", "amber", "coral", "dusky",
    "frosty", "golden", "hazy", "lively", "mellow", "rapid", "silver", "keen",
]

/// A name `seed` gives that is a branch and a folder as it is ("calm-juno"): a new worktree's
/// (`readable_name` in lib/sprite.blood).
public func readableName(_ seed: UInt64) -> String {
    let h = spread(seed ^ 0x9e3779b97f4a7c15)
    return nameWords[Int(h % 32)] + "-" + spriteNames[Int((h / 32) % 64)].lowercased()
}

/// The avatars' hues (kit/theme.blood's HUES_DARK and HUES_LIGHT).
public let avatarHues: UInt64 = 8
public let huesDark: [UInt32] = [0xff7a6b, 0xf2b23e, 0x9ccf5a, 0x3ccf9e, 0x5ab4ff, 0xab8cff, 0xf47ab8, 0xd7b48c]
public let huesLight: [UInt32] = [0xc8372b, 0x9a6410, 0x4d7f16, 0x0b7d5c, 0x1b6fc2, 0x6c4fd6, 0xbd2f7e, 0x85622f]
