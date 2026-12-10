package com.mzglabs.onesecond.invites

import com.android.installreferrer.api.InstallReferrerClient
import com.android.installreferrer.api.InstallReferrerStateListener
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot

/**
 * OS-51 deferred deep link: a friend's Play Store link carries `referrer=invite=<code>`, which Play hands to the
 * freshly installed app through the Install Referrer API. Emits "" when there is none or the service is unavailable.
 */
class OneSecondInvitesPlugin(godot: Godot) : GodotPlugin(godot) {
    override fun getPluginName(): String = "OneSecondInvites"

    override fun getPluginSignals(): Set<SignalInfo> = setOf(SignalInfo("install_referrer", String::class.java))

    @UsedByGodot
    fun readInstallReferrer() {
        val host = activity ?: return emitSignal("install_referrer", "")
        val client = InstallReferrerClient.newBuilder(host).build()
        client.startConnection(object : InstallReferrerStateListener {
            override fun onInstallReferrerSetupFinished(responseCode: Int) {
                val referrer = if (responseCode == InstallReferrerClient.InstallReferrerResponse.OK) {
                    runCatching { client.installReferrer.installReferrer }.getOrNull() ?: ""
                } else ""
                runCatching { client.endConnection() }
                emitSignal("install_referrer", referrer)
            }

            override fun onInstallReferrerServiceDisconnected() = Unit
        })
    }
}
