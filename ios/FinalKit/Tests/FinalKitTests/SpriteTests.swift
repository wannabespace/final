import Testing
@testable import FinalKit

/// A new worktree's name from the same seeds as lib/sprite_tests.blood's.
@Test func readableNamesMatchTheMac() {
    #expect(readableName(0) == "zesty-maple" && readableName(1) == "eager-lumen" && readableName(42) == "bright-mochi" && readableName(2026) == "sunny-umi")
}

/// The same seeds as the Blood version draws (lib/sprite.blood on the bots branch, checked with blood test).
@Test func spritesMatchTheMac() {
    let gold: [(UInt64, String, UInt64, String)] = [
        (0, "0000000001111110021111202210012211122111011111101110011100011000", 7, "Rumi"),
        (1, "0000000000211200011221102111111200111100012112101101101100011000", 2, "Iris"),
        (2, "1000000101100110021001202111111201011010012112100001100000000000", 4, "Echo"),
        (42, "0000000002111120021111201210012101111110012002100000000000011000", 1, "Miso"),
        (1000, "0111111000211200021111200011110001100110012002100111111001000010", 4, "Widget"),
        (123456789, "0210012000211200002002000111111000011000001221000010010002100120", 1, "Nimbus"),
        (18446744073709551615, "0110011000122100002112000012210001111110001111002121121200000000", 7, "Cinder"),
    ]
    for (seed, cells, hue, name) in gold {
        let s = sprite(seed, hues: 8)
        #expect(s.cells.map(String.init).joined() == cells)
        #expect(s.hue == hue)
        #expect(spriteName(seed) == name)
        for y in 0..<spriteSide { for x in 0..<spriteSide { #expect(s.at(x, y) == s.at(spriteSide - 1 - x, y)) } }
    }
    var kinds = Set<[UInt8]>()
    for seed: UInt64 in 0..<200 { kinds.insert(sprite(seed, hues: 8).cells) }
    #expect(kinds.count == 200)
}
