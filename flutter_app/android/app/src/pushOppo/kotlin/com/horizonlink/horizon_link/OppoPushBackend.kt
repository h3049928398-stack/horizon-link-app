package com.horizonlink.horizon_link

import android.app.Activity
import android.os.Handler
import android.os.Looper
import com.heytap.msp.push.HeytapPushManager
import com.heytap.msp.push.callback.ICallBackResultService

/** Official 4.0.0 callback shape. No concurrent SDK operations: callbacks lack request IDs. */
class OppoPushBackend(activity: Activity) : ConfiguredPushBackend(activity) {
    private val main = Handler(Looper.getMainLooper())
    private var initialized = false
    private var target = false
    private var active: Boolean? = null
    private var known: Boolean? = null
    private val waiting = mutableListOf<Pair<Boolean, (String) -> Unit>>()
    private val callback = object : ICallBackResultService {
        override fun onRegister(code: Int, id: String?, packageName: String?, miniPackageName: String?) {
            main.post { if (active == true) finish(code == 0 && !id.isNullOrBlank()) }
        }
        override fun onUnRegister(code: Int, packageName: String?, miniPackageName: String?) {
            main.post { if (active == false) finish(code == 0) }
        }
        override fun onError(code: Int, message: String?, packageName: String?, miniPackageName: String?) {
            main.post { if (active != null) finish(false) }
        }
        override fun onGetPushStatus(code: Int, status: Int) { }
        override fun onGetNotificationStatus(code: Int, status: Int) { }
        override fun onSetPushTime(code: Int, pushTime: String?) { }
    }
    private fun finish(success: Boolean) {
        val operation = active ?: return
        active = null
        known = if (success) operation else null
        val callbacks = waiting.filter { it.first == operation }
        waiting.removeAll { it.first == operation }
        callbacks.forEach { it.second(if (!success) "error" else if (operation) "enabled" else "disabled") }
        // A timed-out registration can finish after withdrawal. Its original callback
        // is preserved, then the queued unregister runs before any new registration.
        if (target != operation) pump()
    }
    private fun pump() {
        if (active != null) return
        if (known == target) {
            val callbacks = waiting.filter { it.first == target }
            waiting.removeAll { it.first == target }
            callbacks.forEach { it.second(if (target) "enabled" else "disabled") }
            return
        }
        active = target
        try {
            if (target) {
                if (!initialized) {
                    HeytapPushManager.init(activity.applicationContext, false)
                    initialized = true
                }
                if (!HeytapPushManager.isSupportPush(activity.applicationContext)) {
                    val callbacks = waiting.toList()
                    waiting.clear()
                    active = null
                    callbacks.forEach { it.second("unsupported") }
                    return
                }
                HeytapPushManager.register(activity.applicationContext, BuildConfig.OPPO_PUSH_APP_KEY, BuildConfig.OPPO_PUSH_APP_SECRET, callback)
            } else HeytapPushManager.unRegister()
        } catch (_: Exception) { finish(false) }
    }
    private fun request(enabled: Boolean, done: (String) -> Unit) {
        target = enabled
        waiting.add(enabled to done)
        pump()
    }
    override fun subscribe(done: (String) -> Unit) = request(true, done)
    override fun unsubscribe(done: (String) -> Unit) = request(false, done)
}
