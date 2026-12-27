package com.horizonlink.horizon_link

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

internal object WorkshopSession {
    private const val alias = "horizon_link_workshop_session_v1"
    private const val ivSize = 12

    fun register(context: Context, messenger: BinaryMessenger) {
        val file = AtomicFile(File(context.noBackupFilesDir, alias))
        MethodChannel(messenger, "horizon_link/workshop_session").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "read" -> {
                        if (!file.baseFile.exists()) {
                            result.success(null)
                        } else {
                            val bytes = file.readFully()
                            require(bytes.size >= ivSize + 16)
                            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                            cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes.copyOf(ivSize)))
                            result.success(cipher.doFinal(bytes, ivSize, bytes.size - ivSize).decodeToString())
                        }
                    }
                    "write" -> {
                        val input = requireNotNull(call.arguments as? String)
                        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                        cipher.init(Cipher.ENCRYPT_MODE, key())
                        require(cipher.iv.size == ivSize)
                        val bytes = cipher.iv + cipher.doFinal(input.encodeToByteArray())
                        val stream = file.startWrite()
                        try {
                            stream.write(bytes)
                            file.finishWrite(stream)
                        } catch (error: Exception) {
                            file.failWrite(stream)
                            throw error
                        }
                        result.success(null)
                    }
                    "delete" -> {
                        file.delete()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                result.error("storage", null, null)
            }
        }
    }

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build())
        }.generateKey()
    }
}
