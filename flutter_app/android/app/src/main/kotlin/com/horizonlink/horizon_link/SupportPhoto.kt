package com.horizonlink.horizon_link

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class SupportPhoto(private val activity: Activity) {
    private val resolver = activity.contentResolver
    private var pending: Pair<ByteArray, MethodChannel.Result>? = null
    private val request = 4103

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "save") return result.notImplemented()
        val bytes = call.arguments as? ByteArray ?: return result.success("failed")
        if (pending != null) return result.success("failed")
        val name = "Horizon-Link-${System.currentTimeMillis()}.jpg"
        if (Build.VERSION.SDK_INT < 29) {
            // Use the system picker on older releases without storage permissions.
            pending = bytes to result
            try {
                activity.startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "image/jpeg"
                    putExtra(Intent.EXTRA_TITLE, name)
                }, request)
            } catch (_: Exception) {
                pending = null
                result.success("failed")
            }
            return
        }
        write(result) {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, name)
                put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
                put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/Horizon Link")
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
            val uri = checkNotNull(resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values))
            try {
                save(uri, bytes)
                values.clear()
                values.put(MediaStore.Images.Media.IS_PENDING, 0)
                check(resolver.update(uri, values, null, null) == 1)
                "saved"
            } catch (error: Exception) {
                resolver.delete(uri, null, null)
                throw error
            }
        }
    }

    fun onResult(code: Int, resultCode: Int, data: Intent?) {
        if (code != request) return
        val (bytes, result) = pending ?: return
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) return result.success("cancelled")
        write(result) {
            save(uri, bytes)
            "file"
        }
    }

    private fun save(uri: Uri, bytes: ByteArray) {
        checkNotNull(resolver.openOutputStream(uri)).use { it.write(bytes) }
    }

    private fun write(result: MethodChannel.Result, action: () -> String) {
        Thread {
            val status = try { action() } catch (_: Exception) { "failed" }
            activity.runOnUiThread { result.success(status) }
        }.start()
    }
}
