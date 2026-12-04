extends SceneTree

var _checks: int
var _failures: int


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var policy_script: Script = load("res://services/monetization/ad_frequency_policy.gd")
	_check(policy_script != null, "ad frequency policy is available")
	if policy_script == null:
		print("OS-12 ad frequency: %d checks, %d failures" % [_checks, _failures])
		quit(1)
		return
	var config: Resource = load("res://data/monetization/ad_config.tres")
	var policy: Object = policy_script.new(config)
	var context_script: Script = load("res://core/monetization/ad_request_context.gd")
	var context: Object = _eligible_context(context_script)
	var day := "2026-11-30"
	# OS-14: skip first 2 eligible runs, then show on every 3rd (3, 6, 9…).
	policy.record_completed_run(day, "classic", true)
	policy.record_completed_run(day, "classic", true)
	_check(not policy.can_show_interstitial(context, day, 500000), "first two runs stay in the grace window")
	policy.record_completed_run(day, "classic", true)
	_check(policy.can_show_interstitial(context, day, 500000), "third completed run may show interstitial")
	policy.record_interstitial_shown(day, 500000)
	_check(not policy.can_show_interstitial(context, day, 619999), "120 second cooldown blocks a second interstitial")
	_check(policy.can_show_interstitial(context, day, 620000), "interstitial becomes eligible at 120 seconds")
	policy.record_completed_run(day, "classic", true)
	policy.record_completed_run(day, "classic", true)
	_check(not policy.can_show_interstitial(context, day, 620000), "runs that are not multiples of every_n stay blocked")
	policy.record_completed_run(day, "classic", true)
	_check(policy.can_show_interstitial(context, day, 620000), "sixth completed run matches every_n cadence")
	for blocked: Dictionary in [
		{"game_mode": "zen"}, {"game_mode": "ranked_duel"}, {"game_mode": "practice"}, {"foreground": false},
		{"result_presented": false}, {"natural_game_over": false}, {"round_active": true},
		{"purchase_active": true}, {"owns_remove_ads": true}, {"consent_permits_ads": false},
		{"ad_ready": false}, {"fullscreen_active": true}, {"abandoned": true}, {"technical_error": true},
	]:
		context = _eligible_context(context_script)
		for property_name: String in blocked:
			context.set(property_name, blocked[property_name])
		_check(not policy.can_show_interstitial(context, day, 620000), "ineligible context never shows an interstitial")
	_check(policy.can_show_rewarded(day, 500000), "rewarded is eligible with available allowance")
	for index: int in range(8):
		policy.record_rewarded_shown(day, 500000 + index * 60000)
	_check(not policy.can_show_rewarded(day, 1000000), "rewarded daily cap is eight")
	var restored: Object = policy_script.new(config, policy.export_data())
	_check(not restored.can_show_rewarded(day, 1200000), "rewarded daily cap survives save restore")
	_check(not restored.can_show_rewarded("2026-11-29", 1200000), "clock rollback does not reset daily cap")
	_check(restored.can_show_rewarded("2026-12-01", 1200000), "new UTC day resets rewarded allowance")
	var enabled_config: Resource = config.duplicate()
	enabled_config.ads_enabled = true
	enabled_config.interstitial_enabled = true
	var provider := MockAdProvider.new()
	provider.initialize(enabled_config)
	provider.load_interstitial("interstitial_natural_game_over")
	var runs_policy := AdFrequencyPolicy.new(enabled_config)
	for run_index: int in 3:
		runs_policy.record_completed_run("2026-11-30", "classic", true)
	var fullscreen := FullscreenCoordinator.new()
	var ad_service := AdService.new(provider, runs_policy, enabled_config, fullscreen)
	var safe_context := _eligible_context(context_script) as AdRequestContext
	safe_context.placement_id = "interstitial_natural_game_over"
	var request_id: String = ad_service.request_interstitial(safe_context, "2026-11-30", 500000)
	_check(not request_id.is_empty() and fullscreen.is_active(), "eligible natural game-over interstitial enters fullscreen coordinator")
	_check(ad_service.request_interstitial(safe_context, "2026-11-30", 500001).is_empty(), "duplicate fullscreen presentation is rejected")
	_check(provider.finish_interstitial(request_id, safe_context.placement_id), "mock interstitial closes the active request")
	_check(not fullscreen.is_active(), "closed interstitial releases fullscreen state")
	var round_context := safe_context.duplicate() as AdRequestContext
	round_context.round_active = true
	_check(ad_service.request_interstitial(round_context, "2026-11-30", 700000).is_empty(), "round-active interstitial request is rejected")
	ad_service.dispose()
	provider.dispose()
	print("OS-12 ad frequency: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)


func _eligible_context(context_script: Script) -> Object:
	var context: Object = context_script.new()
	context.game_mode = "classic"
	context.foreground = true
	context.result_presented = true
	context.natural_game_over = true
	context.ad_ready = true
	context.consent_permits_ads = true
	return context
