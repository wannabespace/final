package com.wannabespace.finalapp.kit

import com.jcraft.jsch.ChannelExec
import com.jcraft.jsch.HostKey
import com.jcraft.jsch.HostKeyRepository
import com.jcraft.jsch.Identity
import com.jcraft.jsch.JSch
import com.jcraft.jsch.Session
import com.jcraft.jsch.UserInfo
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.OutputStream
import java.net.UnknownHostException
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.channels.ReceiveChannel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.bouncycastle.crypto.params.Ed25519PrivateKeyParameters
import org.bouncycastle.crypto.signers.Ed25519Signer

/** Why the ssh link failed, in words [trouble] reads. */
sealed class SSHFailure(message: String) : Exception(message) {
    /** The machine's key is not known yet: the person trusts it once. */
    class NewHost(val fingerprint: String, val key: String) : SSHFailure("is new to this phone")
    class ChangedHost(val fingerprint: String) : SSHFailure("host key has changed")
    class Refused : SSHFailure("permission denied (publickey)")
    class Other(message: String) : SSHFailure(message)
}

/** What the app knows of machines' keys: trust on first use, a changed key refused. */
interface HostKeys {
    fun known(host: String): String?
}

private fun base64(b: ByteArray): String = Base64.getEncoder().encodeToString(b)

/** The SHA-256 fingerprint of an OpenSSH public key line, as ssh prints it. */
fun fingerprint(openSSH: String): String {
    val raw = unbase64(openSSH.split(' ').getOrElse(1) { "" })
    return if (raw == null || raw.isEmpty()) "" else "SHA256:" + base64(MessageDigest.getInstance("SHA-256").digest(raw)).trimEnd('=')
}

/** ssh's string: its length in four bytes, then itself. */
private fun sshString(b: ByteArray): ByteArray = byteArrayOf((b.size shr 24).toByte(), (b.size shr 16).toByte(), (b.size shr 8).toByte(), b.size.toByte()) + b

/** An Ed25519 key made on this device from its 32-byte [seed]. */
class DeviceKey(val seed: ByteArray) {
    private val secret = Ed25519PrivateKeyParameters(seed, 0)

    /** Its public half as ssh sends it. */
    val blob: ByteArray = sshString(TYPE.toByteArray()) + sshString(secret.generatePublicKey().encoded)

    /** Its public half as an authorized_keys line. */
    fun line(comment: String): String = "$TYPE ${base64(blob)} $comment"

    fun sign(data: ByteArray): ByteArray {
        val signer = Ed25519Signer()
        signer.init(true, secret)
        signer.update(data, 0, data.size)
        return sshString(TYPE.toByteArray()) + sshString(signer.generateSignature())
    }

    companion object {
        const val TYPE = "ssh-ed25519"
        fun make(): DeviceKey = DeviceKey(ByteArray(32).also { SecureRandom().nextBytes(it) })
    }
}

/** The key as the ssh library asks for it, its secret never handed over. */
private class KeyIdentity(private val key: DeviceKey) : Identity {
    override fun setPassphrase(passphrase: ByteArray?): Boolean = true
    override fun getPublicKeyBlob(): ByteArray = key.blob
    override fun getSignature(data: ByteArray): ByteArray = key.sign(data)
    override fun getAlgName(): String = DeviceKey.TYPE
    override fun getName(): String = "final"
    override fun isEncrypted(): Boolean = false
    override fun clear() {}
}

/** Checks the machine's key against those trusted, and keeps what it found for the failure's words. */
private class HostCheck(private val id: String, private val keys: HostKeys) : HostKeyRepository {
    var failure: SSHFailure? = null

    override fun check(host: String?, key: ByteArray): Int {
        val type = String(key, 4, key[3].toInt(), Charsets.US_ASCII)
        val line = "$type ${base64(key)}"
        val known = keys.known(id)
        if (known == line) return HostKeyRepository.OK
        failure = if (known == null) SSHFailure.NewHost(fingerprint(line), line) else SSHFailure.ChangedHost(fingerprint(line))
        return if (known == null) HostKeyRepository.NOT_INCLUDED else HostKeyRepository.CHANGED
    }

    /** The key trusted, so a machine with several is asked for that kind. */
    override fun getHostKey(): Array<HostKey> {
        val raw = unbase64((keys.known(id) ?: "").substringAfter(' ', ""))
        return if (raw == null || raw.isEmpty()) emptyArray() else arrayOf(HostKey(id, raw))
    }

    override fun getHostKey(host: String?, type: String?): Array<HostKey> = getHostKey()
    override fun getKnownHostsRepositoryID(): String = "final"
    override fun add(hostkey: HostKey?, ui: UserInfo?) {}
    override fun remove(host: String?, type: String?) {}
    override fun remove(host: String?, type: String?, key: ByteArray?) {}
}

/** A command running on the machine: its output as it comes (closed at its end), and its input. */
interface Exec {
    val output: ReceiveChannel<ByteArray>
    fun write(text: String)
    fun close()
}

/** All a command printed once it ends, up to [most] bytes (8 MB). */
suspend fun collect(ch: Exec, most: Int = 8_000_000): String {
    val bytes = ByteArrayOutputStream()
    try {
        for (b in ch.output) if (bytes.size() < most) bytes.write(b, 0, b.size)
    } finally {
        ch.close()
    }
    return String(bytes.toByteArray(), Charsets.UTF_8)
}

private val network = CoroutineScope(SupervisorJob() + Dispatchers.IO)

/** One channel on a connection: a command running on the machine. The library hands its output over
 *  as it comes; what is written waits its turn off the caller's thread. */
private class SSHChannel(private val ch: ChannelExec) : Exec {
    private val came = Channel<ByteArray>(Channel.UNLIMITED)
    private val pending = Channel<String>(Channel.UNLIMITED)
    override val output: ReceiveChannel<ByteArray> get() = came

    private val sink = object : OutputStream() {
        override fun write(b: Int) { came.trySend(byteArrayOf(b.toByte())) }
        override fun write(b: ByteArray, off: Int, len: Int) { came.trySend(b.copyOfRange(off, off + len)) }
        override fun close() { came.close() }
    }

    fun start(command: String) {
        ch.setCommand(command)
        ch.setOutputStream(sink)
        ch.setErrStream(sink)
        val input = ch.outputStream
        ch.connect(CONNECT_MS)
        network.launch {
            try {
                for (text in pending) {
                    input.write(text.toByteArray())
                    input.flush()
                }
            } catch (e: IOException) {
                // The channel is gone: its output has ended, which is what the reader hears.
            }
        }
    }

    override fun write(text: String) { pending.trySend(text) }

    override fun close() {
        pending.close()
        network.launch { ch.disconnect() }
    }
}

private const val CONNECT_MS = 10_000

private fun failure(e: Exception): SSHFailure {
    val said = e.message ?: e.toString()
    return when {
        e.cause is UnknownHostException -> SSHFailure.Other("could not resolve the name")
        said.startsWith("Auth fail") || said.startsWith("Auth cancel") -> SSHFailure.Refused()
        else -> SSHFailure.Other(said)
    }
}

/** A connection to a machine over ssh, with the device's key. Channels on it run commands. */
class SSHConnection private constructor(private val session: Session) {
    val isActive: Boolean get() = session.isConnected

    /** Opens a channel running [command] (an exec request; the login shell runs it). */
    suspend fun open(command: String): Exec = withContext(Dispatchers.IO) {
        try {
            SSHChannel(session.openChannel("exec") as ChannelExec).also { it.start(command) }
        } catch (e: Exception) {
            throw failure(e)
        }
    }

    /** Runs [command] and gives all it printed once it ends, up to 8 MB. */
    suspend fun run(command: String): String = collect(open(command))

    fun close() { network.launch { session.disconnect() } }

    companion object {
        /** Connects to [host]:[port] as [user], checking the machine's key against [keys]. */
        suspend fun connect(host: String, port: Int, user: String, key: DeviceKey, keys: HostKeys): SSHConnection = withContext(Dispatchers.IO) {
            val jsch = JSch()
            jsch.addIdentity(KeyIdentity(key), null)
            val session = jsch.getSession(user, host, port)
            val check = HostCheck(hostID(host, port), keys)
            session.setHostKeyRepository(check)
            session.setConfig("StrictHostKeyChecking", "yes")
            session.setConfig("PreferredAuthentications", "publickey")
            // A machine is trusted by its key alone, never by a certificate.
            session.setConfig("server_host_key", "ssh-ed25519,ecdsa-sha2-nistp256,ecdsa-sha2-nistp384,ecdsa-sha2-nistp521,rsa-sha2-512,rsa-sha2-256")
            session.setDaemonThread(true)
            // A phone changes networks: a link that no longer answers is known within a minute.
            session.setServerAliveInterval(30_000)
            try {
                session.connect(CONNECT_MS)
            } catch (e: Exception) {
                session.disconnect()
                throw check.failure ?: failure(e)
            }
            SSHConnection(session)
        }
    }
}
