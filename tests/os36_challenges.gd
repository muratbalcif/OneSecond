extends RefCounted

## OS-36 premium Daily / Weekly Challenge: real challenge data, duration selection and persistence, record per
## configuration, reward states without granting, rollover, countdown, dynamic objectives, claim states, navigation,
## EN/TR, layout, reduced motion and assets. Throwaway save and in-memory progression only.

const SCENE: String = "res://scenes/progression.tscn"
const SIZES: Array[Vector2i] = [Vector2i(360, 640), Vector2i(390, 844), Vector2i(430, 932)]
const Capture = preload("res://tests/os36_capture.gd")

var _check: Callable
var _runner: Node
var _view: SubViewport


func run(runner: Node, check: Callable, directory: String) -> void:
	_runner = runner
	_check = check
	var saved_store: SaveStore = SaveService.store
	var saved_progression: PlayerProgression = ProgressionService.progression
	var saved_player: Dictionary = OnlineService.player.duplicate()
	var saved_state: int = OnlineService.state
	var saved_locale: String = TranslationServer.get_locale()
	DirAccess.remove_absolute(directory.path_join("os36-challenges.json"))
	SaveService.store = SaveStore.new(directory.path_join("os36-challenges.json"))
	SaveService.store.onboarding_complete = true
	SaveService.store.round_duration_ms = 2000
	OnlineService.player = {}
	TranslationServer.set_locale("en")
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2337)
	runner.add_child(_view)
	_rules()
	await _daily()
	await _weekly()
	await _states()
	await _layout()
	await _routing()
	_view.queue_free()
	_reset_duration()
	OnlineService.player = saved_player
	OnlineService.state = saved_state
	TranslationServer.set_locale(saved_locale)
	ProgressionService.progression = saved_progression
	SaveService.store = saved_store


func _reset_duration() -> void:
	(load("res://ui/progression/progression_screen.gd") as GDScript).set("_daily_duration_ms", 0)


func _open(page: StringName) -> Control:
	var screen := (load(SCENE) as PackedScene).instantiate() as Control
	screen.set("page", page)
	_view.add_child(screen)
	await _frames(6)
	return screen


func _text(root: Node, node_name: String) -> String:
	var label := root.find_child(node_name, true, false) as Label if root != null else null
	return label.text if label != null else ""


func _pill(root: Node, node_name: String) -> String:
	var pill := root.find_child(node_name, true, false) as StatusPill
	return pill.label.text if pill != null else ""


func _rules() -> void:
	var missing: Array[String] = []
	for id: String in ArenaPremiumTheme.CHALLENGE_ASSETS:
		var art: Texture2D = ArenaPremiumTheme.texture(id)
		if art == null or art.get_width() < 16:
			missing.append(id)
	for id: String in ChallengeView.OBJECTIVE_ICONS.values():
		if ArenaPremiumTheme.texture(id) == null:
			missing.append(id)
	_check.call(missing.is_empty(), "every OS-36 illustration and objective icon loads %s" % [missing])
	_check.call(ChallengeView.countdown(86400 + 9 * 3600 + 44 * 60 + 22) == "Resets in 1d 09:44:22"
		and ChallengeView.countdown(59) == "Resets in 00:00:59" and ChallengeView.countdown(-5) == "Resets in 00:00:00",
		"countdown formats days, hours and never goes negative")
	var icons: Array = ["PROG_MISSION_SUCCESS", "PROG_MISSION_DAILY", "PROG_MISSION_RUNS"].map(ChallengeView.objective_icon)
	_check.call(icons.size() == 3 and icons[0] != icons[1] and icons[1] != icons[2] and icons[0] != icons[2]
		and ChallengeView.objective_icon("UNKNOWN") == "ch_play", "objective types get distinct icons with a safe fallback")
	_check.call(ChallengeView.rules_text().contains(str(DailyChallenge.ROUND_COUNT)) and ChallengeView.rules_text().contains("\n"),
		"rules text comes from the challenge round count")
	var keys: Dictionary = {}
	var pattern := RegEx.new()
	pattern.compile("\"(OS36_[A-Z0-9_]+)\"")
	for path: String in ["res://ui/progression/challenge_view.gd", "res://ui/progression/progression_screen.gd"]:
		for found: RegExMatch in pattern.search_all(FileAccess.get_file_as_string(path)):
			keys[found.get_string(1)] = true
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		var untranslated: Array[String] = []
		for key: String in keys:
			if TranslationServer.translate(key) == key:
				untranslated.append(key)
		_check.call(untranslated.is_empty() and keys.size() >= 14, "%s translates all %d OS-36 strings %s"
			% [language, keys.size(), untranslated])
	TranslationServer.set_locale("tr")
	_check.call(TranslationServer.translate("OS36_DAILY_TITLE") == "Günlük Mücadele"
		and TranslationServer.translate("OS36_PLAY") == "Mücadeleyi Başlat"
		and ChallengeView.countdown(3600).begins_with("Yenilenmesine"), "Turkish challenge copy matches the spec")
	TranslationServer.set_locale("en")


func _daily() -> void:
	_reset_duration()
	ProgressionService.progression = Capture.progression("new", 2000)
	var before: Dictionary = ProgressionService.progression.data.duplicate(true)
	var screen: Control = await _open(&"daily")
	var rules: Node = screen.find_child("RulesCard", true, false)
	_check.call(rules != null and _text(rules.find_child("Rule0", true, false), "Value") == str(DailyChallenge.ROUND_COUNT)
		and _text(rules.find_child("Rule1", true, false), "Value") == "+%d" % DailyChallenge.POINTS_PER_CORRECT
		and (rules.find_child("Rule2", true, false) != null) == DailyChallenge.CONTINUES_AFTER_MISS,
		"rules card shows the real round count, points and continue rule")
	var selector := screen.find_child("DurationSelector", true, false) as DurationSelector
	_check.call(selector != null and selector.selected_ms == 2000 and selector.get_child_count() == RoundDuration.VALUES.size(),
		"duration selector offers every supported duration and starts at the saved one")
	var info: Node = screen.find_child("DailyInfo", true, false)
	var now: int = ProgressionService.clock.now()
	_check.call(_text(info, "Date").begins_with(ProgressionClock.day(now))
		and _text(info, "Reward") == "+%d XP" % ProgressionCatalog.RULES.daily_completion_xp
		and _text(info, "Record") == "OS36_NO_RECORD"
		and _text(info, "Reset").contains(ProgressionClock.day(ProgressionClock.next_day(now))),
		"new player sees today's UTC date, the real first-completion XP, no record and the next UTC reset")
	var play := screen.get("_daily_action") as Button
	_check.call(play != null and play.name == "PlayChallenge" and play.text == "OS36_PLAY" and not play.disabled,
		"Play Challenge is available")
	var challenge_3s := DailyChallenge.new(ProgressionClock.day(now), 3000, not SettingsService.one_handed)
	ProgressionService.progression.data["daily_challenges"][challenge_3s.id] = 6
	selector.duration_changed.emit(3000)
	await _frames(2)
	info = screen.find_child("DailyInfo", true, false)
	_check.call(_text(info, "Record") == "Personal best: 6 / %d" % DailyChallenge.ROUND_COUNT and play.text == "ACTION_RESTART",
		"changing duration shows that configuration's own record")
	screen.free()
	screen = await _open(&"daily")
	_check.call((screen.find_child("DurationSelector", true, false) as DurationSelector).selected_ms == 3000,
		"the chosen duration is kept when returning to the screen")
	screen.free()
	_reset_duration()
	ProgressionService.progression.data["daily_challenges"].erase(challenge_3s.id)
	_check.call(ProgressionService.progression.data["reward_ledger"] == before["reward_ledger"]
		and int(ProgressionService.progression.data["profile"]["total_xp"]) == int(before["profile"]["total_xp"]),
		"rendering the Daily Challenge grants no XP or rewards")
	ProgressionService.progression = Capture.progression("completed", 2000)
	screen = await _open(&"daily")
	info = screen.find_child("DailyInfo", true, false)
	_check.call(_text(info, "Reward") == "OS36_REWARD_EARNED" and not _text(info, "Reward").contains("XP")
		and _text(info, "Record").contains("7"), "a completed challenge shows Reward earned, never the reward again")
	screen.free()
	ProgressionService.progression = Capture.progression("new", 2000)
	ProgressionService.progression.data["clock_state"]["day_index"] = ProgressionClock.day_index(now) + 1
	screen = await _open(&"daily")
	_check.call(_text(screen.find_child("DailyInfo", true, false), "Reward") == "PROG_CLOCK_ROLLBACK",
		"a device clock behind the latest progression day pauses the reward")
	screen.free()


func _weekly() -> void:
	ProgressionService.progression = Capture.progression("zero", 2000)
	var before: Dictionary = ProgressionService.progression.data.duplicate(true)
	var screen: Control = await _open(&"weekly")
	var objectives: Array[Dictionary] = ProgressionService.progression.weekly_objectives()
	var cards: Array[Node] = screen.find_children("Objective_*", "", true, false)
	var overview: Node = screen.find_child("WeeklyOverview", true, false)
	var bar := overview.find_child("WeeklyProgress", true, false) as ProgressBar
	_check.call(cards.size() == objectives.size() and _text(overview, "WeeklyCount") == "0 / %d" % objectives.size()
		and bar.value == 0.0, "zero progress renders every objective and an empty overall bar")
	var period: Dictionary = ProgressionService.progression.data["weekly_challenge"]
	var now: int = ProgressionService.clock.now()
	_check.call(_pill(overview, "WeekId") == String(period["id"]).get_slice(":", 1)
		and _pill(overview, "WeekReward") == "+%d XP" % ProgressionCatalog.RULES.weekly_completion_xp,
		"overview shows the real week id and weekly XP")
	_check.call(_text(overview, "Reset").begins_with("Resets in")
		and _text(overview, "Reset") == ChallengeView.countdown(ProgressionClock.next_week(now) - now)
		or _text(overview, "Reset") == ChallengeView.countdown(ProgressionClock.next_week(now) - now - 1),
		"countdown measures the real time to the weekly reset")
	_check.call(screen.find_child("ClaimableBadge", true, false) == null and screen.find_child("ClaimWeekly", true, false) == null,
		"no fake claimable reward is shown")
	_check.call(ProgressionService.progression.data == before, "rendering the Weekly Challenge changes nothing")
	screen.free()
	ProgressionService.progression = Capture.progression("partial", 2000)
	var first: Dictionary = ProgressionService.progression.weekly_objectives()[0]
	screen = await _open(&"weekly")
	var card: Node = screen.find_child("Objective_" + String(first["description_key"]).trim_prefix("PROG_MISSION_").to_lower(), true, false)
	var meter := card.find_child("ObjectiveProgress", true, false) as ProgressBar
	_check.call(_text(card, "Count") == "%d / %d" % [first["progress"], first["target"]] and meter.value == float(first["progress"])
		and card.find_child("Completed", true, false) == null, "partial progress shows the real counts without a check")
	screen.free()
	ProgressionService.progression = Capture.progression("completed", 2000)
	screen = await _open(&"weekly")
	var total: int = ProgressionService.progression.weekly_objectives().size()
	_check.call(_text(screen, "WeeklyCount") == "%d / %d" % [total, total]
		and screen.find_children("Completed", "", true, false).size() == total
		and screen.find_child("ClaimWeekly", true, false) != null and screen.find_child("ClaimableBadge", true, false) != null,
		"a completed week checks every objective and offers the existing claim once")
	var ledger: Dictionary = ProgressionService.progression.data["reward_ledger"]
	var id: String = ProgressionService.progression.data["weekly_challenge"]["id"]
	var claim := screen.find_child("ClaimWeekly", true, false) as Button
	claim.pressed.emit()
	if is_instance_valid(claim):
		claim.pressed.emit()
	await _frames(3)
	_check.call(int(ledger[id]["claimed_at"]) > 0 or ProgressionService.progression.data["reward_ledger"][id]["claimed_at"] > 0,
		"claiming goes through the existing ledger")
	screen.free()
	ProgressionService.progression = Capture.progression("claimed", 2000)
	screen = await _open(&"weekly")
	_check.call(screen.find_child("WeeklyDone", true, false) != null and screen.find_child("ClaimWeekly", true, false) == null
		and screen.find_child("ClaimableBadge", true, false) == null, "a claimed week shows Claimed and no claim button")
	screen.free()
	ProgressionService.progression = Capture.progression("zero", 2000)
	(ProgressionService.progression.data["weekly_challenge"]["items"] as Array).pop_back()
	screen = await _open(&"weekly")
	_check.call(screen.find_children("Objective_*", "", true, false).size() == objectives.size() - 1
		and _text(screen, "WeeklyCount") == "0 / %d" % (objectives.size() - 1), "objective cards follow the configured count")
	screen.free()
	ProgressionService.progression = Capture.progression("zero", 2000)
	ProgressionService.progression.data["weekly_challenge"]["id"] = "weekly:2020-W01"
	screen = await _open(&"weekly")
	_check.call(_text(screen, "Reset") == "PROG_CLOCK_ROLLBACK", "a stale week does not show a countdown")
	screen.free()


func _states() -> void:
	ProgressionService.progression = Capture.progression("new", 2000)
	for scenario: Array in [[{}, OnlineService.State.ONLINE, "guest"],
			[{"id": "p", "username": "tester", "accountState": "linked"}, OnlineService.State.ONLINE, "authenticated"],
			[{}, OnlineService.State.DEGRADED, "offline"]]:
		OnlineService.player = scenario[0]
		OnlineService.state = scenario[1]
		var screen: Control = await _open(&"daily")
		var play := screen.get("_daily_action") as Button
		_check.call(play != null and not play.disabled, "%s player can start the local Daily Challenge" % scenario[2])
		screen.free()
	OnlineService.player = {}
	OnlineService.state = OnlineService.State.ONLINE
	SaveService.store.reduced_motion = true
	var still: Control = await _open(&"weekly")
	_check.call((still.find_child("Hero", true, false) as Control).modulate.a == 1.0, "reduced motion skips the hero entrance")
	still.free()
	SaveService.store.reduced_motion = false
	var moving := (load(SCENE) as PackedScene).instantiate() as Control
	moving.set("page", &"daily")
	_view.add_child(moving)
	_check.call((moving.find_child("Hero", true, false) as Control).modulate.a < 1.0, "the hero fades in once otherwise")
	var timers: int = moving.find_children("*", "Timer", true, false).size()
	moving.free()
	_check.call(timers >= 1, "screen timers are children of the screen and freed with it")


func _layout() -> void:
	var problems: Array[String] = []
	for page: StringName in [&"daily", &"weekly"]:
		ProgressionService.progression = Capture.progression("partial", 2000)
		for physical: Vector2i in SIZES:
			_view.size = Vector2i(1080, roundi(1080.0 * physical.y / physical.x))
			for language: String in ["en", "tr"]:
				TranslationServer.set_locale(language)
				var screen: Control = await _open(page)
				await _runner.get_tree().create_timer(0.25).timeout
				var tag: String = "%s %s %dx%d" % [page, language, physical.x, physical.y]
				for node: Node in screen.find_children("*", "Control", true, false):
					var control := node as Control
					if not control.is_visible_in_tree() or control is ScrollContainer:
						continue
					var rect: Rect2 = control.get_global_rect()
					if control is Button and rect.size.x > 0.0 and (rect.end.x > _view.size.x + 1.0 or rect.position.x < -1.0):
						problems.append("%s %s overflows" % [tag, node.name])
					if control is Button and rect.end.y <= _view.size.y and rect.size.x > 0.0 \
							and minf(rect.size.x, rect.size.y) < ArenaPremiumTheme.px(43.5):
						problems.append("%s %s %s" % [tag, node.name, rect.size])
					if control is Label and (control as Label).autowrap_mode == TextServer.AUTOWRAP_OFF:
						var label := control as Label
						var needed: float = label.get_theme_font("font").get_string_size(TranslationServer.translate(label.text),
							HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
						if needed > label.size.x + 2.0 and label.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING:
							problems.append("%s '%s' clipped" % [tag, label.text])
				var nav: Control = screen.get("_navigation")
				var scroll: Control = screen.get("_scroll")
				if scroll.get_global_rect().end.y > nav.get_global_rect().position.y + 1.0:
					problems.append("%s content under navigation" % tag)
				if physical.y >= 844:
					var body: Control = screen.get("_body")
					if body.get_combined_minimum_size().y + ArenaPremiumTheme.px(10) > scroll.size.y + 2.0:
						problems.append("%s needs scrolling (%d > %d)" % [tag, body.get_combined_minimum_size().y
							+ ArenaPremiumTheme.px(10), scroll.size.y])
				var hero := screen.find_child("Hero", true, false) as TextureRect
				if hero.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_CENTERED:
					problems.append("%s hero may distort" % tag)
				if page == &"daily":
					var widths: Array = (screen.find_child("DurationSelector", true, false) as Control).get_children() \
						.map(func(button: Control) -> int: return roundi(button.size.x))
					if widths.max() - widths.min() > 2:
						problems.append("%s duration widths %s" % [tag, widths])
				screen.free()
	TranslationServer.set_locale("en")
	_view.size = Vector2i(1080, 2337)
	_check.call(problems.is_empty(), "Daily and Weekly fit 360–430 pt in EN/TR: no overflow, 44 pt targets, no clipped text, "
		+ "nothing under the nav, tall phones without scrolling %s" % [problems.slice(0, 6)])


func _routing() -> void:
	var tree: SceneTree = _runner.get_tree()
	ProgressionService.progression = Capture.progression("new", 2000)
	SceneRouter.progression(&"weekly")
	await _wait(tree, SCENE)
	var nav: Control = tree.current_scene.find_child("BottomNavigation", true, false)
	_check.call(nav != null and nav.get_node("NavigationItems").get_child_count() == 4, "Weekly keeps the shared navigation")
	(tree.current_scene.find_child("RewardsCard", true, false) as GradientCard).pressed.emit()
	await _frames(4)
	_check.call(tree.current_scene.get("page") == &"rewards", "Rewards card opens the existing Rewards page")
	SceneRouter.progression(&"daily")
	await _frames(4)
	var screen: Node = tree.current_scene
	var play := screen.get("_daily_action") as Button
	play.pressed.emit()
	_check.call(play.disabled and screen.get("_starting") == true, "Play Challenge locks after the first tap")
	play.pressed.emit()
	await _frames(4)
	var config: RunConfiguration = tree.current_scene.get("run_configuration") \
		if tree.current_scene != null and tree.current_scene.scene_file_path == SceneRouter.GAMEPLAY_PATH else null
	_check.call(config != null and config.daily_challenge != null and config.duration_ms == 2000,
		"Play Challenge starts the pinned daily run with the selected duration")
	SceneRouter.menu()
	await _wait(tree, "res://scenes/main_menu.tscn")


func _wait(tree: SceneTree, path: String) -> bool:
	for attempt: int in range(40):
		if tree.current_scene != null and tree.current_scene.scene_file_path == path:
			await tree.process_frame
			return true
		await tree.process_frame
	return false


func _frames(count: int) -> void:
	for frame: int in count:
		await _runner.get_tree().process_frame
