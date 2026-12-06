package com.mzglabs.onesecond.notifications

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import com.google.firebase.messaging.FirebaseMessaging
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot
import org.json.JSONObject

/**
 * OS-40 push bridge: FCM token lifecycle, POST_NOTIFICATIONS (Android 13+), channels, notification taps
 * (cold/warm start), foreground delivery to Godot, inexact local reminders and the settings shortcut.
 * Tokens are only handed to Godot; this class never logs them.
 */
class OneSecondNotificationsPlugin(godot: Godot) : GodotPlugin(godot) {
    companion object {
        private const val PREFS = "onesecond_notifications"
        private const val PERMISSION_REQUEST = 4040

        @Volatile private var instance: OneSecondNotificationsPlugin? = null
        @Volatile private var pendingToken: String? = null

        fun deliverToken(token: String) {
            val plugin = instance
            if (plugin != null && plugin.initialized) plugin.emitSignal("token_received", token) else pendingToken = token
        }

        /** true when Godot is in the foreground and took the message (shown in-app, no system notification). */
        fun deliverForeground(payload: Bundle, title: String, body: String): Boolean {
            val plugin = instance ?: return false
            if (!plugin.initialized || !plugin.resumed) return false
            val json = toJson(payload).put("title", title).put("body", body)
            plugin.emitSignal("message_received", json.toString())
            return true
        }

        private fun toJson(bundle: Bundle): JSONObject {
            val json = JSONObject()
            for (key in NotificationChannels.PAYLOAD_KEYS) bundle.getString(key)?.let { json.put(key, it) }
            return json
        }
    }

    @Volatile private var initialized = false
    @Volatile private var resumed = true

    override fun getPluginName(): String = "OneSecondNotifications"

    override fun getPluginSignals(): Set<SignalInfo> = setOf(
        SignalInfo("token_received", String::class.java),
        SignalInfo("token_failed", String::class.java),
        SignalInfo("permission_result", String::class.java),
        SignalInfo("message_received", String::class.java),
        SignalInfo("notification_opened", String::class.java),
    )

    @UsedByGodot
    fun initialize() {
        instance = this
        initialized = true
        NotificationChannels.ensure(context)
        pendingToken?.let { pendingToken = null; emitSignal("token_received", it) }
    }

    @UsedByGodot
    fun permissionStatus(): String {
        if (Build.VERSION.SDK_INT >= 33) {
            if (context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) {
                return if (notificationsEnabled()) "granted" else "denied"
            }
            return if (prefs().getBoolean("asked", false)) "denied" else "not_determined"
        }
        return if (notificationsEnabled()) "granted" else "denied"
    }

    private fun notificationsEnabled(): Boolean =
        context.getSystemService(NotificationManager::class.java)?.areNotificationsEnabled() ?: false

    /** Shows the OS dialog at most once per install; afterwards reports the current status (respect denial). */
    @UsedByGodot
    fun requestPermission() {
        val current = permissionStatus()
        val host = activity
        if (Build.VERSION.SDK_INT < 33 || current != "not_determined" || host == null) {
            emitSignal("permission_result", current)
            return
        }
        prefs().edit().putBoolean("asked", true).apply()
        host.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), PERMISSION_REQUEST)
    }

    override fun onMainRequestPermissionsResult(requestCode: Int, permissions: Array<String>?, grantResults: IntArray?) {
        if (requestCode == PERMISSION_REQUEST) emitSignal("permission_result", permissionStatus())
    }

    @UsedByGodot
    fun openSettings() {
        val host = activity ?: return
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, host.packageName)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).setData(android.net.Uri.parse("package:" + host.packageName))
        }
        host.runOnUiThread { host.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
    }

    /** Enables FCM auto-init (off in the manifest until the player opts in) and fetches the current token. */
    @UsedByGodot
    fun fetchToken() {
        try {
            val messaging = FirebaseMessaging.getInstance()
            messaging.isAutoInitEnabled = true
            messaging.token.addOnCompleteListener { task ->
                val token = if (task.isSuccessful) task.result else null
                if (token.isNullOrEmpty()) emitSignal("token_failed", task.exception?.javaClass?.simpleName ?: "EMPTY_TOKEN")
                else emitSignal("token_received", token)
            }
        } catch (error: Throwable) {
            // FirebaseApp missing (no google-services config) or the messaging library is not packaged.
            emitSignal("token_failed", "FIREBASE_UNAVAILABLE")
        }
    }

    /** Logout / opt-out: the device token is deleted so no further pushes reach this install. */
    @UsedByGodot
    fun deleteToken() {
        try {
            val messaging = FirebaseMessaging.getInstance()
            messaging.isAutoInitEnabled = false
            messaging.deleteToken()
        } catch (_: Throwable) {
        }
    }

    /** Cold start or tap while backgrounded: returns the tapped notification's payload JSON once, else "". */
    @UsedByGodot
    fun consumeLaunchPayload(): String {
        val intent = activity?.intent ?: return ""
        val extras = intent.extras ?: return ""
        if (!extras.getBoolean(NotificationChannels.EXTRA_MARKER, false) && extras.getString("destination") == null) return ""
        val json = toJson(extras)
        for (key in NotificationChannels.PAYLOAD_KEYS) intent.removeExtra(key)
        intent.removeExtra(NotificationChannels.EXTRA_MARKER)
        return if (json.length() == 0) "" else json.toString()
    }

    @UsedByGodot
    fun scheduleLocal(id: Int, category: String, title: String, body: String, delaySeconds: Int, payloadJson: String): Boolean {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return false
        val intent = Intent(context, LocalReminderReceiver::class.java)
            .putExtra("local_id", id).putExtra("category", category).putExtra("title", title).putExtra("body", body)
        try {
            val payload = JSONObject(payloadJson)
            for (key in NotificationChannels.PAYLOAD_KEYS) if (payload.has(key)) intent.putExtra(key, payload.getString(key))
        } catch (_: Exception) {
        }
        val pending = PendingIntent.getBroadcast(context, id, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        // Inexact by design: no SCHEDULE_EXACT_ALARM permission, the OS may batch it.
        alarms.set(AlarmManager.RTC, System.currentTimeMillis() + delaySeconds.coerceAtLeast(60) * 1000L, pending)
        val ids = prefs().getStringSet("local_ids", emptySet())!!.toMutableSet().apply { add(id.toString()) }
        prefs().edit().putStringSet("local_ids", ids).apply()
        return true
    }

    @UsedByGodot
    fun cancelLocal(id: Int) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        val intent = Intent(context, LocalReminderReceiver::class.java)
        PendingIntent.getBroadcast(context, id, intent, PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE)?.let {
            alarms.cancel(it)
            it.cancel()
        }
        val ids = prefs().getStringSet("local_ids", emptySet())!!.toMutableSet().apply { remove(id.toString()) }
        prefs().edit().putStringSet("local_ids", ids).apply()
    }

    @UsedByGodot
    fun cancelAllLocal() {
        for (id in prefs().getStringSet("local_ids", emptySet())!!.toList()) id.toIntOrNull()?.let { cancelLocal(it) }
    }

    /** IANA zone id (e.g. Europe/Istanbul) for timezone-aware server scheduling. */
    @UsedByGodot
    fun timezoneId(): String = java.util.TimeZone.getDefault().id

    /** Removes delivered notifications from the shade (e.g. after the inbox was read). */
    @UsedByGodot
    fun clearDelivered() {
        context.getSystemService(NotificationManager::class.java)?.cancelAll()
    }

    override fun onMainResume() {
        resumed = true
        if (!initialized) return
        val payload = consumeLaunchPayload()
        if (payload.isNotEmpty()) emitSignal("notification_opened", payload)
    }

    override fun onMainPause() {
        resumed = false
    }

    override fun onMainDestroy() {
        if (instance === this) instance = null
    }

    private fun prefs() = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}
