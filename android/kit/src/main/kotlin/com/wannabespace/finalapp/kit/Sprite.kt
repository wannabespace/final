package com.wannabespace.finalapp.kit

// A bot's avatar (lib/sprite.blood), ported exactly: a seed draws the same 8 by 8 creature, mirrored
// down its middle, on the Mac and here. Cells are off, ink or shade.

const val SPRITE_SIDE = 8
private const val SPRITE_TRIES = 24

/** [cells] row by row from the top: 0 off, 1 ink, 2 shade. */
data class Sprite(val cells: List<Int>, val hue: Int) {
    fun at(x: Int, y: Int): Int = cells[y * SPRITE_SIDE + x]
}

/** SplitMix64. */
fun spread(x: ULong): ULong {
    var z = x + 11400714819323198485uL
    z = (z xor (z shr 30)) * 13787848793156543929uL
    z = (z xor (z shr 27)) * 10723151780598845931uL
    return z xor (z shr 31)
}

private val body = intArrayOf(
    10, 25, 45, 55,
    20, 45, 65, 75,
    30, 60, 75, 80,
    40, 65, 70, 70,
    40, 65, 70, 70,
    30, 55, 65, 70,
    20, 40, 50, 55,
    10, 30, 35, 35,
)

fun sprite(seed: ULong, hues: Int): Sprite {
    val h = spread(seed)
    val hue = if (hues == 0) 0 else ((spread(h xor 0x5bd1e995uL) shr 8) % hues.toULong()).toInt()
    var cells = emptyList<Int>()
    for (t in 0 until SPRITE_TRIES) {
        cells = drawCells(spread(h + t.toULong() * 0x9e3779b97f4a7c15uL))
        if (spriteReads(cells)) break
    }
    return Sprite(cells, hue)
}

private fun drawCells(h: ULong): List<Int> {
    val out = MutableList(SPRITE_SIDE * SPRITE_SIDE) { 0 }
    var r = h
    for (y in 0 until SPRITE_SIDE) for (x in 0 until SPRITE_SIDE / 2) {
        r = spread(r)
        val on = (r % 100uL).toInt() < body[y * 4 + x]
        val cell = if (!on) 0 else if (((r shr 32) % 100uL).toInt() < 22) 2 else 1
        out[y * SPRITE_SIDE + x] = cell
        out[y * SPRITE_SIDE + SPRITE_SIDE - 1 - x] = cell
    }
    return out
}

/** Whether [cells] read as a creature: neither thin nor solid, wide enough, tall, in one piece. */
private fun spriteReads(cells: List<Int>): Boolean {
    val n = SPRITE_SIDE
    val on = cells.count { it != 0 }
    if (on * 3 < n * n || on * 10 > n * n * 7) return false
    val rows = cells.chunked(n)
    if (rows.count { row -> row.any { it != 0 } && row.indexOfLast { it != 0 } - row.indexOfFirst { it != 0 } + 1 >= 4 } < 5) return false
    if (rows.take(2).flatten().all { it == 0 } || rows.takeLast(2).flatten().all { it == 0 }) return false
    return largestPart(cells) * 10 >= on * 9
}

private fun largestPart(cells: List<Int>): Int {
    val n = SPRITE_SIDE
    val seen = BooleanArray(n * n)
    fun part(i: Int): Int {
        if (seen[i] || cells[i] == 0) return 0
        seen[i] = true
        val x = i % n
        return 1 + (if (x > 0) part(i - 1) else 0) + (if (x + 1 < n) part(i + 1) else 0) +
            (if (i >= n) part(i - n) else 0) + (if (i + n < n * n) part(i + n) else 0)
    }
    return (0 until n * n).maxOf { part(it) }
}

val spriteNames = listOf(
    "Pip", "Juno", "Moss", "Fig", "Wren", "Otto", "Bean", "Kiwi",
    "Mochi", "Nori", "Pixel", "Tofu", "Biscuit", "Clover", "Dot", "Echo",
    "Fern", "Gizmo", "Hazel", "Iris", "Jojo", "Koda", "Lumen", "Miso",
    "Nova", "Olive", "Pebble", "Quill", "Rumi", "Sprout", "Tiki", "Umi",
    "Vega", "Waffle", "Yuzu", "Ziggy", "Basil", "Cosmo", "Dumpling", "Ember",
    "Flint", "Ginger", "Hopper", "Indigo", "Jasper", "Kumo", "Loki", "Maple",
    "Nimbus", "Orbit", "Pippin", "Rook", "Sable", "Taro", "Ubu", "Velvet",
    "Widget", "Yoyo", "Zest", "Acorn", "Bramble", "Cinder", "Dash", "Ollie",
)

fun spriteName(seed: ULong): String = spriteNames[(spread(seed xor 0x2545f4914f6cdd1duL) % 64uL).toInt()]

/** Words a readable name starts with (lib/sprite.blood's NAME_WORDS). */
val nameWords = listOf(
    "calm", "swift", "brave", "bright", "quiet", "lucky", "sunny", "misty",
    "tidy", "eager", "gentle", "jolly", "merry", "nimble", "plucky", "rosy",
    "snug", "steady", "sturdy", "witty", "zesty", "amber", "coral", "dusky",
    "frosty", "golden", "hazy", "lively", "mellow", "rapid", "silver", "keen",
)

/** A name [seed] gives that is a branch and a folder as it is ("calm-juno"): a new worktree's
 *  (readable_name in lib/sprite.blood). */
fun readableName(seed: ULong): String {
    val h = spread(seed xor 0x9e3779b97f4a7c15uL)
    return nameWords[(h % 32uL).toInt()] + "-" + spriteNames[((h / 32uL) % 64uL).toInt()].lowercase()
}

/** How many hues avatars have (kit/theme.blood's HUES_DARK and HUES_LIGHT). */
const val AVATAR_HUES = 8
