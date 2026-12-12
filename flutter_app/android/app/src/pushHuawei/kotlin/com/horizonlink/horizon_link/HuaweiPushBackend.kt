package com.horizonlink.horizon_link

import android.app.Activity
import android.os.Bundle
import com.huawei.hms.aaid.HmsInstanceId
import com.huawei.hms.push.HmsMessageService
import com.huawei.hms.push.HmsMessaging

class HuaweiPushBackend(activity: Activity) : ConfiguredPushBackend(activity) {
    override fun subscribe(done: (String) -> Unit) {
        PushRegistrationEvents.registration = { provider, status -> if (provider == "huawei") done(status) }
        // Automatic token initialization stays false; no SDK access before consent.
        Thread {
            try {
                val token = HmsInstanceId.getInstance(activity.applicationContext).getToken(BuildConfig.HUAWEI_PUSH_APP_ID, "HCM")
                if (!token.isNullOrBlank()) done("enabled")
                // Empty return completes through HmsMessageService.onNewToken.
            } catch (_: Exception) { done("error") }
        }.start()
    }
    override fun unsubscribe(done: (String) -> Unit) {
        PushRegistrationEvents.registration = null
        Thread {
            try {
                HmsMessaging.getInstance(activity.applicationContext).isAutoInitEnabled = false
                HmsInstanceId.getInstance(activity.applicationContext).deleteToken(BuildConfig.HUAWEI_PUSH_APP_ID, "HCM")
                done("disabled")
            } catch (_: Exception) { done("error") }
        }.start()
    }
}

class HorizonHmsMessageService : HmsMessageService() {
    override fun onNewToken(token: String, bundle: Bundle) {
        if (token.isNotBlank()) PushRegistrationEvents.registered("huawei", true)
    }
}
