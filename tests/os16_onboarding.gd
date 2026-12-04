extends SceneTree

## OS-16 interactive onboarding: first launch, skip, reward, speed, ads, migration.

var _checks: int
var _failures: int
var _saves: Node
var _settings: Node
var _cosmetics: Node
var _monetization: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_saves = root.get_node("SaveService")
	_settings = root.get_node("SettingsService")
	_cosmetics = root.get_node("CosmeticService")
	_monetization = root.get_node("MonetizationService")
	_check(_saves != null and _settings != null and _cosmetics != null and _monetization != null,
		"required autoloads are available")
	_test_speed_persistence()
	_test_one_time_reward()
	_test_interrupted_resume()
	_test_existing_player_migration()
	_test_ad_suppression()
	_test_localization_keys()
	await _test_tutorial_retry_host()
	print("OS-16 onboarding: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_speed_persistence() -> void:
	var path: String = OS.get_user_data_dir().path_join("os16-speed.json")
	DirAccess.remove_absolute(path)
	var previous: Variant = _saves.store
	_saves.store = SaveStore.new(path)
	_settings.set_round_duration(3000)
	_check(_saves.store.round_duration_ms == 3000, "balanced 3s persists as round duration")
	_settings.set_round_duration(5000)
	_check(_saves.store.round_duration_ms == 5000, "relaxed 5s persists")
	_settings.set_round_duration(1000)
	_check(_saves.store.round_duration_ms == 1000, "extreme 1s persists")
	for duration: int in RoundDuration.VALUES:
		_settings.set_round_duration(duration)
		_check(_saves.store.round_duration_ms == duration, "settings duration ladder keeps %dms" % duration)
	_saves.store = previous
	DirAccess.remove_absolute(path)


func _test_one_time_reward() -> void:
	var path: String = OS.get_user_data_dir().path_join("os16-reward.json")
	DirAccess.remove_absolute(path)
	var previous_store: Variant = _saves.store
	var previous_economy: Dictionary = _cosmetics.economy.duplicate(true)
	_saves.store = SaveStore.new(path)
	_saves.store.load_data()
	_cosmetics.economy = {
		"schema_version": 1,
		"ledger": {"schema_version": 1, "transactions": [], "archived_transactions": [], "transaction_digests": {}},
		"purchase_receipts": {},
	}
	var before: int = int(_cosmetics.wallet_balance())
	_check(bool(_settings.grant_onboarding_reward()), "first onboarding reward grants 100 SC")
	_check(int(_cosmetics.wallet_balance()) == before + 100, "wallet increases by exactly 100 SC")
	_check(not bool(_settings.grant_onboarding_reward()), "duplicate onboarding reward is rejected")
	_check(int(_cosmetics.wallet_balance()) == before + 100, "idempotent reward leaves balance unchanged")
	_cosmetics.economy = previous_economy
	_saves.store = previous_store
	DirAccess.remove_absolute(path)


func _test_interrupted_resume() -> void:
	var path: String = OS.get_user_data_dir().path_join("os16-resume.json")
	DirAccess.remove_absolute(path)
	var store := SaveStore.new(path)
	store.onboarding_complete = false
	store.onboarding_step = 2
	_check(store.persist() == OK, "interrupted onboarding step persists")
	var restored := SaveStore.new(path)
	_check(restored.load_data() == OK and not restored.onboarding_complete and restored.onboarding_step == 2,
		"interrupted onboarding resumes at saved step")
	DirAccess.remove_absolute(path)


func _test_existing_player_migration() -> void:
	var path: String = OS.get_user_data_dir().path_join("os16-migrate.json")
	DirAccess.remove_absolute(path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"version": 6,
		"high_scores_by_duration": {"1000": 4},
		"preferences": {"language": "tr", "round_duration_ms": 2000, "onboarding_complete": true},
		"statistics": {},
	}))
	file.close()
	var store := SaveStore.new(path)
	_check(store.load_data() == OK and store.onboarding_complete,
		"existing player profiles stay marked onboarding-complete")
	_check(store.round_duration_ms == 2000 and store.language == "tr",
		"existing preferences survive migration without onboarding reset")
	DirAccess.remove_absolute(path)


func _test_ad_suppression() -> void:
	var previous: Variant = _saves.store
	var path: String = OS.get_user_data_dir().path_join("os16-ads.json")
	DirAccess.remove_absolute(path)
	_saves.store = SaveStore.new(path)
	_saves.store.onboarding_complete = false
	_check(not bool(_monetization.forced_ads_allowed()), "incomplete onboarding suppresses forced ads")
	_saves.store.onboarding_complete = true
	_saves.store.suppress_ads_for_first_run = true
	_check(not bool(_monetization.forced_ads_allowed()), "first Classic run after onboarding suppresses forced ads")
	_monetization.record_run("classic", true)
	_check(not _saves.store.suppress_ads_for_first_run, "first completed run clears ad suppression")
	_saves.store = previous
	DirAccess.remove_absolute(path)


func _test_localization_keys() -> void:
	for key: String in [
		"ONBOARD_START", "ONBOARD_WELCOME_SLOGAN", "ONBOARD_CHALLENGE_SHAPE", "ONBOARD_SPEED_TITLE",
		"ONBOARD_READY_TITLE", "ONBOARD_REWARD_AMOUNT", "ONBOARD_PLAY_FIRST", "CONTINUE", "SKIP",
	]:
		for locale: String in ["en", "tr"]:
			TranslationServer.set_locale(locale)
			var translated: String = tr(key)
			_check(not translated.is_empty() and translated != key, "%s translates in %s" % [key, locale])
	TranslationServer.set_locale("en")


func _test_tutorial_retry_host() -> void:
	var runner_script: Script = load("res://ui/onboarding/tutorial_challenge_runner.gd")
	_check(runner_script != null, "tutorial challenge runner script loads")
	if runner_script == null:
		return
	var runner: Node = runner_script.new()
	root.add_child(runner)
	var passed: Array[bool] = [false]
	runner.challenge_passed.connect(func() -> void: passed[0] = true)
	runner.play(&"odd_shape", 42)
	_check(is_instance_valid(runner) and runner.get_child_count() > 0, "tutorial challenge host mounts a mini-game")
	runner.handle_input(_tap(Vector2(-10, -10)))
	await process_frame
	_check(not passed[0], "missed tutorial input does not complete the challenge")
	runner.dispose()
	runner.queue_free()


func _tap(point: Vector2) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = point
	event.global_position = point
	return event


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)
