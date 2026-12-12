package com.horizonlink.horizon_link

import android.app.Activity
import android.content.Context
import com.xiaomi.mipush.sdk.MiPushClient
import com.xiaomi.mipush.sdk.PushMessageReceiver
import com.xiaomi.mipush.sdk.MiPushCommandMessage
import com.xiaomi.mipush.sdk.MiPushMessage

class XiaomiPushBackend(activity: Activity) : ConfiguredPushBackend(activity) {
    override fun subscribe(done: (String) -> Unit) {
        PushRegistrationEvents.registration = { provider, status -> if (provider == "xiaomi") done(status) }
        MiPushClient.registerPush(activity.applicationContext, BuildConfig.XIAOMI_PUSH_APP_ID, BuildConfig.XIAOMI_PUSH_APP_KEY)
    }
    override fun unsubscribe(done: (String) -> Unit) {
        PushRegistrationEvents.registration = null
        MiPushClient.unregisterPush(activity.applicationContext)
        done("disabled") // Local opt-out and unregister request, not a server receipt.
    }
}

class HorizonMiPushReceiver : PushMessageReceiver() {
    override fun onReceiveRegisterResult(context: Context, message: MiPushCommandMessage) {
        PushRegistrationEvents.registered("xiaomi", message.resultCode == 0L)
    }
    override fun onNotificationMessageClicked(context: Context, message: MiPushMessage) {
        // System/SDK opens launcher; this only resets an existing Flutter view.
        PushRegistrationEvents.notificationOpened?.invoke()
    }
}
