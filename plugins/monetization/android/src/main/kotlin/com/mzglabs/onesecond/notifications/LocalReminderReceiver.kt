package com.mzglabs.onesecond.notifications

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Bundle

/** Fires an inexact local reminder scheduled by the plugin (guests / offline). Not exported. */
class LocalReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val payload = Bundle()
        for (key in NotificationChannels.PAYLOAD_KEYS) intent.getStringExtra(key)?.let { payload.putString(key, it) }
        NotificationChannels.post(context, intent.getIntExtra("local_id", 0), intent.getStringExtra("category"),
            intent.getStringExtra("title") ?: "Reflex Rush", intent.getStringExtra("body") ?: "", payload)
    }
}
