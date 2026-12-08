extends SceneTree

## Drives AdMobAdProvider with a fake Android bridge and checks the events the ad services rely on.

class FakeBridge extends Object:
	signal consent_updated(status: String, can_request_ads: bool, privacy_options_required: bool, error: String)
	signal initialized
	signal ad_loaded(format: String)
	signal ad_failed_to_load(format: String, code: int, message: String)
	signal ad_showed(format: String, request_id: String)
	signal ad_failed_to_show(format: String, request_id: String, message: String)
	signal ad_dismissed(format: String, request_id: String)
	signal reward_earned(request_id: String, type: String, amount: int)
	var rewarded_ready: bool
	var calls: Array[String] = []

	func requestConsent(_device: String, _eea: bool) -> void: calls.append("consent")
	func initialize(_ids: String) -> void: calls.append("initialize")
	func loadRewarded(unit: String) -> void: calls.append("loadRewarded:" + unit)
	func loadInterstitial(unit: String) -> void: calls.append("loadInterstitial:" + unit)
	func loadBanner(unit: String) -> void: calls.append("loadBanner:" + unit)
	func isRewardedReady() -> bool: return rewarded_ready
	func isInterstitialReady() -> bool: return false
	func showRewarded(request_id: String) -> void: calls.append("showRewarded:" + request_id)
	func showInterstitial(request_id: String) -> void: calls.append("showInterstitial:" + request_id)
	func showBanner() -> void: calls.append("showBanner")
	func hideBanner() -> void: calls.append("hideBanner")
	func destroyBanner() -> void: calls.append("destroyBanner")

var _checks: int
var _failures: int


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bridge := FakeBridge.new()
	var provider := AdMobAdProvider.new(bridge)
	provider.rewards_by_placement = {"rewarded_shop_bonus": ["shop_bonus", 25]}
	var events: Array[AdResult] = []
	provider.ad_event.connect(func(result: AdResult) -> void: events.append(result))
	var consent: Array = []
	provider.consent_result.connect(func(status: String, can: bool, options: bool) -> void: consent.append([status, can, options]))

	var config := AdConfig.new()
	config.android_rewarded_ad_unit_id = "real-rewarded"
	config.production_ads_enabled = true
	config.test_ads_enabled = true
	provider.initialize(config)
	bridge.initialized.emit()
	await process_frame
	_check(provider.is_initialized(), "bridge initialization marks the provider ready")
	_check(bridge.calls.has("loadRewarded:" + AdMobAdProvider.TEST_REWARDED), "test builds load Google's demo rewarded unit")

	bridge.consent_updated.emit("OBTAINED", true, true, "")
	await process_frame
	_check(consent == [["OBTAINED", true, true]], "consent results reach the consent service contract")

	bridge.rewarded_ready = true
	_check(provider.is_rewarded_ready("rewarded_shop_bonus"), "readiness comes from the bridge")
	provider.show_rewarded("rewarded_shop_bonus", "req-1")
	_check(provider.is_presenting(), "showing an ad marks the provider as presenting")
	bridge.reward_earned.emit("req-1", "coins", 1)
	bridge.ad_dismissed.emit("rewarded", "req-1")
	await process_frame
	var reward: Array[AdResult] = events.filter(func(item: AdResult) -> bool: return item.event_type == &"AD_REWARD_EARNED")
	_check(reward.size() == 1 and reward[0].reward_type == "shop_bonus" and reward[0].reward_amount == 25
		and reward[0].placement_id == "rewarded_shop_bonus" and reward[0].request_id == "req-1",
		"rewards use the placement's configured payout, not AdMob's reward item")
	_check(not provider.is_presenting() and events[-1].event_type == &"AD_DISMISSED", "dismissal ends the presentation")
	_check(bridge.calls.count("loadRewarded:" + AdMobAdProvider.TEST_REWARDED) == 2, "a dismissed rewarded ad is reloaded")

	provider.show_rewarded("unknown_placement", "req-2")
	bridge.reward_earned.emit("req-2", "coins", 1)
	await process_frame
	_check(events.filter(func(item: AdResult) -> bool: return item.request_id == "req-2" \
		and item.event_type == &"AD_REWARD_EARNED").is_empty(), "unknown placements never grant a reward")

	bridge.ad_dismissed.emit("rewarded", "req-2")
	await process_frame
	provider.load_guard = func(_format: String, _placement: String) -> bool: return false
	bridge.rewarded_ready = false
	var calls_before: int = bridge.calls.size()
	provider.resume()
	_check(bridge.calls.size() == calls_before, "live policy can suppress native preload and retry requests")
	provider.load_guard = func(format: String, _placement: String) -> bool: return format == "rewarded"
	provider.resume()
	_check(bridge.calls.size() == calls_before + 1 and bridge.calls[-1].begins_with("loadRewarded:"),
		"restored policy resumes preloading only allowed formats")

	bridge.free()
	print("OS-12 AdMob provider: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL ", description)
