package com.horizonlink.horizon_link

import android.app.Activity
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

class NotificationBridge(private val activity: Activity) {
    private val preferences = activity.getSharedPreferences("notifications", 0)
    private val legacyPreferences = activity.getSharedPreferences("vivo_push", 0)
    // Older builds did not record SDK use. Existing notification preferences
    // require conservative cleanup on withdrawal, never on a first refusal.
    private var backendMayHaveState = preferences.getBoolean(
        "backendTouched", preferences.contains("enabled") || legacyPreferences.contains("enabled")
    )
    private var status = "idle"
    private var permissionResult: MethodChannel.Result? = null
    private var consent = false
    private var backendStarted = false
    private val backend: PushBackend? by lazy {
        val name = when (Build.MANUFACTURER.lowercase(Locale.ROOT)) {
            "vivo", "iqoo" -> "VivoPushBridge"
            "xiaomi", "redmi", "poco" -> "XiaomiPushBackend"
            "huawei" -> "HuaweiPushBackend"
            "honor" -> "HonorPushBackend"
            "oppo", "oneplus", "realme" -> "OppoPushBackend"
            else -> return@lazy null
        }
        try {
            Class.forName("com.horizonlink.horizon_link.$name")
                .getConstructor(Activity::class.java).newInstance(activity) as PushBackend
        } catch (_: ReflectiveOperationException) { null }
    }
    init {
        // Save false too: a fresh refusal must remain SDK-free after restart.
        if (!preferences.contains("backendTouched")) {
            preferences.edit().putBoolean("backendTouched", backendMayHaveState).apply()
        }
        if (!preferences.contains("enabled")) {
            preferences.edit().putBoolean("enabled", legacyPreferences.getBoolean("enabled", true)).apply()
        }
    }
    private fun snapshot(): Map<String, Any> = mapOf(
        "enabled" to preferences.getBoolean("enabled", true),
        "systemEnabled" to activity.getSystemService(NotificationManager::class.java).areNotificationsEnabled(),
        "status" to status,
    )
    private fun systemEnabled() = activity.getSystemService(NotificationManager::class.java).areNotificationsEnabled()
    private fun persistEnabled(enabled: Boolean) {
        preferences.edit().putBoolean("enabled", enabled).apply()
        // Preserve the vivo adapter's existing preference when changing providers.
        activity.getSharedPreferences("vivo_push", 0).edit().putBoolean("enabled", enabled).apply()
    }
    private val ignoredResult = object : MethodChannel.Result {
        override fun success(data: Any?) { }
        override fun error(code: String, message: String?, details: Any?) { }
        override fun notImplemented() { }
    }
    private fun syncSystemDisabled() {
        if (!systemEnabled()) {
            persistEnabled(false)
            if (backendStarted) backend?.handle("setEnabled", false, ignoredResult)
            status = "disabled"
        }
    }
    private fun requestPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= 33 && activity.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            if (permissionResult != null) { result.error("BUSY", "Permission request pending", null); return }
            permissionResult = result
            activity.requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 4103)
        } else {
            syncSystemDisabled()
            result.success(snapshot())
        }
    }
    fun handle(method: String, value: Boolean?, result: MethodChannel.Result) {
        when (method) {
            "initializePermission" -> {
                // This entry is called only after privacy agreement, before any SDK.
                val first = !preferences.getBoolean("automaticPermissionChecked", false)
                if (first) preferences.edit().putBoolean("automaticPermissionChecked", true).apply()
                if (first && preferences.getBoolean("enabled", true)) requestPermission(result)
                else { syncSystemDisabled(); result.success(snapshot()) }
            }
            "getState" -> { syncSystemDisabled(); result.success(snapshot()) }
            "openSettings" -> {
                val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${activity.packageName}"))
                val intent = if (Build.VERSION.SDK_INT >= 26) {
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
                } else fallback
                try { activity.startActivity(intent); result.success(snapshot()) }
                catch (_: ActivityNotFoundException) {
                    try { activity.startActivity(fallback); result.success(snapshot()) }
                    catch (_: ActivityNotFoundException) { result.error("SETTINGS", "Notification settings unavailable", null) }
                }
            }
            "requestPermission" -> {
                requestPermission(result)
            }
            "setConsent", "setEnabled" -> {
                if (value == null) { result.error("ARGUMENT", "Expected Boolean", null); return }
                if (method == "setConsent") consent = value
                else persistEnabled(value && systemEnabled())
                val shouldStart = consent && preferences.getBoolean("enabled", true) && systemEnabled()
                val needsCleanup = method == "setConsent" && !consent && backendMayHaveState
                if (!backendStarted && !shouldStart && !needsCleanup) {
                    status = "disabled"
                    result.success(snapshot())
                    return
                }
                val delegate = backend
                if (delegate == null) {
                    status = if (Build.MANUFACTURER.lowercase(Locale.ROOT) in setOf("xiaomi", "redmi", "poco", "huawei", "honor", "oppo", "oneplus", "realme")) "unconfigured" else "unsupported"
                    result.success(snapshot())
                    return
                }
                val firstStart = !backendStarted
                backendStarted = true
                backendMayHaveState = true
                preferences.edit().putBoolean("backendTouched", true).apply()
                // Enabling after an initial denial must also pass privacy consent.
                delegate.handle(if (firstStart) "setConsent" else method, if (firstStart) consent else if (method == "setEnabled") preferences.getBoolean("enabled", false) else value, object : MethodChannel.Result {
                    override fun success(data: Any?) {
                        status = (data as? Map<*, *>)?.get("status") as? String ?: "error"
                        result.success(snapshot())
                    }
                    override fun error(code: String, message: String?, details: Any?) { result.error(code, message, null) }
                    override fun notImplemented() { result.notImplemented() }
                })
            }
            else -> result.notImplemented()
        }
    }
    fun onPermissionsResult(requestCode: Int) {
        if (requestCode != 4103) return
        val result = permissionResult
        permissionResult = null
        syncSystemDisabled()
        result?.success(snapshot())
    }
    fun dispose() {
        permissionResult?.error("CLOSED", "Activity closed", null)
        permissionResult = null
    }
}
