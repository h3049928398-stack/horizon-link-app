package com.horizonlink.horizon_link

import android.app.Activity
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.content.pm.PackageManager
import android.util.Log
import com.vivo.push.PushClient
import com.vivo.push.PushConfig
import com.vivo.push.listener.IPushQueryActionListener
import io.flutter.plugin.common.MethodChannel

class VivoPushBridge(private val activity: Activity) : PushBackend {
    private companion object {
        const val ALL_USERS_TOPIC = "all_users"
        const val LOG_TAG = "HorizonVivoPush"
    }
    private val preferences = activity.getSharedPreferences("vivo_push", 0)
    private var consent = false
    private var initialized = false
    private var generation = 0
    private val handler = Handler(Looper.getMainLooper())

    private fun subscribeAfterRegistration(client: PushClient, operation: Int) {
        try {
            client.getRegId(object : IPushQueryActionListener {
                override fun onSuccess(regId: String?) {
                    handler.post {
                        if (operation != generation || !consent ||
                            !preferences.getBoolean("enabled", true) || regId.isNullOrBlank()
                        ) return@post
                        try {
                            if (client.topics?.contains(ALL_USERS_TOPIC) == true) return@post
                            client.setTopic(ALL_USERS_TOPIC) { code ->
                                if (code != 0) Log.w(LOG_TAG, "Topic subscription failed (code $code)")
                            }
                        } catch (_: Exception) {
                            Log.w(LOG_TAG, "Topic subscription could not be requested")
                        }
                    }
                }

                override fun onFail(code: Int?) {
                    Log.w(LOG_TAG, "Registration check failed (code $code)")
                }
            })
        } catch (_: Exception) {
            Log.w(LOG_TAG, "Registration could not be checked for topic subscription")
        }
    }

    override fun handle(method: String, value: Boolean?, result: MethodChannel.Result) {
        if (method != "setConsent" && method != "setEnabled") { result.notImplemented(); return }
        if (value == null) { result.error("ARGUMENT", "Expected Boolean", null); return }
        val operation = ++generation
        if (method == "setConsent") consent = value
        else preferences.edit().putBoolean("enabled", value).apply()
        val enabled = preferences.getBoolean("enabled", true)
        var complete = false
        fun reply(status: String) {
            handler.post {
                if (!complete) {
                    complete = true
                    result.success(mapOf("status" to status, "enabled" to enabled))
                }
            }
        }
        // SDK callbacks can arrive after timeout and after a newer decision.
        // Never let an old unregister overwrite a newer privacy agreement.
        fun revokeLocalPrivacy() {
            if (operation != generation || consent || !initialized) return
            try {
                PushClient.getInstance(activity.applicationContext)
                    .initialize(PushConfig.Builder().agreePrivacyStatement(false).build())
            } catch (_: Exception) { /* Still report failure, never fake success. */ }
        }
        handler.postDelayed({
            if (!complete) {
                revokeLocalPrivacy()
                reply("error")
            }
        }, 12000)
        val brand = Build.MANUFACTURER.lowercase()
        if (brand != "vivo" && brand != "iqoo") { reply("unsupported"); return }
        @Suppress("DEPRECATION")
        val metadata = activity.packageManager.getApplicationInfo(activity.packageName, PackageManager.GET_META_DATA).metaData
        if (metadata?.get("app_id")?.toString().isNullOrBlank() || metadata?.get("api_key")?.toString().isNullOrBlank()) {
            reply("unconfigured"); return
        }
        // This branch returns without touching the SDK before first consent.
        val previousSdk = activity.getSharedPreferences("notifications", 0).getBoolean("backendTouched", false)
        if (!consent && !initialized && !previousSdk) { reply("disabled"); return }
        try {
            val client = PushClient.getInstance(activity.applicationContext)
            // turnOffPush can restore the SDK's persisted initialization too.
            initialized = true
            if (consent) {
                client.initialize(PushConfig.Builder().agreePrivacyStatement(true).build())
            }
            if (consent && enabled) {
                if (!client.isSupport) { reply("unsupported"); return }
                client.turnOnPush { code -> handler.post {
                    if (operation != generation) {
                        if (!consent || !preferences.getBoolean("enabled", true)) {
                            // A registration that finished late must not undo opt-out.
                            client.turnOffPush { }
                        }
                    } else {
                        if (code == 0) subscribeAfterRegistration(client, operation)
                        reply(if (code == 0) "enabled" else "error")
                    }
                } }
            } else {
                client.turnOffPush { code -> handler.post {
                    if (operation != generation) return@post
                    if (!consent) {
                        client.deleteRegid { deletion -> handler.post {
                            if (operation != generation) return@post
                            revokeLocalPrivacy()
                            reply(if (code == 0 && deletion == 0) "disabled" else "error")
                        }
                        }
                    } else reply(if (code == 0) "disabled" else "error")
                }
                }
            }
        } catch (_: Exception) { revokeLocalPrivacy(); reply("error") }
    }
}
