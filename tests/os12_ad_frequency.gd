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
	config = config.duplicate()
	config.set("interstitial_min_interval_seconds", 120)
	var policy: Object = policy_script.new(config)
	var context_script: Script = load("res://core/monetization/ad_request_context.gd")
	var context: Object = _eligible_context(context_script)
	var day := "2026-11-30"
	# Interstitials show on every 3rd eligible run (3, 6, 9…).
	for _i: int in 2:
		policy.record_completed_run(day, "classic", true)
	_check(not policy.can_show_interstitial(context, day, 500000), "first two runs stay ad-free")
	policy.record_completed_run(day, "classic", true)
	_check(policy.can_show_interstitial(context, day, 500000), "third completed run may show interstitial")
	policy.record_interstitial_shown(day, 500000)
	_check(not policy.can_show_interstitial(context, day, 619999), "120 second cooldown blocks a second interstitial")
	var late: Object = policy_script.new(config)
	for _i: int in 1:
		late.record_completed_run(day, "classic", true)
	late = policy_script.new(config, JSON.parse_string(JSON.stringify(late.export_data())))
	late.record_completed_run(day, "classic", true)
	_check(not late.can_show_interstitial(context, day, 1000), "a restart does not bring the interstitial forward")
	late.record_completed_run(day, "classic", true)
	_check(late.can_show_interstitial(context, day, 1000), "the run counter survives a restart")
	late.record_completed_run(day, "classic", true)
	_check(late.can_show_interstitial(context, day, 1000), "a missed interstitial stays due on the next run")
	late.record_interstitial_shown(day, 1000)
	late = policy_script.new(config, late.export_data())
	for _i: int in 2:
		late.record_completed_run(day, "classic", true)
	_check(not late.can_show_interstitial(context, day, 900000), "showing a late interstitial restarts the count")
	for _i: int in 2:
		policy.record_completed_run(day, "classic", true)
	_check(not policy.can_show_interstitial(context, day, 620000), "fewer than three runs since the last one stay blocked")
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
	for index: int in range(24):
		policy.record_rewarded_shown(day, 500000 + index * 60000)
	_check(not policy.can_show_rewarded(day, 2000000), "rewarded daily cap is 24")
	var restored: Object = policy_script.new(config, policy.export_data())
	_check(not restored.can_show_rewarded(day, 2200000), "rewarded daily cap survives save restore")
	_check(not restored.can_show_rewarded("2026-11-29", 1200000), "clock rollback does not reset daily cap")
	_check(restored.can_show_rewarded("2026-12-01", 1200000), "new UTC day resets rewarded allowance")
	var enabled_config: Resource = config.duplicate()
	enabled_config.ads_enabled = true
	enabled_config.interstitial_enabled = true
	var provider := MockAdProvider.new()
	provider.initialize(enabled_config)
	provider.load_interstitial("interstitial_natural_game_over")
	var runs_policy := AdFrequencyPolicy.new(enabled_config)
	for run_index: int in 5:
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
