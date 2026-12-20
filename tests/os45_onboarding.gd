extends RefCounted

## Onboarding redesign: dynamic mini-game count, the engine's instruction ("Tap GREEN") stays visible with a
## target preview, timer starts only after the reveal, success/error feedback with unlimited retries, the three
## mechanics in order, Medium by default, persisted level, starter reward card only on a first run, animated
## step dots, Skip kept, EN/TR keys, and 360x640..tablet layouts. Uses a throwaway save.

const TUTORIAL: String = "res://scenes/tutorial.tscn"
const SIZES: Array[Vector2i] = [Vector2i(360, 640), Vector2i(390, 844), Vector2i(768, 1024)]
const KEYS: Array[String] = ["ONBOARD_WELCOME_COUNT", "ONBOARD_TUTORIAL_STEP", "ONBOARD_MECHANIC_COLOR",
	"ONBOARD_MECHANIC_SHAPE", "ONBOARD_MECHANIC_REACTION", "ONBOARD_CORRECT", "ONBOARD_TRY_AGAIN",
	"ONBOARD_RECOMMENDED", "ONBOARD_LEVEL_EASY_DESC", "ONBOARD_LEVEL_MEDIUM_DESC", "ONBOARD_LEVEL_HARD_DESC",
	"ONBOARD_LEVEL_EXPERT_DESC", "PLAY_LEVEL_EASY", "PLAY_LEVEL_MEDIUM", "PLAY_LEVEL_HARD", "PLAY_LEVEL_EXPERT",
	"ONBOARD_REPLAY_DONE", "ONBOARD_START", "ONBOARD_PLAY_FIRST", "ONBOARD_READY_TITLE"]

var _check: Callable
var _runner: Node
var _view: SubViewport
var _path: String


func run(runner: Node, check: Callable, directory: String) -> void:
	_runner = runner
	_check = check
	var saved_store: SaveStore = SaveService.store
	var saved_locale: String = TranslationServer.get_locale()
	var saved_motion: bool = SettingsService.reduced_motion
	var saved_base: String = OnlineService.get("_base")
	OnlineService.set("_base", "http://127.0.0.1:9")
	_path = directory.path_join("os45-profile.json")
	SettingsService.reduced_motion = true
	TranslationServer.set_locale("en")
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2337)
	runner.add_child(_view)
	await _welcome()
	await _tutorial()
	await _speed()
	await _complete()
	_keys()
	await _layouts()
	_view.queue_free()
	DirAccess.remove_absolute(_path)
	SettingsService.reduced_motion = saved_motion
	OnlineService.set("_base", saved_base)
	TranslationServer.set_locale(saved_locale)
	SaveService.store = saved_store


func _welcome() -> void:
	var screen: Control = await _mount(0)
	var count: int = screen.call("registered_game_count")
	var registry: GameRules = load("res://data/game_rules.tres") as GameRules
	_check.call(count > 0 and count == registry.registry.definitions.size()
		and _text(screen, "GameCount") == tr("ONBOARD_WELCOME_COUNT") % count, "welcome shows the registered mini-game count")
	_check.call(screen.find_child("Logo", true, false) != null and screen.find_child("Wordmark", true, false) != null
		and (screen.find_child("PrimaryButton", true, false) as Button).text == "ONBOARD_START", "logo, wordmark and Let's Play")
	var dots: Node = screen.find_child("StepDots", true, false)
	_check.call(dots.get_child(0).get_meta("active") and not dots.get_child(1).get_meta("active"), "step dots mark step 1")
	_check.call(screen.find_child("Skip", true, false) != null, "Skip is offered")
	screen.queue_free()
	await _runner.get_tree().process_frame


func _tutorial() -> void:
	var screen: Control = await _mount(1)
	var runner: Node = screen.find_children("*", "TutorialChallengeRunner", true, false)[0]
	var game := runner.find_children("*", "ChoiceGrid", true, false)[0] as ChoiceGrid
	var prompt := game.find_children("*", "ChallengePrompt", true, false)[0] as ChallengePrompt
	_check.call(prompt.is_visible_in_tree() and prompt.instruction_text == tr("CHOOSE_COLOR") % tr(ChoiceGrid.COLOR_KEYS[game.correct_index]),
		"the engine's colour instruction is visible (regression: it was hidden)")
	var swatch := screen.find_child("TargetPreview", true, false) as Panel
	_check.call(swatch != null and (swatch.get_theme_stylebox("panel") as StyleBoxFlat).bg_color == ChoiceGrid.COLORS[game.correct_index],
		"large target preview uses the target colour")
	_check.call(not bool(runner.get("_started")), "timer waits while the question appears")
	await _runner.get_tree().create_timer(0.75).timeout
	_check.call(bool(runner.get("_started")), "timer starts once the question is fully visible")
	var passed: Array[bool] = [false]
	runner.challenge_passed.connect(func() -> void: passed[0] = true)
	runner.call("handle_input", _tap(game, (game.correct_index + 1) % 4))
	await _runner.get_tree().process_frame
	_check.call(not passed[0] and _text(runner, "Feedback") == "ONBOARD_TRY_AGAIN", "wrong answer shows Try again")
	await _runner.get_tree().create_timer(0.7).timeout
	game = runner.find_children("*", "ChoiceGrid", true, false)[0] as ChoiceGrid
	runner.call("handle_input", _tap(game, game.correct_index))
	await _runner.get_tree().process_frame
	_check.call(_text(runner, "Feedback") == "ONBOARD_CORRECT", "correct answer shows Correct (unlimited retries)")
	await _runner.get_tree().create_timer(0.7).timeout
	_check.call(passed[0] and int(screen.get("_challenge_index")) == 1
		and _text(screen, "MechanicTitle") == "ONBOARD_MECHANIC_SHAPE", "then the shape mechanic follows")
	var ids: Array = (screen.get("CHALLENGES") as Array).map(func(item: Dictionary) -> StringName: return item["id"])
	_check.call(ids == [&"color_choice", &"odd_shape", &"tap_target"], "color, shape and reaction on the real registry games")
	screen.queue_free()
	await _runner.get_tree().process_frame


func _speed() -> void:
	var screen: Control = await _mount(2, func() -> void: SaveService.store.round_duration_ms = 1000)
	_check.call(bool(screen.find_child("Speed_3000", true, false).get_meta("selected"))
		and screen.find_child("Recommended", true, false) != null, "first run defaults to Medium (Recommended)")
	(screen.find_child("Speed_5000", true, false) as GradientCard).pressed.emit()
	await _runner.get_tree().process_frame
	_check.call(bool(screen.find_child("Speed_5000", true, false).get_meta("selected")), "tapping Easy selects it")
	_check.call(screen.find_child("SpeedCards", true, false).get_child_count() == 4, "four difficulty levels are offered")
	_check.call((screen.find_child("Speed_2000", true, false).find_child("Icon", true, false) as Control).size.x > 0.0, "level icons are visible")
	(screen.find_child("PrimaryButton", true, false) as Button).pressed.emit()
	await _runner.get_tree().process_frame
	_check.call(SaveService.store.round_duration_ms == 5000 and int(screen.get("_step")) == 3, "chosen level persists as the round time")
	screen.queue_free()
	await _runner.get_tree().process_frame


func _complete() -> void:
	var screen: Control = await _mount(3)
	_check.call(screen.find_child("RewardCard", true, false) != null and screen.find_child("Chest", true, false) != null
		and (screen.find_child("PrimaryButton", true, false) as Button).text == "ONBOARD_PLAY_FIRST",
		"first run shows the chest, +100 SC card and Play Your First Game")
	_check.call(not screen.find_child("Skip", true, false).visible, "no Skip on the last step")
	screen.queue_free()
	await _runner.get_tree().process_frame
	var replay: Control = await _mount(3, func() -> void: SaveService.store.onboarding_complete = true)
	replay.set("_step", 3)
	replay.call("_show_step", false)
	await _runner.get_tree().process_frame
	_check.call(replay.find_child("RewardCard", true, false) == null, "replay never offers the starter reward again")
	replay.queue_free()
	await _runner.get_tree().process_frame


func _keys() -> void:
	var missing: Array[String] = []
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for key: String in KEYS:
			if tr(key) == key:
				missing.append("%s:%s" % [language, key])
		if tr("ONBOARD_WELCOME_COUNT").contains("30"):
			missing.append(language + ": count is hard-coded")
	TranslationServer.set_locale("en")
	_check.call(missing.is_empty(), "onboarding keys exist in EN and TR %s" % [missing])


func _layouts() -> void:
	var problems: Array[String] = []
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for logical: Vector2i in SIZES:
			_view.size = Vector2i(1080, roundi(1080.0 * logical.y / logical.x))
			for step: int in range(4):
				var page: Control = await _mount(step)
				var spill: Array[String] = []
				_overflow(page.find_child("StepBody", true, false), float(_view.size.x), spill)
				var cta := page.find_child("PrimaryButton", true, false) as Control
				if cta != null and cta.get_global_rect().end.y > _view.size.y:
					spill.append("CTA below the screen")
				if cta != null and cta.size.y < ArenaPremiumTheme.px(48):
					spill.append("CTA under 48")
				if not spill.is_empty():
					problems.append("%s %s step%d %s" % [language, logical, step + 1, spill])
				page.queue_free()
				await _runner.get_tree().process_frame
	TranslationServer.set_locale("en")
	_check.call(problems.is_empty(), "every step fits EN/TR from 360x640 to tablet %s" % [problems])


func _mount(step: int, setup: Callable = Callable()) -> Control:
	DirAccess.remove_absolute(_path)
	SaveService.store = SaveStore.new(_path)
	SaveService.store.onboarding_step = step
	if setup.is_valid():
		setup.call()
	var screen := (load(TUTORIAL) as PackedScene).instantiate() as Control
	_view.add_child(screen)
	for frame: int in range(4):
		await _runner.get_tree().process_frame
	return screen


func _tap(game: ChoiceGrid, index: int) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.pressed = true
	event.position = game.get_global_transform_with_canvas() * game.cells[index].get_center()
	return event


func _text(node: Node, node_name: String) -> String:
	var label := node.find_child(node_name, true, false) as Label
	return label.text if label != null else ""


func _overflow(node: Node, width: float, spill: Array[String]) -> void:
	if node is Control and (node as Control).is_visible_in_tree():
		var rect: Rect2 = (node as Control).get_global_rect()
		if rect.size.x > 0.0 and (rect.position.x < -1.0 or rect.end.x > width + 1.0):
			spill.append(String(node.name))
	for child: Node in node.get_children():
		_overflow(child, width, spill)
