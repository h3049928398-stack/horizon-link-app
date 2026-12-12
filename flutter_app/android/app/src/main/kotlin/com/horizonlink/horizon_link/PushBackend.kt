package com.horizonlink.horizon_link

import android.app.Activity
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel

interface PushBackend {
    fun handle(method: String, value: Boolean?, result: MethodChannel.Result)
}

/** Optional official adapters are compiled only after local SDK/config preparation. */
abstract class ConfiguredPushBackend(protected val activity: Activity) : PushBackend {
    private val main = Handler(Looper.getMainLooper())
    private val preferences = activity.getSharedPreferences("notifications", 0)
    private var consent = false
    private var touched = preferences.getBoolean("backendTouched", false)
    private var generation = 0
    protected abstract fun subscribe(done: (String) -> Unit)
    protected abstract fun unsubscribe(done: (String) -> Unit)
    override fun handle(method: String, value: Boolean?, result: MethodChannel.Result) {
        if (value == null) { result.error("ARGUMENT", "Expected Boolean", null); return }
        if (method == "setConsent") consent = value
        val enabled = preferences.getBoolean("enabled", true)
        val operation = ++generation
        var finished = false
        fun reply(status: String) { main.post {
            if (operation != generation) {
                if (status == "enabled" && (!consent || !preferences.getBoolean("enabled", true))) {
                    try { unsubscribe { } } catch (_: Exception) { }
                }
            } else if (!finished) {
                finished = true
                result.success(mapOf("status" to status, "enabled" to enabled))
            }
        } }
        if (!touched && !preferences.getBoolean("backendTouched", false) && (!consent || !enabled)) { reply("disabled"); return }
        main.postDelayed({ reply("error") }, 12000)
        try {
            if (consent && enabled) {
                touched = true
                subscribe(::reply)
            } else unsubscribe(::reply)
        } catch (_: Exception) { reply("error") }
    }
}

/** No token leaves the SDK. The callback contains only a registration outcome. */
object PushRegistrationEvents {
    var registration: ((String, String) -> Unit)? = null
    var notificationOpened: (() -> Unit)? = null
    fun registered(provider: String, successful: Boolean) {
        registration?.invoke(provider, if (successful) "enabled" else "error")
    }
}
