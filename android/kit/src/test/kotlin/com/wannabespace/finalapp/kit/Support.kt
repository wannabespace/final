package com.wannabespace.finalapp.kit

import java.io.File
import java.nio.file.Files
import kotlin.test.assertTrue

/** What these tests hold, said when it does not. */
internal fun expect(ok: Boolean, said: String = "") = assertTrue(ok, said)

internal class MemoryShelf : Shelf {
    private val held = mutableMapOf<String, String>()
    override val keys: Collection<String> get() = held.keys
    override fun get(key: String): String? = held[key]
    override fun set(key: String, value: String?) { if (value == null) held.remove(key) else held[key] = value }
}

/** A new folder, gone when the tests end. */
internal fun folder(name: String): File = Files.createTempDirectory(name).toFile().also { Runtime.getRuntime().addShutdownHook(Thread { it.deleteRecursively() }) }

/** Runs [script] with this machine's sh, as a machine's would, and gives what it printed. */
internal fun sh(script: String, args: List<String> = emptyList(), home: File? = null): String {
    val b = ProcessBuilder(listOf("/bin/sh", "-c", script, "sh") + args).redirectError(ProcessBuilder.Redirect.DISCARD)
    if (home != null) b.environment()["HOME"] = home.path
    return b.start().inputStream.bufferedReader().readText()
}

/** A Blood string literal's text: \n, \", \\, and $$ for a dollar. */
internal fun blood(s: String): String = Regex("""\\(.)|\$\$""").replace(s) { m ->
    if (m.value == "\$\$") "\$" else if (m.groupValues[1] == "n") "\n" else m.groupValues[1]
}
