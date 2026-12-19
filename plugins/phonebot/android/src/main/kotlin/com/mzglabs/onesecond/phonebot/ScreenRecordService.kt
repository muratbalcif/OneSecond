package com.mzglabs.onesecond.phonebot

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.DisplayMetrics
import android.view.WindowManager
import java.io.File

/**
 * Holds one screen capture permission for the whole session. Android gives one virtual display per permission, so
 * every clip gets a new encoder behind the same display and the phone asks only once.
 */
class ScreenRecordService : Service() {
    private var projection: MediaProjection? = null
    private var display: VirtualDisplay? = null
    private var clip: ClipRecorder? = null
    private var dropReason: String? = null
    private lateinit var size: IntArray

    interface Listener {
        fun ready()
        fun lost(reason: String)
        fun started()
        fun stopped(path: String)
        fun failed(reason: String)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent != null) {
            try {
                open(intent)
            } catch (error: Exception) {
                close("recorder: ${error.message}")
            }
        }
        return START_NOT_STICKY
    }

    private fun open(intent: Intent) {
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(NOTE_ID, notification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        } else {
            startForeground(NOTE_ID, notification())
        }
        val data = if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(EXTRA_DATA, Intent::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(EXTRA_DATA)
        }
        val manager = getSystemService(MediaProjectionManager::class.java)
        projection = manager.getMediaProjection(intent.getIntExtra(EXTRA_RESULT, 0), data!!)!!.apply {
            registerCallback(object : MediaProjection.Callback() {
                override fun onStop() = close("screen recording was stopped")
            }, Handler(Looper.getMainLooper()))
        }
        size = screenSize()
        display = projection!!.createVirtualDisplay("ReflexRushBot", size[0], size[1], size[2],
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, null, null, null)
        instance = this
        listener?.ready()
    }

    @Synchronized
    fun startClip(path: String) {
        val source = projection ?: return
        val target = display ?: return
        if (clip != null) return
        val file = File(path)
        dropReason = null
        val sound = Build.VERSION.SDK_INT >= 29 &&
            checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
        clip = ClipRecorder(source, target, file, size[0], size[1], sound) { error -> finished(file, error) }.also { it.start() }
        listener?.started()
    }

    @Synchronized
    fun stopClip() { clip?.stop() }

    /** The picture is the whole screen, so a clip is worthless, and possibly private, once the game is not on it. */
    @Synchronized
    fun dropClip(reason: String) {
        if (clip == null) return
        dropReason = reason
        clip?.stop()
    }

    @Synchronized
    private fun finished(file: File, error: String?) {
        clip = null
        val problem = dropReason ?: error
        if (problem == null) {
            listener?.stopped(file.absolutePath)
        } else {
            file.delete()
            listener?.failed(problem)
        }
    }

    @Synchronized
    private fun close(reason: String) {
        dropClip(reason)
        instance = null
        display?.release()
        display = null
        val open = projection
        projection = null
        runCatching { open?.stop() }
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        listener?.lost(reason)
    }

    override fun onDestroy() {
        if (projection != null) close("recorder closed")
        super.onDestroy()
    }

    /** At most 1080 wide: enough for Shorts and within every phone's H.264 encoder. */
    private fun screenSize(): IntArray {
        val metrics = DisplayMetrics()
        @Suppress("DEPRECATION")
        (getSystemService(WINDOW_SERVICE) as WindowManager).defaultDisplay.getRealMetrics(metrics)
        val scale = minOf(1f, 1080f / metrics.widthPixels)
        return intArrayOf((metrics.widthPixels * scale).toInt() / 2 * 2, (metrics.heightPixels * scale).toInt() / 2 * 2, metrics.densityDpi)
    }

    private fun notification(): Notification {
        if (Build.VERSION.SDK_INT >= 26) {
            val manager = getSystemService(NotificationManager::class.java)
            if (manager.getNotificationChannel(CHANNEL) == null) {
                manager.createNotificationChannel(NotificationChannel(CHANNEL, "Reflex Rush", NotificationManager.IMPORTANCE_LOW))
            }
            return Notification.Builder(this, CHANNEL)
                .setSmallIcon(android.R.drawable.ic_media_play)
                .setContentTitle("Reflex Rush")
                .setContentText("Recording")
                .build()
        }
        @Suppress("DEPRECATION")
        return Notification.Builder(this)
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle("Reflex Rush")
            .setContentText("Recording")
            .build()
    }

    companion object {
        const val EXTRA_RESULT = "result"
        const val EXTRA_DATA = "data"
        private const val CHANNEL = "phone_bot"
        private const val NOTE_ID = 7341
        @Volatile var listener: Listener? = null
        @Volatile var instance: ScreenRecordService? = null
    }
}
