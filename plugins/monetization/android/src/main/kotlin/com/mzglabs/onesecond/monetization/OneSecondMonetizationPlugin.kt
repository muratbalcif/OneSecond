package com.mzglabs.onesecond.monetization

import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.UsedByGodot

/** Capability stub. It intentionally reports unavailable until audited store and ad bridges are linked. */
class OneSecondMonetizationPlugin(godot: Godot) : GodotPlugin(godot) {
    override fun getPluginName(): String = "OneSecondMonetization"

    @UsedByGodot
    fun supportsAds(): Boolean = false

    @UsedByGodot
    fun supportsStore(): Boolean = false
}
