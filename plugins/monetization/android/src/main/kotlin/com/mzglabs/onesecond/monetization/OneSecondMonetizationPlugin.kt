package com.mzglabs.onesecond.monetization

import android.app.Activity
import android.content.Intent
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import com.google.android.gms.ads.AdError
import com.google.android.gms.ads.AdRequest
import com.google.android.gms.ads.AdSize
import com.google.android.gms.ads.AdView
import com.google.android.gms.ads.FullScreenContentCallback
import com.google.android.gms.ads.LoadAdError
import com.google.android.gms.ads.MobileAds
import com.google.android.gms.ads.RequestConfiguration
import com.google.android.gms.ads.interstitial.InterstitialAd
import com.google.android.gms.ads.interstitial.InterstitialAdLoadCallback
import com.google.android.gms.ads.rewarded.RewardedAd
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback
import com.google.android.gms.ads.rewarded.ServerSideVerificationOptions
import com.google.android.ump.ConsentDebugSettings
import com.google.android.ump.ConsentInformation
import com.google.android.ump.ConsentRequestParameters
import com.google.android.ump.FormError
import com.google.android.ump.UserMessagingPlatform
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot
import java.util.concurrent.atomic.AtomicBoolean

/**
 * AdMob (rewarded + interstitial + adaptive banner) and Google UMP consent bridge.
 * Gameplay rules (frequency, rewards, consent gating) live in GDScript; this class only talks to the SDKs.
 */
class OneSecondMonetizationPlugin(godot: Godot) : GodotPlugin(godot) {
    private val initializeStarted = AtomicBoolean(false)
    private var rewarded: RewardedAd? = null
    private var interstitial: InterstitialAd? = null
    private var bannerView: AdView? = null
    private var bannerContainer: FrameLayout? = null
    private var rewardedLoading = false
    private var interstitialLoading = false
    private var bannerLoading = false
    private val billing = PlayBillingBridge(
        activityProvider = { activity },
        emit = { name, args -> emitSignal(name, *args) },
    )

    override fun getPluginName(): String = "OneSecondMonetization"

    override fun getPluginSignals(): Set<SignalInfo> = setOf(
        // status, can_request_ads, privacy_options_required, error
        SignalInfo("consent_updated", String::class.java, java.lang.Boolean::class.java,
            java.lang.Boolean::class.java, String::class.java),
        SignalInfo("initialized"),
        SignalInfo("ad_loaded", String::class.java),
        SignalInfo("ad_failed_to_load", String::class.java, Integer::class.java, String::class.java),
        SignalInfo("ad_showed", String::class.java, String::class.java),
        SignalInfo("ad_failed_to_show", String::class.java, String::class.java, String::class.java),
        SignalInfo("ad_dismissed", String::class.java, String::class.java),
        SignalInfo("reward_earned", String::class.java, String::class.java, Integer::class.java),
        SignalInfo("billing_connected"),
        SignalInfo("billing_disconnected"),
        SignalInfo("billing_error", String::class.java, String::class.java),
        SignalInfo("products_loaded", String::class.java),
        SignalInfo("product_query_failed", String::class.java),
        SignalInfo("purchase_started", String::class.java, String::class.java),
        SignalInfo("purchase_pending", String::class.java),
        SignalInfo("purchase_cancelled", String::class.java, String::class.java, String::class.java),
        SignalInfo("purchase_failed", String::class.java, String::class.java, String::class.java, String::class.java),
        SignalInfo("purchase_received", String::class.java),
        SignalInfo("restore_completed", String::class.java),
    )

    @UsedByGodot
    fun supportsAds(): Boolean = true

    @UsedByGodot
    fun supportsStore(): Boolean = billing.supportsStore()

    /** Native ACTION_SEND chooser. Never receives tokens/secrets from GDScript. */
    @UsedByGodot
    fun shareText(text: String, subject: String) {
        val host = activity ?: return
        host.runOnUiThread {
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, text)
                if (subject.isNotBlank()) putExtra(Intent.EXTRA_SUBJECT, subject)
            }
            host.startActivity(Intent.createChooser(intent, subject.ifBlank { "Share" }))
        }
    }

    @UsedByGodot
    fun startBillingConnection() = billing.startConnection()

    @UsedByGodot
    fun isBillingConnected(): Boolean = billing.isConnected()

    @UsedByGodot
    fun queryStoreProducts(productIdsCsv: String) = billing.queryProducts(productIdsCsv)

    @UsedByGodot
    fun purchaseProduct(productId: String, requestId: String) = billing.purchase(productId, requestId)

    @UsedByGodot
    fun restoreStorePurchases() = billing.restorePurchases()

    @UsedByGodot
    fun queryOwnedStorePurchases() = billing.queryOwnedPurchases()

    @UsedByGodot
    fun finishVerifiedStoreTransaction(transactionId: String) = billing.finishVerifiedTransaction(transactionId)

    /** Refreshes consent and shows the UMP form when the user's region requires it. */
    @UsedByGodot
    fun requestConsent(testDeviceHashedId: String, forceEea: Boolean) {
        val host = activity ?: return emitConsent("UNKNOWN", "NO_ACTIVITY")
        host.runOnUiThread {
            val builder = ConsentRequestParameters.Builder().setTagForUnderAgeOfConsent(true)
            if (forceEea || testDeviceHashedId.isNotEmpty()) {
                val debug = ConsentDebugSettings.Builder(host)
                if (forceEea) debug.setDebugGeography(ConsentDebugSettings.DebugGeography.DEBUG_GEOGRAPHY_EEA)
                if (testDeviceHashedId.isNotEmpty()) debug.addTestDeviceHashedId(testDeviceHashedId)
                builder.setConsentDebugSettings(debug.build())
            }
            val info = UserMessagingPlatform.getConsentInformation(host)
            info.requestConsentInfoUpdate(host, builder.build(), {
                UserMessagingPlatform.loadAndShowConsentFormIfRequired(host) { error: FormError? ->
                    emitConsent(statusName(info), error?.message ?: "")
                }
            }, { error: FormError -> emitConsent(statusName(info), error.message) })
        }
    }

    @UsedByGodot
    fun showPrivacyOptions() {
        val host = activity ?: return
        host.runOnUiThread {
            UserMessagingPlatform.showPrivacyOptionsForm(host) { error: FormError? ->
                emitConsent(statusName(UserMessagingPlatform.getConsentInformation(host)), error?.message ?: "")
            }
        }
    }

    /** Starts the SDK once; only call after consent allows ad requests. */
    @UsedByGodot
    fun initialize(testDeviceIds: String) {
        val host = activity ?: return
        if (!initializeStarted.compareAndSet(false, true)) {
            emitSignal("initialized")
            return
        }
        val ids = testDeviceIds.split(",").map { it.trim() }.filter { it.isNotEmpty() }
        // Google Play Families policy: every request is child-directed and capped at G-rated ad content
        // (no gambling, contests or sweepstakes). Sensitive categories are also blocked in the AdMob console.
        MobileAds.setRequestConfiguration(
            RequestConfiguration.Builder()
                .setTestDeviceIds(ids)
                .setTagForChildDirectedTreatment(RequestConfiguration.TAG_FOR_CHILD_DIRECTED_TREATMENT_TRUE)
                .setTagForUnderAgeOfConsent(RequestConfiguration.TAG_FOR_UNDER_AGE_OF_CONSENT_TRUE)
                .setMaxAdContentRating(RequestConfiguration.MAX_AD_CONTENT_RATING_G)
                .build()
        )
        Thread {
            MobileAds.initialize(host) { emitSignal("initialized") }
        }.start()
    }

    @UsedByGodot
    fun loadRewarded(unitId: String) {
        val host = activity ?: return
        host.runOnUiThread {
            if (rewarded != null || rewardedLoading) return@runOnUiThread
            rewardedLoading = true
            RewardedAd.load(host, unitId, AdRequest.Builder().build(), object : RewardedAdLoadCallback() {
                override fun onAdLoaded(ad: RewardedAd) {
                    rewardedLoading = false
                    rewarded = ad
                    emitSignal("ad_loaded", REWARDED)
                }

                override fun onAdFailedToLoad(error: LoadAdError) {
                    rewardedLoading = false
                    emitSignal("ad_failed_to_load", REWARDED, error.code, error.message)
                }
            })
        }
    }

    @UsedByGodot
    fun isRewardedReady(): Boolean = rewarded != null

    @UsedByGodot
    fun showRewarded(requestId: String) {
        val host = activity
        val ad = rewarded
        if (host == null || ad == null) {
            emitSignal("ad_failed_to_show", REWARDED, requestId, "NOT_READY")
            return
        }
        rewarded = null
        host.runOnUiThread {
            ad.fullScreenContentCallback = callback(REWARDED, requestId)
            ad.show(host) { item -> emitSignal("reward_earned", requestId, item.type, item.amount) }
        }
    }

    /** Same as showRewarded, with AdMob SSV user id + custom data so the server can verify and grant the reward. */
    @UsedByGodot
    fun showRewardedSsv(requestId: String, userId: String, customData: String) {
        val ad = rewarded
        if (ad != null) {
            ad.setServerSideVerificationOptions(
                ServerSideVerificationOptions.Builder().setUserId(userId).setCustomData(customData).build(),
            )
        }
        showRewarded(requestId)
    }

    /** Adaptive banner height plus the bottom system-bar inset, in physical pixels (0 before an activity exists). */
    @UsedByGodot
    fun bannerHeightPx(): Int {
        val host = activity ?: return 0
        return adaptiveBannerSize(host).getHeightInPixels(host) + bottomInsetPx(host)
    }

    @UsedByGodot
    fun loadInterstitial(unitId: String) {
        val host = activity ?: return
        host.runOnUiThread {
            if (interstitial != null || interstitialLoading) return@runOnUiThread
            interstitialLoading = true
            InterstitialAd.load(host, unitId, AdRequest.Builder().build(), object : InterstitialAdLoadCallback() {
                override fun onAdLoaded(ad: InterstitialAd) {
                    interstitialLoading = false
                    interstitial = ad
                    emitSignal("ad_loaded", INTERSTITIAL)
                }

                override fun onAdFailedToLoad(error: LoadAdError) {
                    interstitialLoading = false
                    emitSignal("ad_failed_to_load", INTERSTITIAL, error.code, error.message)
                }
            })
        }
    }

    @UsedByGodot
    fun isInterstitialReady(): Boolean = interstitial != null

    @UsedByGodot
    fun showInterstitial(requestId: String) {
        val host = activity
        val ad = interstitial
        if (host == null || ad == null) {
            emitSignal("ad_failed_to_show", INTERSTITIAL, requestId, "NOT_READY")
            return
        }
        interstitial = null
        host.runOnUiThread {
            ad.fullScreenContentCallback = callback(INTERSTITIAL, requestId)
            ad.show(host)
        }
    }

    /** Loads a single adaptive anchored banner. Duplicate calls reuse the existing view. */
    @UsedByGodot
    fun loadBanner(unitId: String) {
        val host = activity ?: return
        host.runOnUiThread {
            if (bannerView != null || bannerLoading) {
                if (bannerView != null) emitSignal("ad_loaded", BANNER)
                return@runOnUiThread
            }
            bannerLoading = true
            val adView = AdView(host)
            adView.adUnitId = unitId
            adView.setAdSize(adaptiveBannerSize(host))
            adView.adListener = object : com.google.android.gms.ads.AdListener() {
                override fun onAdLoaded() {
                    bannerLoading = false
                    bannerView = adView
                    emitSignal("ad_loaded", BANNER)
                }

                override fun onAdFailedToLoad(error: LoadAdError) {
                    bannerLoading = false
                    destroyBannerView(host)
                    emitSignal("ad_failed_to_load", BANNER, error.code, error.message)
                }
            }
            ensureBannerContainer(host).addView(
                adView,
                FrameLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT,
                    Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL,
                ),
            )
            adView.visibility = View.GONE
            adView.loadAd(AdRequest.Builder().build())
        }
    }

    @UsedByGodot
    fun showBanner() {
        val host = activity ?: return
        host.runOnUiThread {
            val ad = bannerView
            if (ad == null) {
                emitSignal("ad_failed_to_show", BANNER, "", "NOT_READY")
                return@runOnUiThread
            }
            ad.visibility = View.VISIBLE
            bannerContainer?.visibility = View.VISIBLE
            emitSignal("ad_showed", BANNER, "")
        }
    }

    @UsedByGodot
    fun hideBanner() {
        val host = activity ?: return
        host.runOnUiThread {
            bannerView?.visibility = View.GONE
        }
    }

    @UsedByGodot
    fun destroyBanner() {
        val host = activity ?: return
        host.runOnUiThread { destroyBannerView(host) }
    }

    private fun adaptiveBannerSize(host: Activity): AdSize {
        val display = host.windowManager.defaultDisplay
        val metrics = android.util.DisplayMetrics()
        @Suppress("DEPRECATION")
        display.getMetrics(metrics)
        val widthPx = metrics.widthPixels.toFloat()
        val density = metrics.density
        val adWidth = (widthPx / density).toInt().coerceAtLeast(1)
        return AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(host, adWidth)
    }

    private fun ensureBannerContainer(host: Activity): FrameLayout {
        bannerContainer?.let { return it }
        val root = host.findViewById<ViewGroup>(android.R.id.content)
        val container = FrameLayout(host)
        container.layoutParams = FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT,
        )
        container.isClickable = false
        container.isFocusable = false
        // Keep the anchored banner above the navigation bar / gesture area.
        container.setPadding(0, 0, 0, bottomInsetPx(host))
        container.setOnApplyWindowInsetsListener { view, insets ->
            view.setPadding(0, 0, 0, bottomInsetPx(host, insets))
            insets
        }
        root.addView(container)
        bannerContainer = container
        return container
    }

    private fun bottomInsetPx(host: Activity, given: android.view.WindowInsets? = null): Int {
        val insets = given ?: host.window?.decorView?.rootWindowInsets ?: return 0
        return if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.R) {
            insets.getInsets(android.view.WindowInsets.Type.systemBars() or android.view.WindowInsets.Type.displayCutout()).bottom
        } else {
            @Suppress("DEPRECATION")
            insets.systemWindowInsetBottom
        }
    }

    private fun destroyBannerView(host: Activity) {
        bannerView?.destroy()
        bannerView = null
        bannerLoading = false
        bannerContainer?.let { container ->
            (container.parent as? ViewGroup)?.removeView(container)
        }
        bannerContainer = null
    }

    private fun callback(format: String, requestId: String) = object : FullScreenContentCallback() {
        override fun onAdShowedFullScreenContent() {
            emitSignal("ad_showed", format, requestId)
        }

        override fun onAdFailedToShowFullScreenContent(error: AdError) {
            emitSignal("ad_failed_to_show", format, requestId, error.message)
        }

        override fun onAdDismissedFullScreenContent() {
            emitSignal("ad_dismissed", format, requestId)
        }
    }

    private fun emitConsent(status: String, error: String) {
        val host: Activity? = activity
        val info = host?.let { UserMessagingPlatform.getConsentInformation(it) }
        val optionsRequired = info?.privacyOptionsRequirementStatus ==
            ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED
        emitSignal("consent_updated", status, info?.canRequestAds() == true, optionsRequired, error)
    }

    private fun statusName(info: ConsentInformation): String = when (info.consentStatus) {
        ConsentInformation.ConsentStatus.OBTAINED -> "OBTAINED"
        ConsentInformation.ConsentStatus.NOT_REQUIRED -> "NOT_REQUIRED"
        ConsentInformation.ConsentStatus.REQUIRED -> "REQUIRED"
        else -> "UNKNOWN"
    }

    private companion object {
        const val REWARDED = "rewarded"
        const val INTERSTITIAL = "interstitial"
        const val BANNER = "banner"
    }
}
