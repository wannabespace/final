package com.wannabespace.finalapp.kit

import kotlin.test.Test

class SpriteTests {
    private data class Gold(val seed: ULong, val cells: String, val hue: Int, val name: String)

    // A new worktree's name from the same seeds as lib/sprite_tests.blood's.
    @Test fun readableNamesMatchTheMac() {
        expect(readableName(0uL) == "zesty-maple" && readableName(1uL) == "eager-lumen" && readableName(42uL) == "bright-mochi" && readableName(2026uL) == "sunny-umi")
    }

    // The same seeds as the Blood version draws (lib/sprite.blood on the bots branch, checked with blood test).
    @Test fun spritesMatchTheMac() {
        val gold = listOf(
            Gold(0uL, "0000000001111110021111202210012211122111011111101110011100011000", 7, "Rumi"),
            Gold(1uL, "0000000000211200011221102111111200111100012112101101101100011000", 2, "Iris"),
            Gold(2uL, "1000000101100110021001202111111201011010012112100001100000000000", 4, "Echo"),
            Gold(42uL, "0000000002111120021111201210012101111110012002100000000000011000", 1, "Miso"),
            Gold(1000uL, "0111111000211200021111200011110001100110012002100111111001000010", 4, "Widget"),
            Gold(123456789uL, "0210012000211200002002000111111000011000001221000010010002100120", 1, "Nimbus"),
            Gold(18446744073709551615uL, "0110011000122100002112000012210001111110001111002121121200000000", 7, "Cinder"),
        )
        for ((seed, cells, hue, name) in gold) {
            val s = sprite(seed, hues = 8)
            expect(s.cells.joinToString("") == cells)
            expect(s.hue == hue)
            expect(spriteName(seed) == name)
            for (y in 0..<SPRITE_SIDE) { for (x in 0..<SPRITE_SIDE) { expect(s.at(x, y) == s.at(SPRITE_SIDE - 1 - x, y)) } }
        }
        expect((0uL..199uL).map { sprite(it, hues = 8).cells }.toSet().size == 200)
    }
}
