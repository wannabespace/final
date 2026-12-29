package com.wannabespace.finalapp.kit

import java.io.File
import kotlin.test.Test

/** What a person reads says "agent" where the code says bot (AGENTS.md, Bots): no text of the app has the
 *  word. A text is a literal that is more than a lowercase key ("bot", "demo-bot"). */
class WordsTests {
    @Test fun noTextSaysBot() {
        val said = listOf("../app/src/main", "src/main").flatMap { File(it).walk().filter { f -> f.extension == "kt" || f.extension == "xml" } }.flatMap { f ->
            f.readLines().filter { !Regex("^\\s*(//|/?\\*)").containsMatchIn(it) }.flatMap { l ->
                val words = l.replace(Regex("\\$\\{[^{}]*(\\{[^{}]*\\}[^{}]*)*\\}|\\$\\w+"), "")
                Regex("\"([^\"]*)\"|>([^<]*)<").findAll(words).map { it.value }.filter { Regex("\\bBots?\\b|\\bbots?\\b(?=.* )|(?<= )bots?\\b").containsMatchIn(it) }.map { "${f.name}: $it" }
            }
        }
        expect(said.isEmpty(), said.joinToString("\n"))
    }
}
