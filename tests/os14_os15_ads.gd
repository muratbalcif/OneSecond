extends SceneTree

## OS-14 / OS-15: interstitial cadence, banners, entitlements, consent gate, offline gameplay.

var _checks: int
var _failures: int


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_frequency_and_cooldown()
	_test_remove_ads_and_supporter()
	_test_banner_visibility_and_failures()
	_test_duplicate_callbacks_and_not_ready()
	_test_consent_lifecycle()
	_test_offline_gameplay()
	print("OS-14/OS-15 ads: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_frequency_and_cooldown() -> void:
	var config: AdConfig = (load("res://data/monetization/ad_config.tres") as AdConfig).duplicate()
	_check(config.interstitial_every_n_completed_runs == 3, "config every_n is 3")
	_check(config.interstitial_min_interval_seconds == 0, "no cooldown between interstitials")
	config.interstitial_min_interval_seconds = 120
	_check(config.first_session_grace_runs == 2, "config grace is 2 runs")
	var policy := AdFrequencyPolicy.new(config)
	var context := _context()
	for index: int in 2:
		policy.record_completed_run("2026-12-03", "classic", true)
	_check(not policy.can_show_interstitial(context, "2026-12-03", 0), "no interstitial before run 3")
	policy.record_completed_run("2026-12-03", "classic", true)
	_check(policy.can_show_interstitial(context, "2026-12-03", 0), "run 3 is interstitial-eligible")
	policy.record_interstitial_shown("2026-12-03", 0)
	for index: int in 3:
		policy.record_completed_run("2026-12-03", "classic", true)
	_check(not policy.can_show_interstitial(context, "2026-12-03", 119999), "cooldown rejects early re-show")
	_check(policy.can_show_interstitial(context, "2026-12-03", 120000), "cooldown allows show at 120s")
	policy.record_completed_run("2026-12-03", "zen", true)
	_check(policy.completed_runs() == 6, "zen runs do not advance interstitial counters")


func _test_remove_ads_and_supporter() -> void:
	var entitlements := EntitlementService.new({}, func(_payload: Dictionary) -> bool: return true)
	var policy := AdEntitlementPolicy.new()
	_check(not policy.owns_remove_ads(entitlements, "local-profile"), "no purchase means ads remain allowed")
	var catalog := load("res://data/monetization/product_catalog.tres") as MonetizationProductCatalog
	var remove_ads := catalog.get_product("onesecond_remove_ads")
	var supporter := catalog.get_product("onesecond_supporter_pack")
	_check(remove_ads != null and "entitlement_remove_ads" in remove_ads.entitlement_ids, "remove-ads product maps entitlement_remove_ads")
	_check(supporter != null and "entitlement_remove_ads" in supporter.entitlement_ids, "supporter pack includes remove-ads")
	var tx := PurchaseTransaction.new()
	tx.transaction_id = "tx-remove-1"
	tx.product_id = "onesecond_remove_ads"
	tx.local_profile_id = "local-profile"
	tx.state = "VERIFIED"
	tx.verification_status = "VERIFIED"
	_check(entitlements.apply_verified(tx, remove_ads), "verified remove-ads purchase grants entitlement")
	_check(policy.owns_remove_ads(entitlements, "local-profile"), "remove-ads entitlement disables forced ads")
	_check(not policy.forced_ads_allowed(entitlements, true, "local-profile"), "forced ads blocked after purchase")
	_check(policy.owns_remove_ads(entitlements, "online-player"), "local-profile entitlement covers offline restore path")
	entitlements.revoke_verified(tx.transaction_id)
	var support_tx := PurchaseTransaction.new()
	support_tx.transaction_id = "tx-support-1"
	support_tx.product_id = "onesecond_supporter_pack"
	support_tx.local_profile_id = "player-restore"
	support_tx.state = "VERIFIED"
	support_tx.verification_status = "VERIFIED"
	_check(entitlements.apply_verified(support_tx, supporter), "supporter pack restore grants remove-ads")
	_check(policy.owns_remove_ads(entitlements, "player-restore"), "supporter pack entitlement removes ads after restore")


func _test_banner_visibility_and_failures() -> void:
	var placement := AdPlacementPolicy.new()
	_check(placement.allows_banner("res://scenes/main_menu.tscn", &"home"), "Home shows banners")
	_check(placement.allows_banner("res://scenes/mode_selection.tscn"), "Game Modes shows banners")
	_check(placement.allows_banner("res://scenes/progression.tscn", &"dashboard"), "Challenges shows banners")
	_check(placement.allows_banner("res://scenes/progression.tscn", &"profile"), "Profile shows banners")
	_check(not placement.allows_banner("res://scenes/gameplay.tscn"), "Gameplay hides banners")
	_check(not placement.allows_banner("res://scenes/cosmetic_shop.tscn"), "Shop hides banners")
	_check(not placement.allows_banner("res://scenes/settings.tscn"), "Settings hides banners")
	_check(not placement.allows_banner("res://scenes/game_over.tscn"), "Results hide banners")
	var config := AdConfig.new()
	config.ads_enabled = true
	config.banner_enabled = true
	config.banner_reserved_height = 90
	var provider := MockAdProvider.new()
	provider.initialize(config)
	var entitlements := EntitlementService.new({}, func(_payload: Dictionary) -> bool: return true)
	var heights: Array[int] = []
	var banner := BannerController.new(provider, config, AdPlacementPolicy.new(), AdEntitlementPolicy.new(),
		entitlements, func() -> bool: return true, func() -> String: return "local-profile")
	banner.reservation_changed.connect(func(height: int) -> void: heights.append(height))
	banner.sync_screen("res://scenes/main_menu.tscn", &"home")
	_check(banner.reserved_height() == 90 and banner.is_visible(), "banner reserves height before/after load without waiting on UI")
	banner.sync_screen("res://scenes/gameplay.tscn")
	_check(banner.reserved_height() == 0 and not banner.is_visible(), "leaving a banner screen collapses the slot")
	banner.sync_screen("res://scenes/main_menu.tscn", &"home")
	provider.emit_banner_failure()
	_check(banner.reserved_height() == 0, "load failure removes the reserved banner area")
	var catalog := load("res://data/monetization/product_catalog.tres") as MonetizationProductCatalog
	var tx := PurchaseTransaction.new()
	tx.transaction_id = "tx-banner-remove"
	tx.product_id = "onesecond_remove_ads"
	tx.local_profile_id = "local-profile"
	tx.state = "VERIFIED"
	tx.verification_status = "VERIFIED"
	entitlements.apply_verified(tx, catalog.get_product("onesecond_remove_ads"))
	banner.on_entitlements_changed()
	_check(banner.reserved_height() == 0, "purchase/restore removes ads immediately")
	banner.dispose()
	provider.dispose()


func _test_duplicate_callbacks_and_not_ready() -> void:
	var config := AdConfig.new()
	config.ads_enabled = true
	config.interstitial_enabled = true
	config.first_session_grace_runs = 2
	config.interstitial_min_completed_runs = 3
	config.interstitial_every_n_completed_runs = 3
	config.interstitial_min_interval_seconds = 120
	var provider := MockAdProvider.new()
	provider.initialize(config)
	# Intentionally do not load — not-ready must not block the caller.
	var frequency := AdFrequencyPolicy.new(config)
	for index: int in 3:
		frequency.record_completed_run("2026-12-03", "classic", true)
	var fullscreen := FullscreenCoordinator.new()
	var interstitial := InterstitialController.new(provider, frequency, config, fullscreen)
	var context := _context()
	context.placement_id = "interstitial_natural_game_over"
	context.ad_ready = false
	_check(interstitial.try_show(context, "2026-12-03", 0).is_empty(), "missing creative skips show without waiting")
	provider.load_interstitial(context.placement_id)
	context.ad_ready = true
	var request_id: String = interstitial.try_show(context, "2026-12-03", 0)
	_check(not request_id.is_empty(), "ready interstitial shows once")
	_check(interstitial.try_show(context, "2026-12-03", 0).is_empty(), "duplicate show while active is rejected")
	provider.finish_interstitial(request_id, context.placement_id)
	provider.finish_interstitial(request_id, context.placement_id)
	_check(not fullscreen.is_active(), "duplicate dismiss callbacks are ignored safely")
	interstitial.dispose()
	provider.dispose()


func _test_consent_lifecycle() -> void:
	var consent := ConsentService.new()
	_check(not consent.ads_may_be_requested(), "ads stay gated before consent refresh")
	consent.set_audience_classification("adult", true, true)
	consent.apply_refresh("OBTAINED", true, false)
	_check(consent.ads_may_be_requested(), "UMP consent unlocks ad requests")
	consent.set_att_authorization("DENIED")
	_check(consent.ads_may_be_requested(), "ATT denial still allows non-tracking ads after consent")
	consent.apply_refresh("REQUIRED", false, false)
	_check(not consent.ads_may_be_requested(), "incomplete consent blocks ad requests")


func _test_offline_gameplay() -> void:
	var provider := DisabledAdProvider.new()
	provider.initialize(AdConfig.new())
	_check(not provider.is_interstitial_ready("x"), "offline/disabled provider never reports ready ads")
	var frequency := AdFrequencyPolicy.new(load("res://data/monetization/ad_config.tres"))
	frequency.record_completed_run("2026-12-03", "classic", true)
	frequency.record_completed_run("2026-12-03", "classic", true)
	frequency.record_completed_run("2026-12-03", "classic", true)
	_check(frequency.completed_runs() == 3, "offline completed runs still advance local frequency counters")
	var fullscreen := FullscreenCoordinator.new()
	var interstitial := InterstitialController.new(provider, frequency, load("res://data/monetization/ad_config.tres"), fullscreen)
	var context := _context()
	context.ad_ready = true
	_check(interstitial.try_show(context, "2026-12-03", 0).is_empty(), "offline gameplay continues when show fails")
	interstitial.dispose()
	provider.dispose()


func _context() -> AdRequestContext:
	var context := AdRequestContext.new()
	context.game_mode = "classic"
	context.foreground = true
	context.result_presented = true
	context.natural_game_over = true
	context.ad_ready = true
	context.consent_permits_ads = true
	return context


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)
