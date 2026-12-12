package com.horizonlink.horizon_link

import com.vivo.push.sdk.OpenClientPushMessageReceiver

// Notification clicks use the launcher's explicit intent (SDK 4.x).
// Never upload or log registration identifiers or message contents.
class VivoPushReceiver : OpenClientPushMessageReceiver()
