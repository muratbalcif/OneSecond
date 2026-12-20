package com.mzglabs.onesecond.phonebot

import android.Manifest
import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.provider.MediaStore
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot
import java.io.File

/** Screen recording and YouTube upload for the on-device short bot. Play stays in GDScript. */
class OneSecondPhoneBotPlugin(godot: Godot) : GodotPlugin(godot) {
    override fun getPluginName(): String = "OneSecondPhoneBot"

    override fun getPluginSignals(): Set<SignalInfo> = setOf(
        SignalInfo("recorder_ready"),
        SignalInfo("recorder_lost", String::class.java),
        SignalInfo("recording_started"),
        SignalInfo("recording_stopped", String::class.java),
        SignalInfo("recording_failed", String::class.java),
        SignalInfo("gallery_saved"),
        SignalInfo("gallery_failed", String::class.java),
        SignalInfo("upload_finished", String::class.java),
        SignalInfo("upload_failed", String::class.java),
    )

    @UsedByGodot
    fun configPath(): String = activity?.let { File(it.filesDir, "phone_bot.cfg").absolutePath } ?: ""

    @UsedByGodot
    fun clipDir(): String = activity?.let { File(it.getExternalFilesDir(null), "clips").apply { mkdirs() }.absolutePath } ?: ""

    @UsedByGodot
    fun restart() {
        val host = activity ?: return
        val launch = host.packageManager.getLaunchIntentForPackage(host.packageName)?.component ?: return
        host.startActivity(Intent.makeRestartActivityTask(launch))
        Runtime.getRuntime().exit(0)
    }

    /** Asks for sound capture once (a refusal only makes the clips silent), then for the screen. */
    @UsedByGodot
    fun requestRecorder() {
        val host = activity ?: return
        if (Build.VERSION.SDK_INT >= 29 &&
            host.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            host.runOnUiThread { host.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST) }
        } else {
            askForScreen()
        }
    }

    override fun onMainRequestPermissionsResult(requestCode: Int, permissions: Array<out String>?, grantResults: IntArray?) {
        if (requestCode == REQUEST) askForScreen()
    }

    private fun askForScreen() {
        val host = activity ?: return
        val manager = host.getSystemService(MediaProjectionManager::class.java)
        // Android 14+ offers "a single app", which would need a second choice by hand; the bot films its own screen.
        val request = if (Build.VERSION.SDK_INT >= 34) {
            manager.createScreenCaptureIntent(android.media.projection.MediaProjectionConfig.createConfigForDefaultDisplay())
        } else {
            manager.createScreenCaptureIntent()
        }
        host.runOnUiThread { host.startActivityForResult(request, REQUEST) }
    }

    override fun onMainActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQUEST) return
        val host = activity ?: return
        if (resultCode != Activity.RESULT_OK || data == null) {
            emitSignal("recorder_lost", "screen recording was refused")
            return
        }
        ScreenRecordService.listener = object : ScreenRecordService.Listener {
            override fun ready() = emitSignal("recorder_ready")
            override fun lost(reason: String) = emitSignal("recorder_lost", reason)
            override fun started() = emitSignal("recording_started")
            override fun stopped(path: String) = emitSignal("recording_stopped", path)
            override fun failed(reason: String) = emitSignal("recording_failed", reason)
        }
        val intent = Intent(host, ScreenRecordService::class.java)
            .putExtra(ScreenRecordService.EXTRA_RESULT, resultCode)
            .putExtra(ScreenRecordService.EXTRA_DATA, data)
        if (Build.VERSION.SDK_INT >= 26) host.startForegroundService(intent) else host.startService(intent)
    }

    @UsedByGodot
    fun startClip(path: String) {
        ScreenRecordService.instance?.startClip(path) ?: emitSignal("recorder_lost", "recorder closed")
    }

    @UsedByGodot
    fun stopClip() { ScreenRecordService.instance?.stopClip() }

    override fun onMainPause() {
        ScreenRecordService.instance?.dropClip("the game left the screen")
    }

    /** Moves a finished clip to the "Reflex Rush" gallery album. The app's own copy goes only once the album has it. */
    @UsedByGodot
    fun saveToGallery(path: String) {
        val resolver = activity?.contentResolver ?: return
        Thread {
            try {
                check(Build.VERSION.SDK_INT >= 29) { "needs Android 10" }
                val clip = File(path)
                val values = ContentValues().apply {
                    put(MediaStore.Video.Media.DISPLAY_NAME, "reflex-rush-${clip.name}")
                    put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                    put(MediaStore.Video.Media.RELATIVE_PATH, "Movies/Reflex Rush")
                    put(MediaStore.Video.Media.IS_PENDING, 1)
                }
                val item = resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values) ?: error("no gallery entry")
                try {
                    resolver.openOutputStream(item)!!.use { output -> clip.inputStream().use { it.copyTo(output) } }
                    check(resolver.update(item, ContentValues().apply { put(MediaStore.Video.Media.IS_PENDING, 0) }, null, null) == 1)
                } catch (failure: Exception) {
                    resolver.delete(item, null, null)
                    throw failure
                }
                clip.delete()
                File(clip.path.removeSuffix(".mp4") + ".json").delete()
                emitSignal("gallery_saved")
            } catch (error: Exception) {
                emitSignal("gallery_failed", "gallery: ${error.message ?: error.javaClass.simpleName}")
            }
        }.start()
    }

    @UsedByGodot
    fun upload(path: String, title: String, description: String, locale: String, privacy: String,
               clientId: String, clientSecret: String, refreshToken: String) {
        Thread {
            try {
                emitSignal("upload_finished",
                    YouTubeUpload.send(File(path), title, description, locale, privacy, clientId, clientSecret, refreshToken))
            } catch (error: Exception) {
                emitSignal("upload_failed", error.message ?: error.javaClass.simpleName)
            }
        }.start()
    }

    companion object {
        private const val REQUEST = 7341
    }
}
