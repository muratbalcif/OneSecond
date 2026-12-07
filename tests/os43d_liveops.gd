extends SceneTree

const CasualLiveOps = preload("res://core/modes/casual_live_ops.gd")
const LiveOps = preload("res://services/online/live_ops_config.gd")
var _failures: int
var _checks: int


class FixtureHttp extends OnlineHttp:
	var requests: int
	var response: Dictionary
	var offline: bool

	func send(_url: String, _method: HTTPClient.Method, _headers: PackedStringArray = [],
			_body: String = "", _retry_safe: bool = false) -> Reply:
		requests += 1
		var reply := Reply.new()
		if not offline:
			reply.status = 200
			reply.data = response
			reply.code = ""
		return reply


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rules := load("res://data/game_rules.tres") as GameRules
	var config := LiveOps.new(rules.registry, "1.0.7")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var directory: String = args[0] if not args.is_empty() else OS.get_environment("TMPDIR")
	var path: String = directory.path_join("os43d-test-%s.json" % Time.get_ticks_usec())
	config.ingest(_publication(1, {"tap_target": {"enabled": false}}, {"banner_enabled": false}), "network")
	_check(config.version("minigames") == 1 and not config.ad_allowed("banner_enabled", "menu_banner"), "published policies apply")
	var frozen: Dictionary = config.games_snapshot()
	config.ingest(_publication(2, {}, {}), "network")
	_check(config.version("minigames") == 2 and config.games_snapshot().is_empty(), "higher-version rollback restores bundled mini-games")
	_check(frozen.has("tap_target"), "existing run keeps its prior snapshot")
	config.ingest(_publication(1, {"tap_target": {"enabled": false}}, {}), "network")
	_check(config.version("minigames") == 2, "stale edge response cannot roll back publication")
	config.ingest(_publication(3, {"tap_target": {"weight": 101}}, {"interstitial_min_interval_seconds": 15}), "network")
	_check(config.version("minigames") == 2 and config.version("ads") == 2, "invalid domains preserve last good versions")
	var future: Dictionary = _publication(3, {}, {})
	future["live"]["minigames"]["min_client_version"] = "1.1.0"
	config.ingest(future, "network")
	_check(config.version("minigames") == 2 and config.version("ads") == 3, "compatibility is domain-specific")
	_check(config.save_cache(path, "https://fixture.test"), "cache is persisted separately")
	var cached := LiveOps.new(rules.registry, "1.0.7")
	cached.load_cache(path, "https://fixture.test")
	_check(cached.version("minigames") == 2 and cached.source("minigames") == "cache", "offline cache loads")
	var other := LiveOps.new(rules.registry, "1.0.7")
	other.load_cache(path, "https://different.test")
	_check(other.version("minigames") == 0, "cache is isolated by origin")
	_check(not cached.features.has("FEATURE_ONLINE_AUTH"), "cache cannot grant online authentication")
	_check(cached.features.get("FEATURE_REWARDED_CONTINUE") == false, "cache persists effective dependent kill switches")
	_check(config.features.get("FEATURE_AI_RANKED_MATCHES") == false, "network cannot enable AI-ranked RP")
	var schema: Dictionary = _publication(4, {}, {})
	schema["live"]["ads"]["schema_version"] = 2
	config.ingest(schema, "network")
	_check(config.version("ads") == 3 and config.errors.get("ads") == "OS43D_SCHEMA", "unknown schemas are rejected")
	config.ingest(_publication(5, {"tap_target": {"min_client_version":"2.0.0", "enabled":false}}, {}), "network")
	_check(config.version("minigames") == 5 and config.games_snapshot().is_empty(), "newer per-game rules are ignored")
	var empty: Dictionary = {}
	for game: MiniGameDefinition in rules.registry.definitions:
		empty[String(game.id)] = {"enabled":false}
	config.ingest(_publication(6, empty, {"placements":["shop_bonus"], "rewarded_daily_limits":{"shop_bonus":2}}), "network")
	_check(config.version("minigames") == 5 and config.errors.get("minigames") == "OS43D_EMPTY_CATALOG", "empty publication is rejected")
	_check(not config.ad_allowed("banner_enabled", "menu_banner") and config.ad_allowed("shop_bonus", "shop_bonus")
		and config.ad_reward_cap("shop_bonus", 5) == 2, "placement allowlist and server caps restrict ads")
	DirAccess.remove_absolute(path)

	_game_selection(rules, frozen)
	_ad_policy()
	await _online_lifecycle()
	print("OS-43D LiveOps: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _game_selection(rules: GameRules, frozen: Dictionary) -> void:
	var settings := RunConfiguration.new(1000, true, false, true, &"classic")
	var snapshot: RunConfigurationSnapshot = settings.snapshot(73)
	var filtered: Dictionary = CasualLiveOps.for_run(rules.registry, snapshot, frozen)
	var local: Array[MiniGameDefinition] = ModePolicy.eligible_for(rules.registry, snapshot, 5)
	var candidates: Array[MiniGameDefinition] = CasualLiveOps.filtered(local, snapshot, 5, filtered)
	_check(not candidates.any(func(game: MiniGameDefinition) -> bool: return game.id == &"tap_target"),
		"disabled mini-game leaves the eligible pool")
	var constraint: Dictionary = {"tap_target":{"modes":["survival"], "round_durations_ms":[2000],
		"min_difficulty":3, "max_difficulty":5}}
	var survival := RunConfiguration.new(2000, true, false, true, &"survival")
	var survival_config: RunConfigurationSnapshot = survival.snapshot()
	var survival_pool: Array[MiniGameDefinition] = ModePolicy.eligible_for(rules.registry, survival_config, 5)
	var matches_tap: Callable = func(game: MiniGameDefinition) -> bool: return game.id == &"tap_target"
	_check(CasualLiveOps.filtered(survival_pool, survival_config, 5, constraint).any(matches_tap)
		and not CasualLiveOps.filtered(survival_pool, survival_config, 6, constraint).any(matches_tap)
		and not CasualLiveOps.filtered(local, snapshot, 5, constraint).any(matches_tap),
		"duration, difficulty and mode restrictions intersect the local catalog")
	var impossible: Dictionary = {}
	for game: MiniGameDefinition in rules.registry.definitions:
		impossible[String(game.id)] = {"weight":0}
	_check(CasualLiveOps.for_run(rules.registry, snapshot, impossible).is_empty(),
		"unplayable device/settings combination falls back before the run")
	var weighted := MiniGameSelector.new(73, {candidates[0].id:100, candidates[1].id:1, candidates[2].id:1,
		candidates[3].id:1})
	# Compare equivalent seeded draws. The weight changes bias, while diversity prevents repeats.
	var choices: Array[MiniGameDefinition] = candidates.slice(0, 4)
	var favorite: int = 0
	var other: int = 0
	var previous: StringName
	var repeated: bool = false
	for _i: int in range(200):
		var game: MiniGameDefinition = weighted.pick_candidates(choices)
		if game.id == choices[0].id:
			favorite += 1
		elif game.id == choices[1].id:
			other += 1
		repeated = repeated or previous == game.id
		previous = game.id
	_check(favorite > other and not repeated and favorite <= 84, "weights bias variety without immediate or excessive repeats")
	var daily := DailyChallenge.new("2026-12-07", 1000, true, true)
	var daily_settings: RunConfiguration = daily.configuration()
	var daily_before: Array[DailyChallenge.RoundSpec] = daily.generate(rules.registry)
	_check(CasualLiveOps.for_run(rules.registry, daily_settings.snapshot(), frozen).is_empty(),
		"seeded daily bypasses the casual policy")
	var host := Control.new()
	host.size = Vector2(600, 600)
	var controller := GameController.new()
	root.add_child(host)
	root.add_child(controller)
	controller.begin(rules, host, 73, true, settings, null, frozen)
	frozen.clear()
	_check(controller.live_games_snapshot().has("tap_target")
		and controller.round.mini_game.context.definition.id != &"tap_target",
		"gameplay entry owns the frozen live policy")
	controller.queue_free()
	var daily_controller := GameController.new()
	root.add_child(daily_controller)
	daily_controller.begin(rules, host, 73, true, daily_settings, null, {String(daily_before[0].definition.id):{"enabled":false}})
	_check(daily_controller.live_games_snapshot().is_empty()
		and daily_controller.round.mini_game.context.seed_value == daily_before[0].seed
		and daily_controller.round.mini_game.context.definition.id == daily_before[0].definition.id,
		"seeded round still mounts its original game and seed")
	daily_controller.queue_free()
	host.queue_free()


func _ad_policy() -> void:
	var config := load("res://data/monetization/ad_config.tres") as AdConfig
	var policy := AdFrequencyPolicy.new(config)
	var context := AdRequestContext.create("interstitial_natural_game_over", "fixture", "", "classic")
	context.foreground = true
	context.result_presented = true
	context.natural_game_over = true
	context.ad_ready = true
	context.consent_permits_ads = true
	var day: String = "2026-12-07"
	policy.apply_live_policy({"interstitial_every_n_completed_runs":4, "first_session_grace_runs":3,
		"interstitial_max_per_session":1, "rewarded_max_per_day":2, "rewarded_cooldown_seconds":90})
	for _run: int in range(3):
		policy.record_completed_run(day, "classic", true)
	_check(not policy.can_show_interstitial(context, day, 100000), "remote cadence and first-games exemption apply")
	policy.record_completed_run(day, "classic", true)
	_check(policy.can_show_interstitial(context, day, 100000), "eligible scheduled interstitial still shows")
	context.owns_remove_ads = true
	_check(not policy.can_show_interstitial(context, day, 100000), "Remove Ads always blocks interstitials")
	context.owns_remove_ads = false
	context.game_mode = "ranked"
	_check(not policy.can_show_interstitial(context, day, 100000), "competitive interstitials stay blocked")
	context.game_mode = "classic"
	policy.record_interstitial_shown(day, 100000)
	for _run: int in range(4):
		policy.record_completed_run(day, "classic", true)
	_check(not policy.can_show_interstitial(context, day, 700000), "remote session cap keeps existing counters")
	policy.record_rewarded_shown(day, 100000)
	_check(not policy.can_show_rewarded(day, 189999) and policy.can_show_rewarded(day, 190000),
		"remote rewarded cooldown uses monotonic time")
	policy.record_rewarded_shown(day, 190000)
	_check(not policy.can_show_rewarded(day, 300000), "remote rewarded daily cap applies")
	policy.apply_live_policy({"rewarded_cooldown_seconds":1, "rewarded_max_per_day":99})
	_check(not policy.can_show_rewarded(day, 249999) and policy.can_show_rewarded(day, 250000),
		"frequency policy clamps values to shipped safety limits")


func _online_lifecycle() -> void:
	var online: Node = root.get_node("OnlineService")
	var http := FixtureHttp.new()
	online.add_child(http)
	online.set("_http", http)
	var origin: String = "https://fixture-%s.test" % Time.get_ticks_usec()
	online.set("_base", origin)
	online.set("_config_last_attempt_ms", -15000)
	http.response = _publication(1, {}, {"banner_enabled":false, "shop_bonus":false})
	_check(await online.discover(), "OnlineService startup discovery accepts a fixture publication")
	_check(http.requests == 1 and not online.live_ad_allowed("banner_enabled", "menu_banner"), "existing ad gate observes published policy")
	online.call("_on_config_foreground", true)
	await process_frame
	_check(http.requests == 1, "resume and focus cannot create a request burst")
	online.set("_config_last_attempt_ms", -15000)
	http.response = _publication(2, {}, {})
	online.call("_on_config_foreground", true)
	await process_frame
	_check(http.requests == 2 and online.live_ad_allowed("banner_enabled", "menu_banner"), "foreground refresh applies a rollback")
	online.set("_config_last_attempt_ms", -15000)
	http.offline = true
	var timer: Timer = online.get("_config_timer")
	timer.timeout.emit()
	await process_frame
	var diagnostics: Dictionary = online.live_ops_diagnostics()
	_check(http.requests == 3 and diagnostics.get("ads") == 2 and diagnostics["errors"].has("fetch"),
		"periodic offline refresh retains its policy and shows a bounded error")
	_check(diagnostics.get("last_fetch_unix", 0) > 0 and diagnostics.get("ads_source") == "network",
		"diagnostics retain the timestamp and source of the last accepted policy")
	var scene := load("res://scenes/settings.tscn") as PackedScene
	var screen: Node = scene.instantiate()
	screen.set("page", &"live_ops")
	root.add_child(screen)
	_check(screen.get("page") == &"live_ops" and screen.find_child("SettingsBody", true, false) != null,
		"debug Settings builds the LiveOps diagnostics page")
	screen.call("handle_back")
	_check(screen.get("page") == &"about", "diagnostics Back returns to About")
	screen.queue_free()
	DirAccess.remove_absolute(LiveOps.cache_path(origin))


func _publication(version: int, games: Dictionary, ads: Dictionary) -> Dictionary:
	return {"features": {"FEATURE_ONLINE_AUTH": false, "FEATURE_REWARDED_ADS": false, "FEATURE_REWARDED_CONTINUE": true,
		"FEATURE_AI_RANKED_MATCHES": true}, "live": {
			"minigames": {"version": version, "payload": {"games": games}, "min_client_version": null,
				"published_at": "2026-12-07T09:00:00.000Z"},
			"ads": {"version": version, "payload": ads, "min_client_version": null,
				"published_at": "2026-12-07T09:00:00.000Z"},
		}}


func _check(passed: bool, label: String) -> void:
	_checks += 1
	print(("PASS " if passed else "FAIL ") + label)
	if not passed:
		_failures += 1
