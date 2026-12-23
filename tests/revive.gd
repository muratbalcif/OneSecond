extends RefCounted

## Rewarded extra life in the real gameplay scene: watched ad, no ad, early close, show failure, duplicate callbacks,
## the per-run limit, exact state, and the modes that must never see the offer.

const PLACEMENT: String = "game_over_continue"
const DAY_KEY: String = "revive-profile.json"

var _check: Callable
var _runner: Node
var _view: SubViewport
var _provider: MockAdProvider
var _transactions: Dictionary = {}


class SilentProvider extends MockAdProvider:
	func show_rewarded(placement_id: String, _request_id: String) -> void:
		_ready_rewarded[placement_id] = false # The native side never answers.


func run(runner: Node, check: Callable, directory: String) -> void:
	_runner = runner
	_check = check
	SaveService.store = SaveStore.new(directory.path_join(DAY_KEY))
	SaveService.store.onboarding_complete = true
	SettingsService.reduced_motion = true
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2337)
	runner.add_child(_view)
	_use(MockAdProvider.new())
	await _watched()
	await _survival_life()
	await _all_modes()
	await _limit()
	await _unavailable()
	await _closed_and_failed()
	await _never_opens()
	await _declined()
	_competitive()
	_view.queue_free()
	TranslationServer.set_locale("en")


func _use(provider: MockAdProvider) -> void:
	var service: Node = MonetizationService
	if service.rewarded_ads != null:
		service.rewarded_ads.dispose()
	_provider = provider
	provider.initialize(null)
	service.ad_provider = provider
	service.ads_enabled = true
	service.consent.set_audience_classification("adult", true, true)
	service.consent.apply_refresh("NOT_REQUIRED", true, false)
	service.rewarded_ads = RewardedAdService.new(provider, service.frequency, RewardTransactionStore.new({}, func(_d: Dictionary) -> bool: return true),
		service._grant_rewarded_transaction, load("res://data/monetization/reward_config.tres"),
		func(_d: Dictionary) -> bool: return true, service.fullscreen, service._reward_request_allowed)
	service._update_active_profile()
	service.rewarded_ads.set_current_profile(service._active_profile_id())
	provider.load_rewarded(PLACEMENT)


func _open(mode: StringName, category: StringName = &"") -> Control:
	_provider.load_rewarded(PLACEMENT)
	var screen := (load("res://scenes/gameplay.tscn") as PackedScene).instantiate() as Control
	screen.set("run_configuration", RunConfiguration.new(1000 if mode == &"extreme" else 3000, false, false, false, mode, category))
	_view.add_child(screen)
	# Results are checked on the controller; leaving for the result scene would replace the test runner's scene.
	var controller: GameController = screen.get("controller")
	controller.finished.disconnect(screen.get("_finish"))
	await _frames(2)
	return screen


func _frames(count: int) -> void:
	for index: int in count:
		await _runner.get_tree().process_frame


func _phase(screen: Control) -> GameState.Phase:
	return (screen.get("controller") as GameController).session.phase


func _until(screen: Control, phases: Array) -> bool:
	for frame: int in 600:
		var controller: GameController = screen.get("controller")
		if controller.session.phase == GameState.Phase.PAUSED:
			screen.get("_quick_help").continued.emit() # First-time help sheet.
		if _phase(screen) in phases:
			return true
		await _frames(1)
	return false


func _play(screen: Control, win: bool) -> void:
	await _until(screen, [GameState.Phase.PLAYING])
	var game: BaseMiniGame = (screen.get("controller") as GameController).round.mini_game
	if win:
		game.finish()
	else:
		game.fail(&"ROUND_WRONG_CHOICE")


## The popup, once the failure feedback has played; null when the run ended instead.
func _popup(screen: Control) -> RevivePopup:
	var popup: RevivePopup = screen.get("_revive_popup")
	for frame: int in 600:
		if popup.visible:
			return popup
		if _phase(screen) == GameState.Phase.GAME_OVER:
			return null
		await _frames(1)
	return null


func _request() -> String:
	return MonetizationService.rewarded_ads.get("_active_request_id")


func _earn(request: String) -> bool:
	return _provider.finish_rewarded(request, PLACEMENT, true, RewardedAdService.GAME_OVER_CONTINUE, 1)


func _watched() -> void:
	var screen: Control = await _open(&"classic")
	var controller: GameController = screen.get("controller")
	for index: int in 3:
		await _play(screen, true)
		await _until(screen, [GameState.Phase.COUNTDOWN])
	var before: Array = [controller.scoring.score, controller.combo.streak, controller.current_difficulty, controller.run_id(), controller.lives]
	var round_id: int = controller.session.round_id
	await _play(screen, false)
	var popup: RevivePopup = await _popup(screen)
	_check.call(popup != null and controller.awaiting_revive() and _phase(screen) == GameState.Phase.ROUND_FAILED
		and popup.find_child("Left", true, false).text.contains("1"), "the last miss holds the run and offers one extra life")
	await _frames(30)
	controller.set_foreground(false)
	controller.set_foreground(true)
	_check.call(controller.awaiting_revive() and _phase(screen) == GameState.Phase.ROUND_FAILED, "the run stays held, also when the ad sends the app away")
	popup.watch_button.pressed.emit()
	popup.watch_button.pressed.emit()
	var request: String = _request()
	_check.call(popup.state == RevivePopup.State.WAITING and not request.is_empty() and popup.end_button.disabled, "one tap, one ad request")
	_check.call(_earn(request) and popup.state == RevivePopup.State.GRANTED and controller.revives_used == 0, "the life is ready only after the completed ad")
	# Late duplicates of the same reward, from the provider and from the service.
	var duplicate := AdResult.new()
	duplicate.request_id = request
	duplicate.placement_id = PLACEMENT
	duplicate.format = AdFormat.Value.REWARDED
	duplicate.event_type = &"AD_REWARD_EARNED"
	duplicate.reward_type = RewardedAdService.GAME_OVER_CONTINUE
	duplicate.reward_amount = 1
	_provider.ad_event.emit(duplicate)
	var again: bool = MonetizationService.rewarded_ads.handle_callback(duplicate)
	popup.continue_button.pressed.emit()
	popup.continue_button.pressed.emit()
	MonetizationService.reward_finished.emit(RewardedAdService.GAME_OVER_CONTINUE, true)
	_check.call(not again and controller.revives_used == 1 and not controller.revive(), "duplicate callbacks and taps give exactly one life")
	_check.call([controller.scoring.score, controller.combo.streak, controller.current_difficulty, controller.run_id(), controller.lives] == before
		and controller.session.round_id == round_id + 1 and _phase(screen) == GameState.Phase.COUNTDOWN and not popup.visible,
		"score, combo, level and run continue unchanged with the next question")
	await _play(screen, true)
	_check.call(controller.scoring.score == before[0] + 1 and controller.combo.streak == before[1] + 1, "the next win builds on the kept score and combo")
	await _until(screen, [GameState.Phase.COUNTDOWN])
	await _play(screen, false)
	_check.call(await _popup(screen) == null and _phase(screen) == GameState.Phase.GAME_OVER, "the second fatal miss ends the run: one life per run")
	screen.free()


func _survival_life() -> void:
	var screen: Control = await _open(&"survival")
	var controller: GameController = screen.get("controller")
	for index: int in 2:
		await _play(screen, false)
		await _until(screen, [GameState.Phase.COUNTDOWN, GameState.Phase.GAME_OVER])
		if (screen.get("_revive_popup") as RevivePopup).visible:
			break
	_check.call(controller.lives == 1 and not controller.awaiting_revive(), "misses with hearts left never offer an ad")
	await _play(screen, false)
	var popup: RevivePopup = await _popup(screen)
	_check.call(popup != null and controller.lives == 0, "Survival offers a life when the last heart is gone")
	popup.watch_button.pressed.emit()
	_earn(_request())
	popup.continue_button.pressed.emit()
	_check.call(controller.lives == 1, "a revive gives exactly one heart")
	screen.free()


func _all_modes() -> void:
	for mode: StringName in [&"extreme", &"category_master"]:
		var screen: Control = await _open(mode, &"logic" if mode == &"category_master" else &"")
		await _play(screen, false)
		var popup: RevivePopup = await _popup(screen)
		if popup != null:
			popup.watch_button.pressed.emit()
			_earn(_request())
			popup.continue_button.pressed.emit()
		_check.call(popup != null and _phase(screen) == GameState.Phase.COUNTDOWN, "%s runs can be revived" % mode)
		screen.free()
	# These modes never end on a miss, so there is nothing to revive.
	for mode: StringName in [&"marathon", &"zen"]:
		var screen: Control = await _open(mode)
		await _play(screen, false)
		await _frames(60)
		_check.call(not (screen.get("_revive_popup") as RevivePopup).visible and _phase(screen) != GameState.Phase.GAME_OVER, "%s shows no offer after a miss" % mode)
		screen.free()


func _limit() -> void:
	var config: AdConfig = MonetizationService._ad_config
	config.revives_per_run = 2
	var screen: Control = await _open(&"classic")
	var controller: GameController = screen.get("controller")
	for index: int in 2:
		_provider.load_rewarded(PLACEMENT)
		await _play(screen, false)
		var popup: RevivePopup = await _popup(screen)
		if popup == null:
			break
		popup.watch_button.pressed.emit()
		_earn(_request())
		popup.continue_button.pressed.emit()
	_provider.load_rewarded(PLACEMENT)
	await _play(screen, false)
	_check.call(controller.revives_used == 2 and await _popup(screen) == null, "the per-run limit comes from the ad config")
	screen.free()
	config.revives_per_run = 0
	screen = await _open(&"classic")
	await _play(screen, false)
	_check.call(await _popup(screen) == null, "a limit of 0 turns the offer off")
	screen.free()
	config.revives_per_run = 1


func _unavailable() -> void:
	var screen: Control = await _open(&"classic")
	_provider._ready_rewarded.clear()
	await _play(screen, false)
	_check.call(await _popup(screen) == null and not screen.get("_revive_offered"), "without a loaded ad the run ends at once, no waiting")
	screen.free()
	screen = await _open(&"classic")
	MonetizationService.consent.apply_refresh("DENIED", false, false)
	await _play(screen, false)
	_check.call(await _popup(screen) == null, "without ad consent there is no offer")
	MonetizationService.consent.apply_refresh("NOT_REQUIRED", true, false)
	screen.free()
	var frequency: AdFrequencyPolicy = MonetizationService.frequency
	MonetizationService.frequency = AdFrequencyPolicy.new(_capped())
	screen = await _open(&"classic")
	await _play(screen, false)
	_check.call(await _popup(screen) == null, "the daily rewarded ad cap also applies here")
	MonetizationService.frequency = frequency
	screen.free()


func _capped() -> AdConfig:
	var config := MonetizationService._ad_config.duplicate() as AdConfig
	config.rewarded_max_per_day = 0
	return config


func _closed_and_failed() -> void:
	for kind: String in ["closed early", "failed to show"]:
		var screen: Control = await _open(&"classic")
		var controller: GameController = screen.get("controller")
		await _play(screen, false)
		var popup: RevivePopup = await _popup(screen)
		if kind == "failed to show":
			_provider._ready_rewarded[PLACEMENT] = true
			_provider._active_request_id = "busy"
		popup.watch_button.pressed.emit()
		if kind == "closed early":
			_provider.finish_rewarded(_request(), PLACEMENT, false)
		for frame: int in 900:
			if _phase(screen) == GameState.Phase.GAME_OVER:
				break
			await _frames(1)
		_check.call(_phase(screen) == GameState.Phase.GAME_OVER and controller.revives_used == 0 and not popup.visible
			and not MonetizationService.fullscreen.is_active(), "an ad that %s gives no life and the run ends normally" % kind)
		_provider._active_request_id = ""
		screen.free()


func _never_opens() -> void:
	var config: AdConfig = MonetizationService._ad_config
	var seconds: int = config.load_timeout_seconds
	config.load_timeout_seconds = 1
	_use(SilentProvider.new())
	var screen: Control = await _open(&"classic")
	await _play(screen, false)
	var popup: RevivePopup = await _popup(screen)
	popup.watch_button.pressed.emit()
	var request: String = _request()
	await _runner.get_tree().create_timer(1.3).timeout
	_provider._active_request_id = request
	_provider._active_format = AdFormat.Value.REWARDED
	_earn(request)
	_check.call(popup.state == RevivePopup.State.FAILED and MonetizationService.rewarded_ads.transaction(request).get("grant_status") == "NOT_GRANTED",
		"an ad that never opens is given up after the time limit; a late reward pays nothing")
	popup.end_button.pressed.emit()
	await _frames(2)
	_check.call(_phase(screen) == GameState.Phase.GAME_OVER, "the player is never stuck behind a loading ad")
	screen.free()
	config.load_timeout_seconds = seconds
	_use(MockAdProvider.new())


func _declined() -> void:
	for back: bool in [false, true]:
		var screen: Control = await _open(&"classic")
		await _play(screen, false)
		var popup: RevivePopup = await _popup(screen)
		if back:
			screen.call("handle_back")
		else:
			popup.end_button.pressed.emit()
		_check.call(_phase(screen) == GameState.Phase.GAME_OVER and (screen.get("controller") as GameController).revives_used == 0
			and _request().is_empty() and screen.get("_revive_offered"), "%s goes straight to game over, no ad" % ("Back" if back else "End Game"))
		screen.free()


func _competitive() -> void:
	var allowed: Array = []
	for mode: StringName in [&"ranked", &"duel", &"ranked_duel", &"quick_match", &"ai_battle", &"daily", &"marathon", &"zen"]:
		if MonetizationService.revives_left(mode, 0) != 0 or MonetizationService.show_game_over_continue_ad("run-" + mode, String(mode)):
			allowed.append(mode)
	_check.call(allowed.is_empty(), "competitive, daily, Marathon and Zen runs can neither see nor request a life %s" % [allowed])
	MonetizationService.set_ranked_session_active(true)
	_check.call(MonetizationService.revives_left(&"classic", 0) == 0 and MonetizationService.rewarded_state(PLACEMENT) == "unavailable",
		"nothing is offered while a match is running")
	MonetizationService.set_ranked_session_active(false)
	var match_screen: String = FileAccess.get_file_as_string("res://ui/online/ranked_screen.gd")
	_check.call(not match_screen.contains("evive"), "the match screen for Ranked, Duels, Quick Match and AI Battle has no revive path")
	var missing: Array = []
	for locale: String in ["en", "tr"]:
		TranslationServer.set_locale(locale)
		for key: String in ["TITLE", "BODY", "LIFE", "LEFT", "WATCH", "END", "LOADING", "FAILED", "READY", "CONTINUE"]:
			if TranslationServer.translate("REVIVE_" + key) == "REVIVE_" + key:
				missing.append([locale, key])
	_check.call(missing.is_empty(), "popup texts exist in English and Turkish %s" % [missing])
