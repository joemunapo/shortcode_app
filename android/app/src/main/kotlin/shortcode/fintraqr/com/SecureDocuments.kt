package shortcode.fintraqr.com

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import java.io.File
import java.security.GeneralSecurityException
import java.security.KeyStore
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Small named documents encrypted with AES-256-GCM. The key is created inside
 * Android Keystore and cannot be exported. The files sit in the no-backup
 * folder, so cloud backup and device transfer never see them.
 */
class SecureDocuments(context: Context) {
    private val folder = File(context.noBackupFilesDir, "ledger")

    fun readAll(): Map<String, String> {
        val files = folder.listFiles { file -> file.name.endsWith(SUFFIX) }
        if (files.isNullOrEmpty()) return emptyMap()

        val key = key()
        val documents = mutableMapOf<String, String>()
        for (file in files) {
            val name = file.name.removeSuffix(SUFFIX)
            try {
                documents[name] = decrypt(key, name, AtomicFile(file).readFully())
            } catch (_: AEADBadTagException) {
                setAside(file, documents)
            } catch (_: IllegalArgumentException) {
                setAside(file, documents)
            }
        }
        return documents
    }

    fun write(name: String, value: String?) {
        require(NAME.matches(name)) { "Invalid document name" }
        val file = AtomicFile(File(folder, name + SUFFIX))
        if (value == null) {
            file.delete()
            return
        }

        folder.mkdirs()
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, key())
        // Ties the content to its name, so files cannot be swapped around.
        cipher.updateAAD(name.toByteArray())
        val sealed = cipher.iv + cipher.doFinal(value.toByteArray())

        val stream = file.startWrite()
        try {
            stream.write(sealed)
            file.finishWrite(stream)
        } catch (error: Exception) {
            file.failWrite(stream)
            throw error
        }
    }

    fun deleteAll() {
        if (folder.exists() && !folder.deleteRecursively()) {
            throw GeneralSecurityException("Could not delete local records")
        }
    }

    private fun setAside(file: File, documents: MutableMap<String, String>) {
        file.renameTo(File(folder, "${file.name}.damaged-${System.currentTimeMillis()}"))
        documents[DAMAGED_MARKER] = ""
    }

    private fun decrypt(key: SecretKey, name: String, sealed: ByteArray): String {
        require(sealed.size > IV_BYTES) { "Document is too short" }
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(
            Cipher.DECRYPT_MODE,
            key,
            GCMParameterSpec(TAG_BITS, sealed, 0, IV_BYTES),
        )
        cipher.updateAAD(name.toByteArray())
        return String(cipher.doFinal(sealed, IV_BYTES, sealed.size - IV_BYTES))
    }

    private fun key(): SecretKey {
        val store = KeyStore.getInstance(PROVIDER).apply { load(null) }
        (store.getKey(KEY_ALIAS, null) as SecretKey?)?.let { return it }

        val spec = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, PROVIDER)
            .apply { init(spec) }
            .generateKey()
    }

    private companion object {
        const val PROVIDER = "AndroidKeyStore"
        const val KEY_ALIAS = "shortcode_ledger"
        const val TRANSFORMATION = "AES/GCM/NoPadding"
        const val IV_BYTES = 12
        const val TAG_BITS = 128
        const val SUFFIX = ".bin"
        const val DAMAGED_MARKER = "!damaged"
        val NAME = Regex("[a-z0-9-]{1,64}")
    }
}
