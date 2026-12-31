package com.wannabespace.finalapp

import android.app.Application
import android.content.SharedPreferences
import android.os.Build
import android.provider.Settings
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import com.wannabespace.finalapp.kit.Kept
import com.wannabespace.finalapp.kit.KeyStore
import com.wannabespace.finalapp.kit.Shelf
import com.wannabespace.finalapp.kit.Vault
import com.wannabespace.finalapp.kit.Watched
import com.wannabespace.finalapp.kit.dropImages
import com.wannabespace.finalapp.kit.pruneCopies
import java.io.File
import java.security.GeneralSecurityException
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import kotlin.concurrent.thread

/** The app: its small stores set up before any screen or background check asks for them. */
class FinalApp : Application() {
    override fun onCreate() {
        super.onCreate()
        Watched.marks = ::Drawn
        val prefs = getSharedPreferences("final", MODE_PRIVATE)
        Kept.shelf = Prefs(prefs)
        Kept.deviceName = Settings.Global.getString(contentResolver, Settings.Global.DEVICE_NAME) ?: Build.MODEL
        Kept.version = packageManager.getPackageInfo(packageName, 0).versionName ?: ""
        Kept.images = File(filesDir, "images").apply { mkdirs() }
        Kept.waiting = File(filesDir, "unsent")
        Kept.copies = File(cacheDir, "copies").apply { mkdirs() }
        KeyStore.vault = Sealed(prefs)
        Face.load(assets)
        AppModel.start(this)
        // The copies brought from machines are kept under their most as the app opens, too.
        thread {
            pruneCopies(Kept.copies)
            Kept.dropImages()
        }
    }
}

/** What was drawn with one of the kit's objects, as Compose keeps it. */
private class Drawn : Watched.Mark {
    private var changes by mutableIntStateOf(0)
    private var count = 0
    override fun read() { changes }
    override fun changed() { changes = ++count }
}

/** The kit's small things, in the app's preferences. */
private class Prefs(private val prefs: SharedPreferences) : Shelf {
    override val keys: Collection<String> get() = prefs.all.keys
    override fun get(key: String): String? = prefs.getString(key, null)
    override fun set(key: String, value: String?) = prefs.edit().putString(key, value).apply()
}

/** The ssh key's seed, sealed by an AES key the Android Keystore made and never gives out: what the
 *  preferences hold is of no use off this device. */
private class Sealed(private val prefs: SharedPreferences) : Vault {
    private fun seal(): SecretKey {
        val store = java.security.KeyStore.getInstance(STORE).apply { load(null) }
        (store.getKey(NAME, null) as? SecretKey)?.let { return it }
        val made = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, STORE)
        made.init(
            KeyGenParameterSpec.Builder(NAME, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).setKeySize(256).build(),
        )
        return made.generateKey()
    }

    override fun load(): ByteArray? {
        val kept = Base64.getDecoder().decode(prefs.getString(NAME, null) ?: return null)
        return try {
            val c = Cipher.getInstance(CIPHER)
            c.init(Cipher.DECRYPT_MODE, seal(), GCMParameterSpec(128, kept, 0, NONCE))
            c.doFinal(kept, NONCE, kept.size - NONCE)
        } catch (e: GeneralSecurityException) {
            // Its seal is gone (the Keystore was cleared): the device makes a new key.
            null
        }
    }

    override fun save(seed: ByteArray) {
        val c = Cipher.getInstance(CIPHER)
        c.init(Cipher.ENCRYPT_MODE, seal())
        prefs.edit().putString(NAME, Base64.getEncoder().encodeToString(c.iv + c.doFinal(seed))).apply()
    }

    private companion object {
        const val STORE = "AndroidKeyStore"
        const val NAME = "ssh.key"
        const val CIPHER = "AES/GCM/NoPadding"
        const val NONCE = 12
    }
}
