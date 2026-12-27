package com.horizonlink.horizon_link

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.app.Activity
import android.content.Intent
import android.os.Build
import android.provider.MediaStore
import android.view.WindowManager
import android.widget.Toast

class MainActivity : FlutterActivity() {
    private val supportPhoto by lazy { SupportPhoto(this) }
    private var carrier: CarrierLogin? = null
    private var updates: AppUpdateBridge? = null
    private var materialControls: MaterialControls? = null
    private var vivoChannel: MethodChannel? = null
    private var notifications: NotificationBridge? = null
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.hasExtra("vivo_push_messageId") || intent.action == "com.horizonlink.horizon_link.PUSH_HOME") {
            vivoChannel?.invokeMethod("notificationOpened", null)
        }
    }
    private var dashboardToast: Toast? = null
    private var pending: MethodChannel.Result? = null
    private var imageLimit: Int? = null
    private var exportText: String? = null
    private val documentRequest = 4102
    private val limit = 64 * 1024 * 1024

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "horizon_link/support_photo")
            .setMethodCallHandler(supportPhoto::handle)
        WorkshopSession.register(this, flutterEngine.dartExecutor.binaryMessenger)
        carrier = CarrierLogin(this, flutterEngine.dartExecutor.binaryMessenger)
        val updateBridge = AppUpdateBridge(this)
        updates = updateBridge
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "horizon_link/app_update")
            .setMethodCallHandler(updateBridge::handle)
        materialControls = MaterialControls(this, flutterEngine)
        notifications = NotificationBridge(this)
        vivoChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "horizon_link/vivo_push")
        vivoChannel?.setMethodCallHandler { call, result -> notifications?.handle(call.method, call.arguments as? Boolean, result) }
        PushRegistrationEvents.notificationOpened = { runOnUiThread { vivoChannel?.invokeMethod("notificationOpened", null) } }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "horizon_link/dashboard_display")
            .setMethodCallHandler { call, result ->
                val awake = call.arguments as? Boolean
                when {
                    call.method != "setAwake" -> result.notImplemented()
                    awake == null -> result.error("ARGUMENT", "Expected a Boolean", null)
                    else -> {
                        val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                        if (awake) window.addFlags(flag) else window.clearFlags(flag)
                        result.success(null)
                    }
                }
            }
        val dashboardChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "horizon_link/dashboard")
        dashboardChannel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "showFullscreenHint" -> {
                        val text = call.argument<String>("text")
                        if (text.isNullOrBlank() || text.length > 120) {
                            result.error("TEXT", "Invalid fullscreen hint", null)
                        } else {
                            dashboardToast?.cancel()
                            // Standard system text Toast: Android controls position/style.
                            dashboardToast = Toast.makeText(this, text, Toast.LENGTH_LONG)
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                                dashboardToast?.addCallback(object : Toast.Callback() {
                                    override fun onToastHidden() {
                                        if (!isFinishing && !isDestroyed) {
                                            dashboardChannel.invokeMethod("fullscreenHintHidden", null)
                                        }
                                    }
                                })
                            }
                            dashboardToast?.show()
                            result.success(null)
                        }
                    }
                    "cancelFullscreenHint" -> {
                        dashboardToast?.cancel()
                        dashboardToast = null
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "horizon_link/documents")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "version" -> {
                        val info = packageManager.getPackageInfo(packageName, 0)
                        val code = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else @Suppress("DEPRECATION") info.versionCode.toLong()
                        result.success("${info.versionName}+$code")
                    }
                    "export", "import", "workshopImage" -> {
                        if (pending != null) {
                            result.error("BUSY", "A document operation is already open", null)
                        } else {
                            val text = call.argument<String>("text")
                            if (call.method == "export" && (text == null || text.toByteArray(Charsets.UTF_8).size > limit)) {
                                result.error("SIZE", "Backup is missing or exceeds 64 MiB", null)
                            } else {
                                imageLimit = if (call.method == "workshopImage") call.argument<Int>("maxBytes") else null
                                pending = result
                                exportText = if (call.method == "export") text else null
                                try {
                                    val intent = when {
                                        imageLimit != null -> photoPicker()
                                        text != null -> Intent(Intent.ACTION_CREATE_DOCUMENT)
                                            .addCategory(Intent.CATEGORY_OPENABLE)
                                            .setType("application/json")
                                            .putExtra(Intent.EXTRA_TITLE, "Horizon-Link-backup.json")
                                        else -> Intent(Intent.ACTION_OPEN_DOCUMENT)
                                            .addCategory(Intent.CATEGORY_OPENABLE)
                                            .setType("*/*")
                                    }
                                    @Suppress("DEPRECATION")
                                    startActivityForResult(intent, documentRequest)
                                } catch (_: Exception) {
                                    pending = null
                                    exportText = null
                                    result.error("PICKER", "No document provider available", null)
                                }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun photoPicker(): Intent {
        if (Build.VERSION.SDK_INT >= 33) {
            return Intent(MediaStore.ACTION_PICK_IMAGES).setType("image/*")
        }
        return Intent(Intent.ACTION_PICK, MediaStore.Images.Media.EXTERNAL_CONTENT_URI)
    }

    override fun onDestroy() {
        carrier?.dispose()
        carrier = null
        updates?.close()
        materialControls?.dispose()
        notifications?.dispose()
        PushRegistrationEvents.notificationOpened = null
        dashboardToast?.cancel()
        dashboardToast = null
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        notifications?.onPermissionsResult(requestCode)
    }

    @Deprecated("Activity result bridge for Flutter host")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        supportPhoto.onResult(requestCode, resultCode, data)
        if (requestCode != documentRequest) return
        val callback = pending ?: return
        val text = exportText
        val imageBytes = imageLimit
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            pending = null
            exportText = null
            callback.success(null)
            return
        }
        Thread {
            try {
                val answer: Any = if (text != null) {
                    val bytes = text.toByteArray(Charsets.UTF_8)
                    (contentResolver.openOutputStream(uri, "wt") ?: error("No output stream")).use {
                        it.write(bytes)
                        it.flush()
                    }
                    // Read back the selected file: don't call a partial write a backup.
                    val verified = (contentResolver.openInputStream(uri) ?: error("Cannot verify backup")).use { input ->
                        val output = java.io.ByteArrayOutputStream()
                        val buffer = ByteArray(8192)
                        while (true) {
                            val count = input.read(buffer)
                            if (count < 0) break
                            if (output.size() + count > limit) error("Backup too large")
                            output.write(buffer, 0, count)
                        }
                        output.toByteArray()
                    }
                    check(bytes.contentEquals(verified)) { "Backup verification failed" }
                    true
                } else {
                    (contentResolver.openInputStream(uri) ?: error("No input stream")).use { input ->
                        val output = java.io.ByteArrayOutputStream()
                        val buffer = ByteArray(8192)
                        while (true) {
                            val count = input.read(buffer)
                            if (count < 0) break
                            if (output.size() + count > (imageBytes ?: limit)) error("File too large")
                            output.write(buffer, 0, count)
                        }
                        if (imageBytes != null) output.toByteArray() else Charsets.UTF_8.newDecoder().decode(java.nio.ByteBuffer.wrap(output.toByteArray())).toString()
                    }
                }
                runOnUiThread {
                    pending = null
                    exportText = null
                    callback.success(answer)
                }
            } catch (_: Exception) {
                runOnUiThread {
                    pending = null
                    exportText = null
                    callback.error("DOCUMENT_IO", "Could not read, write or verify the backup", null)
                }
            }
        }.start()
    }
}
