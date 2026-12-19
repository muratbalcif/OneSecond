extends RefCounted

## OS-39 production ads completion: interstitial cadence (every 5th eligible run, 120 s), competitive
## exclusions, combined currency cap (5/day), daily bonus once, signed-in rewarded profile (regression), online
## SSV-pending → server grant, late reward after dismiss, analytics funnel, banner height, EN/TR strings.

const KEYS: Array[String] = ["ADS_DAILY_BONUS", "ADS_DAILY_BONUS_READY", "ADS_DAILY_BONUS_CLAIMED", "ADS_RETRY",
	"ADS_UNAVAILABLE_RETRY", "ADS_TAP_TO_RETRY", "ADS_VERIFYING_REWARD"]
const DAY: String = "2026-12-06"

var _check: Callable
var _runner: Node


class SsvProvider extends MockAdProvider:
	var ssv: Dictionary = {}
	var height_px: int = 0

	func prepare_ssv(request_id: String, user_id: String, custom_data: String) -> void:
		ssv[request_id] = [user_id, custom_data]

	func supports_ssv() -> bool:
		return true

	func banner_height_px() -> int:
		return height_px


func run(runner: Node, check: Callable, _directory: String) -> void:
	_runner = runner
	_check = check
	_interstitial_cadence()
	_competitive_exclusions()
	await _currency_limits()
	await _ssv_and_late_reward()
	_signed_in_profile()
	_analytics()
	_banner_height()
	_translations()


func _config() -> AdConfig:
	return load("res://data/monetization/ad_config.tres") as AdConfig


func _context(mode: String = "classic") -> AdRequestContext:
	var context := AdRequestContext.create("interstitial_natural_game_over", "local-profile", "", mode)
	context.foreground = true
	context.consent_permits_ads = true
	context.ad_ready = true
	context.result_presented = true
	context.natural_game_over = true
	return context


func _interstitial_cadence() -> void:
	var policy := AdFrequencyPolicy.new(_config())
	var shown: Array[int] = []
	var clock: int = 1_000_000
	for run: int in range(1, 16):
		policy.record_completed_run(DAY, "classic", true)
		clock += 10_000
		if policy.can_show_interstitial(_context(), DAY, clock):
			shown.append(run)
			policy.record_interstitial_shown(DAY, clock)
	_check.call(shown == [3, 6, 9, 12, 15], "interstitial after every 3rd eligible game, even ten-second ones (shown on %s)" % [shown])
	var slow := _config().duplicate() as AdConfig
	slow.interstitial_min_interval_seconds = 120
	var tight := AdFrequencyPolicy.new(slow)
	for _i: int in 3:
		tight.record_completed_run(DAY, "classic", true)
	tight.record_interstitial_shown(DAY, 5_000_000)
	for _i: int in 3:
		tight.record_completed_run(DAY, "classic", true)
	_check.call(not tight.can_show_interstitial(_context(), DAY, 5_000_000 + 119_000) \
		and tight.can_show_interstitial(_context(), DAY, 5_000_000 + 121_000), "120 s interstitial cooldown")


func _competitive_exclusions() -> void:
	var placement := AdPlacementPolicy.new()
	var blocked: Array[String] = []
	for mode: String in ["ranked", "ranked_duel", "duel", "daily", "ai_battle", "practice", "zen", "unknown_mode"]:
		if placement.allows_interstitial_mode(mode):
			blocked.append(mode)
	_check.call(blocked.is_empty() and placement.allows_interstitial_mode("classic") \
		and placement.allows_interstitial_mode("survival"), "interstitials only after local casual modes (%s)" % [blocked])
	var policy := AdFrequencyPolicy.new(_config())
	for _i: int in 5:
		policy.record_completed_run(DAY, "ranked", true)
		policy.record_completed_run(DAY, "daily", true)
	_check.call(policy.completed_runs() == 0, "competitive runs never advance the interstitial counter")
	var started: bool = MonetizationService.show_game_over_continue_ad("session-x", "ranked") \
		or MonetizationService.show_game_over_double_score_ad("session-x", "duel", 10)
	_check.call(not started, "revive and score multiplier ads are refused for competitive modes")


func _reward_service(provider: AdProvider, profile: String, handler: Callable) -> RewardedAdService:
	var config: Resource = load("res://data/monetization/reward_config.tres")
	var ad_config := _config().duplicate() as AdConfig
	ad_config.set("rewarded_max_per_day", 50)
	ad_config.set("rewarded_cooldown_seconds", 0)
	var frequency := AdFrequencyPolicy.new(ad_config)
	var reward_config: Resource = config.duplicate()
	reward_config.set("rewarded_cooldown_seconds", 0)
	reward_config.set("rewarded_max_per_day", 50)
	var service := RewardedAdService.new(provider, frequency, RewardTransactionStore.new({}, func(_d: Dictionary) -> bool: return true), handler, reward_config,
		Callable(), FullscreenCoordinator.new(), func(_c: AdRequestContext) -> bool: return true)
	service.set_current_profile(profile)
	return service


func _watch(service: RewardedAdService, provider: MockAdProvider, placement: String, type: String, amount: int,
		profile: String = "local-profile", earned: bool = true) -> String:
	provider.load_rewarded(placement)
	var context := AdRequestContext.create(placement, profile)
	context.foreground = true
	context.consent_permits_ads = true
	context.ad_ready = true
	var request_id: String = service.request_reward(context, type, amount, DAY, Time.get_ticks_msec())
	if not request_id.is_empty():
		provider.finish_rewarded(request_id, placement, earned, type, amount)
	return request_id


func _currency_limits() -> void:
	var provider := MockAdProvider.new()
	provider.initialize(null)
	var granted: Array[int] = [0]
	var service := _reward_service(provider, "local-profile", func(_t: Dictionary) -> bool:
		granted[0] += 1
		return true)
	_check.call(not _watch(service, provider, "rewarded_daily_bonus", "daily_bonus", 50).is_empty(), "daily bonus +50 SC is offered")
	_check.call(_watch(service, provider, "rewarded_daily_bonus", "daily_bonus", 50).is_empty(), "daily bonus only once per day")
	var shop: int = 0
	for _i: int in 6:
		if not _watch(service, provider, "rewarded_shop_bonus", "shop_bonus", 25).is_empty():
			shop += 1
	_check.call(shop == 4 and granted[0] == 5 and service.currency_rewards_today(DAY) == 5,
		"shop +25 SC and daily +50 SC share a combined limit of 5 per day (shop granted %d)" % shop)
	_check.call(_watch(service, provider, "rewarded_shop_bonus", "shop_bonus", 30).is_empty(),
		"client cannot change the reward amount")
	service.dispose()
	await _runner.get_tree().process_frame


func _ssv_and_late_reward() -> void:
	var provider := SsvProvider.new()
	provider.initialize(null)
	var service := _reward_service(provider, "player-123", func(_t: Dictionary) -> bool: return false)
	var request_id: String = _watch(service, provider, "rewarded_shop_bonus", "shop_bonus", 25, "player-123")
	var row: Dictionary = service.transaction(request_id)
	_check.call(row.get("state") == "REWARD_PENDING" and service.mark_ssv_pending(request_id) \
		and service.ssv_pending().size() == 1, "online currency reward waits for the server (SSV pending, no local grant)")
	_check.call(service.complete_server_grant(request_id, true) and service.transaction(request_id).get("grant_status") == "GRANTED" \
		and service.transaction(request_id).get("verification_status") == "SERVER_VERIFIED" \
		and not service.complete_server_grant(request_id, true), "server grant settles the reward exactly once")
	# A reward that AdMob reports right after the dismiss callback is still honoured.
	var late := MockAdProvider.new()
	late.initialize(null)
	var paid: Array[int] = [0]
	var local := _reward_service(late, "local-profile", func(_t: Dictionary) -> bool:
		paid[0] += 1
		return true)
	late.load_rewarded("rewarded_shop_bonus")
	var context := AdRequestContext.create("rewarded_shop_bonus", "local-profile")
	context.foreground = true
	context.consent_permits_ads = true
	context.ad_ready = true
	var late_id: String = local.request_reward(context, "shop_bonus", 25, DAY, Time.get_ticks_msec())
	var dismissed := AdResult.new()
	dismissed.request_id = late_id
	dismissed.placement_id = "rewarded_shop_bonus"
	dismissed.format = AdFormat.Value.REWARDED
	dismissed.event_type = &"AD_DISMISSED"
	late.ad_event.emit(dismissed)
	late.finish_rewarded(late_id, "rewarded_shop_bonus", true, "shop_bonus", 25)
	await _runner.get_tree().create_timer(RewardedAdService.LATE_REWARD_GRACE_SEC + 0.2).timeout
	_check.call(paid[0] == 1 and local.transaction(late_id).get("grant_status") == "GRANTED",
		"a reward reported just after dismiss is granted, not lost")
	service.dispose()
	local.dispose()


func _signed_in_profile() -> void:
	var saved: Dictionary = OnlineService.player.duplicate()
	OnlineService.player = {"id": "11111111-2222-4333-8444-555555555555"}
	MonetizationService._update_active_profile()
	var profile: String = MonetizationService.rewarded_ads.get("_current_profile_id")
	_check.call(profile == "11111111-2222-4333-8444-555555555555" and profile == MonetizationService._active_profile_id(),
		"signed-in players get rewarded ads (regression: profile was \"\" vs \"local-profile\")")
	OnlineService.player = saved
	MonetizationService._update_active_profile()
	_check.call(MonetizationService.rewarded_ads.get("_current_profile_id") == "local-profile", "signed-out falls back to local-profile")


func _analytics() -> void:
	var analytics := AdAnalytics.new()
	var events: Array[String] = []
	analytics.event_logged.connect(func(event: String, _p: Dictionary) -> void: events.append(event))
	for kind: StringName in [&"AD_LOADED", &"AD_SHOW_STARTED", &"AD_REWARD_EARNED", &"AD_DISMISSED", &"AD_LOAD_FAILED"]:
		var result := AdResult.new()
		result.format = AdFormat.Value.REWARDED
		result.event_type = kind
		analytics.on_ad_event(result)
	analytics.record("request", "interstitial", "interstitial_natural_game_over")
	_check.call(events == ["load", "impression", "reward_earned", "completed", "load_failed", "request"] \
		and analytics.count("rewarded", "impression") == 1, "analytics covers requests, impressions, failures, completions, rewards")


func _banner_height() -> void:
	var provider := SsvProvider.new()
	provider.initialize(null)
	var banner := BannerController.new(provider, _config(), AdPlacementPolicy.new(), AdEntitlementPolicy.new(), null,
		Callable(), Callable())
	_check.call(banner._banner_height() == int(_config().banner_reserved_height), "banner uses the configured height until the native size is known")
	provider.height_px = 400
	var window_height: int = DisplayServer.window_get_size().y
	var fallback: int = int(_config().banner_reserved_height)
	var expected: int = fallback if window_height <= 0 \
		else maxi(fallback, ceili(400.0 * _runner.get_tree().root.get_visible_rect().size.y / float(window_height)))
	_check.call(banner._banner_height() == expected and (window_height <= 0 or expected > fallback),
		"banner reservation follows the native adaptive height + nav-bar inset")
	banner.dispose()


func _translations() -> void:
	var missing: Array[String] = []
	for locale: String in ["en", "tr"]:
		TranslationServer.set_locale(locale)
		for key: String in KEYS:
			if TranslationServer.translate(key) == key:
				missing.append("%s:%s" % [locale, key])
	TranslationServer.set_locale("en")
	_check.call(missing.is_empty(), "ad loading/unavailable/retry/verifying strings exist in EN and TR (%s)" % ", ".join(missing))
