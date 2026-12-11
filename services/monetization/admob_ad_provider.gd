class_name AdMobAdProvider
extends AdProvider

## Talks to the OneSecondMonetization singleton (Android plugin or iOS GDExtension). Frequency, consent and reward rules stay in the services.

signal consent_result(status: String, can_request_ads: bool, privacy_options_required: bool)

const SINGLETON: String = "OneSecondMonetization"
# Google's public demo units; they always fill and never count as invalid traffic.
const TEST_REWARDED: String = "ca-app-pub-3940256099942544/5224354917"
const TEST_INTERSTITIAL: String = "ca-app-pub-3940256099942544/1033173712"
const TEST_BANNER: String = "ca-app-pub-3940256099942544/6300978111"
const TEST_REWARDED_IOS: String = "ca-app-pub-3940256099942544/1712485313"
const TEST_INTERSTITIAL_IOS: String = "ca-app-pub-3940256099942544/4411468910"
const TEST_BANNER_IOS: String = "ca-app-pub-3940256099942544/2435281174"
const RETRY_SECONDS: int = 30

## placement_id -> [reward_type, amount]; AdMob's own reward item is ignored so the console setting cannot change payouts.
var rewards_by_placement: Dictionary = {}
var load_guard: Callable
var _bridge: Object
var _config: AdConfig
var _rewarded_unit: String = ""
var _interstitial_unit: String = ""
var _banner_unit: String = ""
var _presenting: bool
var _placements: Dictionary = {}
var _attempts: Dictionary = {"rewarded": 0, "interstitial": 0, "banner": 0}
var _banner_ready: bool
var _banner_visible: bool
var _banner_requested: bool
var _ssv: Dictionary = {} # request_id -> [user_id, custom_data]


static func available() -> bool:
	return Engine.has_singleton(SINGLETON)


func _init(bridge: Object = null) -> void:
	_bridge = bridge if bridge != null else Engine.get_singleton(SINGLETON) if available() else null
	if _bridge == null:
		return
	_bridge.connect("consent_updated", _on_consent_updated, CONNECT_DEFERRED)
	_bridge.connect("initialized", _on_initialized, CONNECT_DEFERRED)
	_bridge.connect("ad_loaded", _on_loaded, CONNECT_DEFERRED)
	_bridge.connect("ad_failed_to_load", _on_load_failed, CONNECT_DEFERRED)
	_bridge.connect("ad_showed", _on_showed, CONNECT_DEFERRED)
	_bridge.connect("ad_failed_to_show", _on_show_failed, CONNECT_DEFERRED)
	_bridge.connect("ad_dismissed", _on_dismissed, CONNECT_DEFERRED)
	_bridge.connect("reward_earned", _on_reward_earned, CONNECT_DEFERRED)


## Consent provider contract used by ConsentService.
func request_consent_info_update() -> void:
	if _bridge == null:
		consent_result.emit("UNKNOWN", false, false)
		return
	_bridge.call("requestConsent", "", false)


func show_privacy_options() -> void:
	if _bridge != null:
		_bridge.call("showPrivacyOptions")


func initialize(config: Resource) -> void:
	_config = config as AdConfig
	if _bridge == null or _config == null:
		initialization_failed.emit("PROVIDER_UNAVAILABLE")
		return
	var production: bool = _config.production_ads_enabled and not _config.test_ads_enabled and not OS.is_debug_build()
	var ios: bool = OS.has_feature("ios")
	_rewarded_unit = (_config.ios_rewarded_ad_unit_id if ios else _config.android_rewarded_ad_unit_id) if production \
		else (TEST_REWARDED_IOS if ios else TEST_REWARDED)
	_interstitial_unit = (_config.ios_interstitial_ad_unit_id if ios else _config.android_interstitial_ad_unit_id) if production \
		else (TEST_INTERSTITIAL_IOS if ios else TEST_INTERSTITIAL)
	_banner_unit = (_config.ios_banner_ad_unit_id if ios else _config.android_banner_ad_unit_id) if production \
		else (TEST_BANNER_IOS if ios else TEST_BANNER)
	_bridge.call("initialize", "")


func is_presenting() -> bool:
	return _presenting


func load_rewarded(placement_id: String) -> void:
	if _initialized and not _rewarded_unit.is_empty() \
			and (not load_guard.is_valid() or bool(load_guard.call("rewarded", placement_id))):
		_bridge.call("loadRewarded", _rewarded_unit)


func is_rewarded_ready(_placement_id: String) -> bool:
	return _initialized and bool(_bridge.call("isRewardedReady"))


func show_rewarded(placement_id: String, request_id: String) -> void:
	_placements[request_id] = placement_id
	_presenting = true
	var ssv: Array = _ssv.get(request_id, [])
	_ssv.erase(request_id)
	if ssv.size() == 2 and supports_ssv():
		_bridge.call("showRewardedSsv", request_id, str(ssv[0]), str(ssv[1]))
	else:
		_bridge.call("showRewarded", request_id)


func prepare_ssv(request_id: String, user_id: String, custom_data: String) -> void:
	if not request_id.is_empty():
		_ssv[request_id] = [user_id, custom_data]


func banner_height_px() -> int:
	return int(_bridge.call("bannerHeightPx")) if _bridge != null and _bridge.has_method("bannerHeightPx") else 0


func supports_ssv() -> bool:
	return _bridge != null and _bridge.has_method("showRewardedSsv")


func resume() -> void:
	if not _initialized or _presenting:
		return
	for format: String in _attempts.keys():
		_attempts[format] = 0
	if not is_rewarded_ready(""):
		load_rewarded("")
	if not is_interstitial_ready(""):
		load_interstitial("")
	if _banner_requested and not _banner_ready:
		_bridge.call("loadBanner", _banner_unit)


func load_interstitial(placement_id: String) -> void:
	if _initialized and not _interstitial_unit.is_empty() \
			and (not load_guard.is_valid() or bool(load_guard.call("interstitial", placement_id))):
		_bridge.call("loadInterstitial", _interstitial_unit)


func is_interstitial_ready(_placement_id: String) -> bool:
	return _initialized and bool(_bridge.call("isInterstitialReady"))


func show_interstitial(placement_id: String, request_id: String) -> void:
	_placements[request_id] = placement_id
	_presenting = true
	_bridge.call("showInterstitial", request_id)


func load_banner(_placement_id: String) -> void:
	if not _initialized or _banner_unit.is_empty() or _bridge == null:
		_emit("banner", "", AdState.Value.FAILED, &"AD_LOAD_FAILED", "PROVIDER_UNAVAILABLE")
		return
	_banner_requested = true
	if _banner_ready:
		_emit("banner", "", AdState.Value.READY, &"AD_LOADED")
		return
	_bridge.call("loadBanner", _banner_unit)


func show_banner(_placement_id: String) -> void:
	if _bridge == null or not _banner_ready:
		_emit("banner", "", AdState.Value.FAILED, &"AD_SHOW_FAILED", "NOT_READY")
		return
	_bridge.call("showBanner")
	_banner_visible = true


func hide_banner() -> void:
	if _bridge != null:
		_bridge.call("hideBanner")
	_banner_visible = false


func destroy_banner() -> void:
	if _bridge != null:
		_bridge.call("destroyBanner")
	_banner_ready = false
	_banner_visible = false


func set_privacy_configuration(_configuration: Dictionary) -> void:
	pass


func dispose() -> void:
	destroy_banner()
	_initialized = false
	_presenting = false
	_placements.clear()
	_ssv.clear()


func _on_consent_updated(status: String, can_request_ads: bool, privacy_options_required: bool, error: String) -> void:
	if not error.is_empty():
		push_warning("Consent update: %s" % error)
	consent_result.emit(status, can_request_ads, privacy_options_required)


func _on_initialized() -> void:
	_initialized = true
	initialization_completed.emit()
	load_rewarded("")
	load_interstitial("")


func _on_loaded(format: String) -> void:
	_attempts[format] = 0
	if format == "banner":
		_banner_ready = true
	_emit(format, "", AdState.Value.READY, &"AD_LOADED")


func _on_load_failed(format: String, code: int, message: String) -> void:
	if format == "banner":
		_banner_ready = false
	_emit(format, "", AdState.Value.FAILED, &"AD_LOAD_FAILED", "LOAD_%d" % code)
	push_warning("%s ad failed to load (%d): %s" % [format, code, message])
	var attempt: int = int(_attempts.get(format, 0)) + 1
	_attempts[format] = attempt
	if _config == null or attempt > _config.retry_max_attempts:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.create_timer(RETRY_SECONDS * attempt).timeout.connect(_reload.bind(format))


func _on_showed(format: String, request_id: String) -> void:
	_emit(format, request_id, AdState.Value.SHOWING, &"AD_SHOW_STARTED")


func _on_show_failed(format: String, request_id: String, message: String) -> void:
	if format != "banner":
		_presenting = false
	_emit(format, request_id, AdState.Value.FAILED, &"AD_SHOW_FAILED", message)
	_placements.erase(request_id)
	if format != "banner":
		_reload(format)


func _on_dismissed(format: String, request_id: String) -> void:
	_presenting = false
	_emit(format, request_id, AdState.Value.IDLE, &"AD_DISMISSED")
	_placements.erase(request_id)
	_reload(format)


func _on_reward_earned(request_id: String, _type: String, _amount: int) -> void:
	var reward: Array = rewards_by_placement.get(_placements.get(request_id, ""), [])
	if reward.size() != 2:
		return
	var result: AdResult = _result("rewarded", request_id, AdState.Value.READY, &"AD_REWARD_EARNED")
	result.reward_type = str(reward[0])
	result.reward_amount = int(reward[1])
	ad_event.emit(result)


func _reload(format: String) -> void:
	match format:
		"rewarded":
			load_rewarded("")
		"interstitial":
			load_interstitial("")
		"banner":
			if _banner_requested and not _banner_ready and _initialized and _bridge != null:
				_bridge.call("loadBanner", _banner_unit)


func _emit(format: String, request_id: String, state: AdState.Value, event: StringName, error: String = "") -> void:
	var result: AdResult = _result(format, request_id, state, event)
	result.error_code = error
	ad_event.emit(result)


func _result(format: String, request_id: String, state: AdState.Value, event: StringName) -> AdResult:
	var result := AdResult.new()
	result.request_id = request_id
	result.placement_id = str(_placements.get(request_id, ""))
	match format:
		"rewarded":
			result.format = AdFormat.Value.REWARDED
		"banner":
			result.format = AdFormat.Value.BANNER
		_:
			result.format = AdFormat.Value.INTERSTITIAL
	result.state = state
	result.event_type = event
	return result
