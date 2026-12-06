package com.mzglabs.onesecond.notifications

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import java.util.Locale

/**
 * OS-40 channels and the one place that builds a notification. No full-screen intents, no foreground services,
 * PendingIntents are always immutable.
 */
object NotificationChannels {
    /** id → EN / TR display names (shown in system settings). */
    private val CHANNELS = linkedMapOf(
        "social" to arrayOf("Friends", "Arkadaşlar"),
        "duels" to arrayOf("Duels", "Düellolar"),
        "challenges" to arrayOf("Challenges", "Görevler"),
        "rewards" to arrayOf("Rewards", "Ödüller"),
        "seasons" to arrayOf("Seasons & ranked", "Sezonlar ve dereceli"),
        "achievements" to arrayOf("Achievements", "Başarımlar"),
        "reminders" to arrayOf("Reminders", "Hatırlatmalar"),
        "announcements" to arrayOf("Announcements", "Duyurular"),
    )
    const val EXTRA_MARKER = "onesecond_notification"
    val PAYLOAD_KEYS = arrayOf("version", "notification_id", "type", "destination", "entity_id", "category")

    fun channelFor(category: String?): String = if (category != null && CHANNELS.containsKey(category)) category else "announcements"

    fun ensure(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        val turkish = Locale.getDefault().language == "tr"
        for ((id, names) in CHANNELS) {
            val importance = if (id == "announcements" || id == "reminders") NotificationManager.IMPORTANCE_LOW
                else NotificationManager.IMPORTANCE_DEFAULT
            // Re-creating an existing channel only updates its name; user-chosen importance is kept.
            manager.createNotificationChannel(NotificationChannel(id, names[if (turkish) 1 else 0], importance))
        }
    }

    fun launchIntent(context: Context, payload: Bundle): PendingIntent? {
        val intent = context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return null
        intent.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        intent.putExtras(payload)
        intent.putExtra(EXTRA_MARKER, true)
        val requestCode = (payload.getString("notification_id") ?: payload.getString("type") ?: "0").hashCode()
        return PendingIntent.getActivity(context, requestCode, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun post(context: Context, id: Int, category: String?, title: String, body: String, payload: Bundle) {
        ensure(context)
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (Build.VERSION.SDK_INT >= 33 && !manager.areNotificationsEnabled()) return
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(context, channelFor(category))
            else @Suppress("DEPRECATION") Notification.Builder(context)
        builder.setSmallIcon(context.applicationInfo.icon)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(launchIntent(context, payload))
        try {
            manager.notify(id, builder.build())
        } catch (_: SecurityException) {
            // POST_NOTIFICATIONS revoked between the check and the post.
        }
    }
}
