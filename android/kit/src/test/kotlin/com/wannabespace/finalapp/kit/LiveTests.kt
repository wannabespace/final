package com.wannabespace.finalapp.kit

import java.io.File
import java.nio.ByteBuffer
import java.util.Base64
import kotlin.test.Test
import kotlinx.coroutines.runBlocking

class LiveTests {
    private class Trust(val key: String?) : HostKeys {
        override fun known(host: String): String? = key
    }

    /** The seed of an OpenSSH private key file with no passphrase. */
    private fun fromOpenSSH(pem: String): DeviceKey {
        val raw = ByteBuffer.wrap(Base64.getMimeDecoder().decode(pem.lines().filter { !it.startsWith("-----") }.joinToString("")))
        fun part(b: ByteBuffer) = ByteArray(b.getInt()).also { b.get(it) }
        raw.position(15)
        repeat(3) { part(raw) }
        raw.getInt()
        part(raw)
        val secret = ByteBuffer.wrap(part(raw))
        secret.position(8)
        repeat(2) { part(secret) }
        return DeviceKey(part(secret).copyOf(32))
    }

    // A real machine, only when FINAL_LIVE_KEY names an OpenSSH key file and FINAL_LIVE_HOST an
    // address (ssh://user@host:port/path) whose server it may join.
    @Test fun joinsARealServer() {
        val key = fromOpenSSH(File(System.getenv("FINAL_LIVE_KEY") ?: return).readText())
        val r = Remote.of(System.getenv("FINAL_LIVE_HOST"))!!
        runBlocking {
            // The first connect learns the machine's key; the second trusts it.
            val new = runCatching { SSHConnection.connect(r.bare, r.port, r.user, key, Trust(null)) }.exceptionOrNull() as SSHFailure.NewHost
            val conn = SSHConnection.connect(r.bare, r.port, r.user, key, Trust(new.key))
            expect(!Script.output(conn.run(Script.command("uname -sm"))).isNullOrBlank())
            val ch = conn.open("bash -ls")
            ch.write(Script.attach)
            val buf = LineBuffer()
            var joined = false
            val lines = mutableListOf<String>()
            read@ for (b in ch.output) for (l in buf.take(b)) {
                if (!joined && l == Script.ATTACHED) {
                    joined = true
                    ch.write("hello\t${r.path}\nbuild\t0\n")
                    continue
                }
                if (joined) lines += l
                if (l.startsWith("build\t")) break@read
            }
            ch.close()
            conn.close()
            expect(joined && lines.any { it.startsWith("models\t") })
            val chats = mutableMapOf<String, Chat>()
            for (l in lines) {
                val f = fields(l, 2)
                if (f.size == 2 && f[0] != "models" && f[0] != "build") chats.getOrPut(f[0]) { Chat(f[0], r.path) }.applyRecord(f[1])
            }
            println("live: ${chats.size} chats, ${lines.size} lines")
        }
    }
}
