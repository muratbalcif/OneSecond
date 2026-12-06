package com.mzglabs.onesecond.notifications

import android.os.Bundle
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

/**
 * FCM entry point. Background notification messages are displayed by the FCM SDK on the server-chosen channel;
 * this service sees them only while the app is in the foreground, where Godot shows them in-app instead.
 */
class OneSecondMessagingService : FirebaseMessagingService() {
    override fun onNewToken(token: String) {
        OneSecondNotificationsPlugin.deliverToken(token)
    }

    override fun onMessageReceived(message: RemoteMessage) {
        val payload = Bundle()
        for ((key, value) in message.data) {
            if (key in NotificationChannels.PAYLOAD_KEYS) payload.putString(key, value)
        }
        val title = message.notification?.title ?: "Reflex Rush"
        val body = message.notification?.body ?: ""
        if (OneSecondNotificationsPlugin.deliverForeground(payload, title, body)) return
        // Process alive without a running Godot instance (rare): show it ourselves.
        NotificationChannels.post(applicationContext, (message.messageId ?: body).hashCode(),
            message.data["category"], title, body, payload)
    }
}
