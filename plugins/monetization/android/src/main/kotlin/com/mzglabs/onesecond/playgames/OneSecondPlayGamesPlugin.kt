package com.mzglabs.onesecond.playgames

import android.app.Activity
import android.view.View
import com.google.android.gms.games.AuthenticationResult
import com.google.android.gms.games.PlayGames
import com.google.android.gms.games.PlayGamesSdk
import com.google.android.gms.tasks.Task
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot

/** Play Games Services v2 sign-in only (automatic at launch, manual from Settings). No scores or achievements. */
class OneSecondPlayGamesPlugin(godot: Godot) : GodotPlugin(godot) {
    override fun getPluginName(): String = "OneSecondPlayGames"

    // signed_in, display_name
    override fun getPluginSignals(): Set<SignalInfo> = setOf(
        SignalInfo("sign_in_result", java.lang.Boolean::class.java, String::class.java),
    )

    override fun onMainCreate(activity: Activity?): View? {
        activity?.let { PlayGamesSdk.initialize(it) }
        return null
    }

    /** Reads the automatic sign-in result; never shows UI. */
    @UsedByGodot
    fun checkSignIn() {
        val host = activity ?: return
        report(host, PlayGames.getGamesSignInClient(host).isAuthenticated)
    }

    /** Manual sign-in from Settings; shows the Play Games UI. */
    @UsedByGodot
    fun signIn() {
        val host = activity ?: return
        host.runOnUiThread { report(host, PlayGames.getGamesSignInClient(host).signIn()) }
    }

    private fun report(host: Activity, task: Task<AuthenticationResult>) {
        task.addOnCompleteListener { result ->
            if (!result.isSuccessful || !result.result.isAuthenticated) {
                emitSignal("sign_in_result", false, "")
                return@addOnCompleteListener
            }
            PlayGames.getPlayersClient(host).currentPlayer.addOnCompleteListener { player ->
                emitSignal("sign_in_result", true, if (player.isSuccessful) player.result.displayName else "")
            }
        }
    }
}
