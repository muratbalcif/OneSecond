class_name AdMobAdProvider
extends AdProvider

## Talks to the OneSecondMonetization Android singleton. Frequency, consent and reward rules stay in the services.

signal consent_result(status: String, can_request_ads: bool, privacy_options_required: bool)

const SINGLETON: String = "OneSecondMonetization"
# Google's public demo units; they always fill and never count as invalid traffic.
const TEST_REWARDED: String = "ca-app-pub-3940256099942544/5224354917"
const TEST_INTERSTITIAL: String = "ca-app-pub-3940256099942544/1033173712"
const RETRY_SECONDS: int = 30

## placement_id -> [reward_type, amount]; AdMob's own reward item is ignored so the console setting cannot change payouts.
var rewards_by_placement: Dictionary = {}
var _bridge: Object
var _config: AdConfig
var _rewarded_unit: String = ""
var _interstitial_unit: String = ""
var _presenting: bool
var _placements: Dictionary = {}
var _attempts: Dictionary = {"rewarded": 0, "interstitial": 0}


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
	_rewarded_unit = _config.android_rewarded_ad_unit_id if production else TEST_REWARDED
	_interstitial_unit = _config.android_interstitial_ad_unit_id if production else TEST_INTERSTITIAL
	_bridge.call("initialize", "")


func is_presenting() -> bool:
	return _presenting


func load_rewarded(_placement_id: String) -> void:
	if _initialized and not _rewarded_unit.is_empty():
		_bridge.call("loadRewarded", _rewarded_unit)


func is_rewarded_ready(_placement_id: String) -> bool:
	return _initialized and bool(_bridge.call("isRewardedReady"))


func show_rewarded(placement_id: String, request_id: String) -> void:
	_placements[request_id] = placement_id
	_presenting = true
	_bridge.call("showRewarded", request_id)


func load_interstitial(_placement_id: String) -> void:
	if _initialized and not _interstitial_unit.is_empty():
		_bridge.call("loadInterstitial", _interstitial_unit)


func is_interstitial_ready(_placement_id: String) -> bool:
	return _initialized and bool(_bridge.call("isInterstitialReady"))


func show_interstitial(placement_id: String, request_id: String) -> void:
	_placements[request_id] = placement_id
	_presenting = true
	_bridge.call("showInterstitial", request_id)


# shortcut: banners are not bridged yet; add a BannerView in the plugin before enabling banner_enabled.
func load_banner(_placement_id: String) -> void:
	pass


func show_banner(_placement_id: String) -> void:
	pass


func hide_banner() -> void:
	pass


func destroy_banner() -> void:
	pass


func set_privacy_configuration(_configuration: Dictionary) -> void:
	pass


func dispose() -> void:
	_initialized = false
	_presenting = false
	_placements.clear()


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
	_emit(format, "", AdState.Value.READY, &"AD_LOADED")


func _on_load_failed(format: String, code: int, message: String) -> void:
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
	_presenting = false
	_emit(format, request_id, AdState.Value.FAILED, &"AD_SHOW_FAILED", message)
	_placements.erase(request_id)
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
	if format == "rewarded":
		load_rewarded("")
	else:
		load_interstitial("")


func _emit(format: String, request_id: String, state: AdState.Value, event: StringName, error: String = "") -> void:
	var result: AdResult = _result(format, request_id, state, event)
	result.error_code = error
	ad_event.emit(result)


func _result(format: String, request_id: String, state: AdState.Value, event: StringName) -> AdResult:
	var result := AdResult.new()
	result.request_id = request_id
	result.placement_id = str(_placements.get(request_id, ""))
	result.format = AdFormat.Value.REWARDED if format == "rewarded" else AdFormat.Value.INTERSTITIAL
	result.state = state
	result.event_type = event
	return result
