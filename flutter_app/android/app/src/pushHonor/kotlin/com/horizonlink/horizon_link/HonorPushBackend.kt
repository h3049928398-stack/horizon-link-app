package com.horizonlink.horizon_link

import android.app.Activity
import com.hihonor.push.sdk.HonorPushClient
import com.hihonor.push.sdk.HonorPushCallback
import com.hihonor.push.sdk.HonorMessageService

class HonorPushBackend(activity: Activity) : ConfiguredPushBackend(activity) {
    override fun subscribe(done: (String) -> Unit) {
        val client = HonorPushClient.getInstance()
        if (!client.checkSupportHonorPush(activity.applicationContext)) { done("unsupported"); return }
        client.init(activity.applicationContext, false)
        client.getPushToken(object : HonorPushCallback<String> {
            override fun onSuccess(token: String?) { done(if (token.isNullOrBlank()) "error" else "enabled") }
            override fun onFailure(code: Int, message: String?) { done("error") }
        })
    }
    override fun unsubscribe(done: (String) -> Unit) {
        HonorPushClient.getInstance().deletePushToken(object : HonorPushCallback<Void> {
            override fun onSuccess(result: Void?) { done("disabled") }
            override fun onFailure(code: Int, message: String?) { done("error") }
        })
    }
}

class HorizonHonorMessageService : HonorMessageService() {
    override fun onNewToken(token: String) {
        if (token.isNotBlank()) PushRegistrationEvents.registered("honor", true)
    }
}
