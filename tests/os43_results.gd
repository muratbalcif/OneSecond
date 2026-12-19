extends RefCounted

## Result redesign + AI matchmaking fallback:
## Classic result: score card with failure reason, mode/duration chips, best strip, three stats, rewards, rewarded
## cards only while the session is open, Play Again + Change Mode / Main Menu, Home selected.
## Ranked result: league stage, RP gain/loss, promotion/demotion, server-table progress, 2x2 grid, round timeline,
## pending verification, no rewarded/multiplier/revive entry points, Competition selected.
## AI fallback: store v2 turns automatic fallback on once (still a visible toggle), disclosure shows server seconds.
## EN/TR keys and 360x640..tablet layouts fit.

const Capture = preload("res://tests/result_capture.gd")
const SIZES: Array[Vector2i] = [Vector2i(360, 640), Vector2i(390, 844), Vector2i(768, 1024)]

var _check: Callable
var _runner: Node
var _view: SubViewport


func run(runner: Node, check: Callable, directory: String) -> void:
	_runner = runner
	_check = check
	var saved_store: SaveStore = SaveService.store
	var saved_locale: String = TranslationServer.get_locale()
	var saved_base: String = OnlineService.get("_base")
	var saved_features: Dictionary = OnlineService.features
	var saved_motion: bool = SettingsService.reduced_motion
	DirAccess.remove_absolute(directory.path_join("os43-profile.json"))
	SaveService.store = SaveStore.new(directory.path_join("os43-profile.json"))
	SaveService.store.onboarding_complete = true
	OnlineService.set("_base", "http://127.0.0.1:9")
	OnlineService.features = {"FEATURE_REWARDED_CONTINUE": true, "FEATURE_REWARDED_DOUBLE_SCORE": true}
	SettingsService.reduced_motion = true
	TranslationServer.set_locale("en")
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2337)
	runner.add_child(_view)
	await _classic()
	await _interstitial_on_leave()
	await _ranked()
	_fallback(directory)
	_keys()
	await _layouts()
	_view.queue_free()
	SettingsService.reduced_motion = saved_motion
	OnlineService.set("_base", saved_base)
	OnlineService.features = saved_features
	TranslationServer.set_locale(saved_locale)
	SaveService.store = saved_store


func _classic() -> void:
	var screen: Control = await _mount(Capture.GAME_OVER, func(s: Node) -> void: Capture.classic(s, true))
	var score := screen.find_child("Score", true, false) as Label
	_check.call(score != null and score.text == "26", "Classic score card shows the run score")
	var reason := screen.find_child("FailureReason", true, false)
	_check.call(reason != null and (reason.get_child(0) as Label).text == tr("ROUND_WRONG_LANE"), "failure reason pill")
	_check.call(screen.find_child("ModeChips", true, false).get_child_count() == 2, "mode and duration chips")
	_check.call(screen.find_child("BestStrip", true, false) != null, "personal best strip")
	var stats: Node = screen.find_child("ResultStats", true, false)
	_check.call(stats != null and stats.get_child_count() == 3, "three stat cards (level, streak, reaction)")
	var rewards: Node = screen.find_child("ResultRewards", true, false)
	_check.call(rewards != null and (rewards.get_child(0).find_child("Value", true, false) as Label).text == "+865 XP",
		"reward cards show earned XP")
	_check.call(screen.find_child("Rewarded_OS27_WATCH_CONTINUE", true, false) != null
		and screen.find_child("Rewarded_OS27_WATCH_DOUBLE", true, false) != null, "continue and double cards offered")
	var again := screen.find_child("PlayAgain", true, false) as Button
	_check.call(again != null and again.text == "OS27_PLAY_AGAIN", "mint Play Again keeps its key")
	var pair: Node = screen.find_child("SecondaryActions", true, false)
	_check.call(pair != null and pair.get_child_count() == 2, "Change Mode and Main Menu side by side")
	var nav := screen.find_child("BottomNavigation", true, false) as ArcadeBottomNavigation
	_check.call(nav != null and nav.active_destination == 0, "Classic result keeps Home selected")
	screen.queue_free()
	await _runner.get_tree().process_frame
	# A finalized session (continue/double already used or result left) offers no rewarded ads again.
	var finished: Control = await _mount(Capture.GAME_OVER, func(s: Node) -> void:
		Capture.classic(s, true)
		var session := ResultSession.new()
		session.raw_score = 26
		session.rewarded_score = 26
		session.finalized = true
		session.configuration = s.get("run_configuration")
		ResultSessionService.active = session)
	_check.call(finished.find_child("Rewarded_OS27_WATCH_CONTINUE", true, false) == null,
		"no rewarded card once the result session is finalized")
	ResultSessionService.active = null
	finished.queue_free()
	await _runner.get_tree().process_frame


## Regression: with continue/double on offer the run is not final yet, so no interstitial was ever requested.
func _interstitial_on_leave() -> void:
	var hub: Node = MonetizationService
	var saved: Dictionary = {}
	for key: String in ["ad_provider", "frequency", "interstitial_ads", "ads_enabled", "consent"]:
		saved[key] = hub.get(key)
	var config := (load("res://data/monetization/ad_config.tres") as AdConfig).duplicate() as AdConfig
	config.interstitial_min_interval_seconds = 0
	var provider := MockAdProvider.new()
	provider.initialize(config)
	hub.ad_provider = provider
	hub.frequency = AdFrequencyPolicy.new(config)
	hub.interstitial_ads = InterstitialController.new(provider, hub.frequency, config, hub.fullscreen)
	hub.ads_enabled = true
	hub.consent = ConsentService.new()
	hub.consent.set_audience_classification("child", true, true)
	hub.consent.apply_refresh("NOT_REQUIRED", true, false)
	provider.load_interstitial("interstitial_natural_game_over")
	_check.call(hub.can_request_ads(), "test ads may be requested")
	var left: Array[int] = [0]
	for run: int in range(1, 7):
		var screen: Control = await _mount(Capture.GAME_OVER, func(s: Node) -> void:
			Capture.classic(s, false)
			s.set("result_token", 4600 + run)
			var session := ResultSession.new()
			session.raw_score = 26
			session.rewarded_score = 26
			session.result_token = 4600 + run
			session.configuration = s.get("run_configuration")
			ResultSessionService.active = session)
		_check.call(screen.find_child("Rewarded_OS27_WATCH_CONTINUE", true, false) != null, "run %d still offers continue" % run)
		var next := func() -> void: left[0] += 1
		if run == 6:
			var navigation := screen.find_child("BottomNavigation", true, false) as ArcadeBottomNavigation
			_check.call(navigation.leave.is_valid(), "the bottom menu leaves through the result screen")
			navigation.leave.call(next)
		else:
			screen.call("_leave_result", next)
		await _runner.get_tree().process_frame
		if run % 3 != 0:
			_check.call(left[0] == run and not hub.fullscreen.is_active(), "run %d leaves without an ad" % run)
		else:
			_check.call(left[0] == run - 1 and hub.fullscreen.active_kind == "interstitial",
				"run %d shows the interstitial and holds the next screen" % run)
			screen.call("_leave_result", func() -> void: left[0] += 10)
			provider.finish_interstitial(hub.fullscreen.active_request_id, "interstitial_natural_game_over")
			await _runner.get_tree().process_frame
			_check.call(left[0] == run and not hub.fullscreen.is_active(), "closing the ad opens the next screen once")
			provider.load_interstitial("interstitial_natural_game_over")
		screen.queue_free()
		await _runner.get_tree().process_frame
	hub.interstitial_ads.dispose()
	for key: String in saved:
		hub.set(key, saved[key])
	ResultSessionService.active = null


func _ranked() -> void:
	var gain: Control = await _mount(Capture.RANKED, func(s: Node) -> void:
		s.set("receipt", Capture.receipt("ACCEPTED", 0, 34, "bronze")))
	gain.call("show_progress", "bronze", 34, Capture.LEAGUES)
	await _runner.get_tree().create_timer(1.0).timeout # RP counts up from the previous value (0.8 s)
	_check.call(_text(gain, "TotalRp") == "34 RP" and _pill(gain, "Delta") == "+34 RP", "Ranked shows total RP and gain")
	_check.call(_text(gain, "ProgressAmount") == "34 / 500 RP"
		and _text(gain, "ProgressCaption") == tr("RR_RP_TO_NEXT").format({"rp": 466, "league": tr("OS20_LEAGUE_SILVER")}),
		"progress uses the server league thresholds")
	var grid: Node = gain.find_child("PerformanceGrid", true, false)
	_check.call(grid != null and grid.get_child_count() == 4 and _text(grid.get_child(0), "Value") == "9 / 10",
		"2x2 performance grid from the verified stats")
	var rounds: Node = gain.find_child("Rounds", true, false)
	_check.call(rounds != null and rounds.get_child_count() == 10 and rounds.get_child(4).get_meta("outcome") == "failed",
		"round timeline follows the played rounds")
	_check.call(_no_ads(gain), "Ranked has no rewarded, multiplier or revive entry point")
	var nav := gain.find_child("BottomNavigation", true, false) as ArcadeBottomNavigation
	_check.call(nav != null and nav.active_destination == 1, "Ranked result keeps Competition selected")
	gain.queue_free()
	var demoted: Dictionary = Capture.receipt("ACCEPTED", 510, -24, "bronze", false, true)
	var loss: Control = await _mount(Capture.RANKED, func(s: Node) -> void: s.set("receipt", demoted))
	await _runner.get_tree().create_timer(1.0).timeout
	_check.call(_pill(loss, "Delta") == "-24 RP" and loss.find_child("Demoted", true, false) != null
		and _text(loss, "TotalRp") == "486 RP", "negative RP and demotion are shown")
	loss.queue_free()
	var up: Control = await _mount(Capture.RANKED, func(s: Node) -> void:
		s.set("receipt", Capture.receipt("ACCEPTED", 480, 42, "silver", true)))
	_check.call(up.find_child("Promoted", true, false) != null, "promotion is shown")
	up.queue_free()
	var review: Control = await _mount(Capture.RANKED, func(s: Node) -> void: s.set("receipt", {"status": "REVIEW_REQUIRED"}))
	_check.call(review.find_child("SubmissionStatus", true, false) != null and review.find_child("TotalRp", true, false) == null
		and review.find_child("PlayAgain", true, false) != null, "pending verification shows no RP and offers Play Again")
	_check.call(_no_ads(review), "pending verification has no ad entry point")
	review.queue_free()
	await _runner.get_tree().process_frame


func _fallback(directory: String) -> void:
	var path: String = directory.path_join("os43-ai.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 1, "played": 3, "auto_fallback": false}))
	file.close()
	var migrated := AiBattleStore.new(path)
	_check.call(int(migrated.data["version"]) == 2 and bool(migrated.data["auto_fallback"])
		and int(migrated.data["played"]) == 3, "v1 AI store migrates to v2 with automatic fallback on")
	migrated.data["auto_fallback"] = false
	migrated.save()
	_check.call(not bool(AiBattleStore.new(path).data["auto_fallback"]), "turning the toggle off stays off in v2")
	DirAccess.remove_absolute(path)
	_check.call(bool(AiBattleStore._empty()["auto_fallback"]), "new players start with automatic AI fallback on")


func _keys() -> void:
	var missing: Array[String] = []
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for key: String in ["RR_RP_TO_NEXT", "RR_ACCURACY", "RR_REACTION", "RR_CORRECT", "RR_MISS_TIMEOUT",
				"RR_STATUS_NOTE", "OS27_GAME_OVER", "OS27_NEW_RECORD"]:
			if tr(key) == key:
				missing.append("%s:%s" % [language, key])
		if not tr("OS37_AUTO_FALLBACK").contains("%d"):
			missing.append("%s:OS37_AUTO_FALLBACK needs %%d" % language)
	TranslationServer.set_locale("en")
	_check.call(missing.is_empty(), "result and fallback keys exist in EN and TR %s" % [missing])


func _layouts() -> void:
	var problems: Array[String] = []
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for logical: Vector2i in SIZES:
			_view.size = Vector2i(1080, roundi(1080.0 * logical.y / logical.x))
			for spec: Array in [[Capture.GAME_OVER, func(s: Node) -> void: Capture.classic(s, true)],
					[Capture.RANKED, func(s: Node) -> void: s.set("receipt", Capture.receipt("ACCEPTED", 0, 34, "bronze"))]]:
				var page: Control = await _mount(spec[0], spec[1])
				var spill: Array[String] = []
				_overflow(page, float(_view.size.x), spill)
				var scroll := page.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
				var nav := page.find_child("BottomNavigation", true, false) as Control
				if scroll.get_global_rect().end.y > nav.get_global_rect().position.y + 1.0:
					spill.append("scroll overlaps navigation")
				if not spill.is_empty():
					problems.append("%s %s %s %s" % [language, logical, String(spec[0]).get_file(), spill])
				page.queue_free()
				await _runner.get_tree().process_frame
	TranslationServer.set_locale("en")
	_check.call(problems.is_empty(), "both results fit EN/TR from 360x640 to tablet above the navigation %s" % [problems])


func _mount(scene: String, setup: Callable) -> Control:
	var screen := (load(scene) as PackedScene).instantiate() as Control
	setup.call(screen)
	_view.add_child(screen)
	for frame: int in range(4):
		await _runner.get_tree().process_frame
	return screen


func _text(node: Node, node_name: String) -> String:
	var label := node.find_child(node_name, true, false) as Label
	return label.text if label != null else ""


func _pill(node: Node, node_name: String) -> String:
	var pill: Node = node.find_child(node_name, true, false)
	return (pill.get_child(0) as Label).text if pill != null else ""


func _no_ads(node: Node) -> bool:
	for item: Node in node.find_children("*", "", true, false):
		if item.name.begins_with("Rewarded") or (item is Button and str((item as Button).text).begins_with("OS27_WATCH")):
			return false
	return true


func _overflow(node: Node, width: float, spill: Array[String]) -> void:
	if node is Control and (node as Control).is_visible_in_tree():
		var rect: Rect2 = (node as Control).get_global_rect()
		if rect.size.x > 0.0 and (rect.position.x < -1.0 or rect.end.x > width + 1.0):
			spill.append(String(node.name))
	for child: Node in node.get_children():
		_overflow(child, width, spill)
