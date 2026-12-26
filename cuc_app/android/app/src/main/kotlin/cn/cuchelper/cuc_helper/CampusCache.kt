package cn.cuchelper.cuc_helper

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import java.io.File
import java.io.FileNotFoundException
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Serialized by CampusChannel. Session data is isolated from the Dart-visible snapshot. */
internal class CampusCache(context: Context, private val scope: Scope = Scope.DATA) {
    enum class Scope(val fileName: String, val limit: Int) {
        DATA("campus.v1", 16 * 1024 * 1024),
        SESSION("campus.session.v1", 256 * 1024)
    }

    companion object {
        private const val NONCE = 12
        private const val TAG = 16
        private const val TRANSFORMATION = "AES/GCM/NoPadding"
    }

    private val file = AtomicFile(File(context.noBackupFilesDir, scope.fileName))
    private val alias = "cn.cuchelper.${scope.fileName}"
    private fun store() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    private fun key(create: Boolean): SecretKey {
        val existing = store().getKey(alias, null) as? SecretKey
        if (existing != null) return existing
        check(create)
        val spec = KeyGenParameterSpec.Builder(
            alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        ).setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
            .apply { init(spec) }.generateKey()
    }

    fun write(value: String) {
        val bytes = value.toByteArray(Charsets.UTF_8)
        require(bytes.size <= scope.limit)
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, key(true))
        val nonce = cipher.iv
        require(nonce.size == NONCE)
        val encrypted = cipher.doFinal(bytes)
        val output = file.startWrite()
        try {
            output.write(nonce)
            output.write(encrypted)
            file.finishWrite(output)
        } catch (e: Exception) {
            file.failWrite(output)
            throw e
        }
    }

    fun read(): String? {
        val input = try { file.openRead() } catch (_: FileNotFoundException) { return null }
        val bytes = input.use {
            require(it.channel.size() in (NONCE + TAG).toLong()..(scope.limit + NONCE + TAG).toLong())
            it.readBytes()
        }
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.DECRYPT_MODE, key(false), GCMParameterSpec(TAG * 8, bytes, 0, NONCE))
        return cipher.doFinal(bytes, NONCE, bytes.size - NONCE).toString(Charsets.UTF_8)
    }

    fun clear() {
        file.delete()
        val keys = store()
        if (keys.containsAlias(alias)) keys.deleteEntry(alias)
        check(!file.baseFile.exists())
    }
}
