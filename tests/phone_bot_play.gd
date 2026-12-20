extends Node

## Clip plans and titles, every game of the catalog on a fake clock, then real runs on the real clock and a duel.
## Uses its own profile, like the bot on the phone.

func _ready() -> void:
	await get_tree().process_frame
	reparent(get_tree().root)
	SaveService.store = SaveStore.new("user://phone_bot_test_profile.json")
	var failures: int = _plan_errors() + await _game_errors()
	var met: Dictionary = {}
	for number: int in [0, 1, 2, 3, 5, 4]:
		var plan: Dictionary = PhoneBotPlan.for_clip(number)
		var play: Node = load("res://bot/phone_bot_play.gd").new()
		add_child(play)
		play.start(plan)
		while play.is_processing():
			var controller: Variant = play._screen.get("controller") if is_instance_valid(play._screen) else null
			if controller is GameController and is_instance_valid(controller.round.mini_game):
				met[controller.round.mini_game.context.definition.id] = true
			await get_tree().process_frame
		# Only the round it gave away may be lost.
		var wanted: int = play.lost_round - 1 if plan.template == "classic" else 10 - int(play.mistakes)
		var ok: bool = play.score == wanted and wanted >= 5
		failures += 0 if ok else 1
		print("phone_bot play %s clip %d %s: %d of %d" % ["ok" if ok else "FAIL", number, plan.template, play.score, wanted])
		play.queue_free()
		get_tree().current_scene.queue_free()
		get_tree().current_scene = null
		await get_tree().process_frame
	var new_games: int = met.keys().filter(func(id: StringName) -> bool: return id in GameCatalog.OS45_GAMES or id in GameCatalog.OS46_GAMES).size()
	print("phone_bot mix: %d different games in 5 classic clips, %d of them new" % [met.size(), new_games])
	failures += 0 if met.size() >= 35 and new_games >= 15 else 1
	DirAccess.remove_absolute("user://phone_bot_test_profile.json")
	get_tree().quit(1 if failures > 0 else 0)


class FakeScreen extends Node:
	var round: RoundController
	func _submit_game_input(event: InputEvent) -> void:
		round.submit_input(event)


## Right and wrong play in every game, level and round time, 60 frames a second.
func _game_errors() -> int:
	var clock: Array[int] = [0]
	var outcome: Array = []
	var screen := FakeScreen.new()
	screen.round = RoundController.new(RoundTimer.new(func() -> int: return clock[0]))
	screen.round.resolved.connect(func(_id: int, success: bool, reason: StringName) -> void: outcome.append([success, reason]))
	var play: Node = load("res://bot/phone_bot_play.gd").new()
	play._template = "classic"
	play._screen = screen
	var host := Control.new()
	host.size = Vector2(936, 1200)
	add_child(host)
	var games: Array = (load("res://data/game_rules.tres") as GameRules).registry.definitions
	var errors: Dictionary = {}
	for game: MiniGameDefinition in games:
		var played: int = 0
		for seed_value: int in 40:
			var level: int = game.minimum_difficulty + seed_value % (11 - game.minimum_difficulty)
			var durations: Array = PhoneBotPlan.DURATIONS.filter(func(value: int) -> bool: return value >= game.minimum_duration_at(level))
			var duration: int = durations[seed_value % durations.size()]
			var modifier: ChallengeModifierDefinition = ChallengeModifierRegistry.pick(game, level, duration, seed_value)
			for lose: bool in [false, true]:
				outcome.clear()
				if screen.round.prepare(MiniGameContext.new(game, seed_value, level, seed_value, duration, modifier), host):
					played += 1
					screen.round.start()
					play._begin(screen.round.mini_game)
					while outcome.is_empty():
						play._act(screen.round.mini_game, lose)
						clock[0] += 16_667
						screen.round.poll()
					if outcome[0][0] == lose:
						errors.get_or_add(String(game.id), []).append([seed_value, level, duration, lose, outcome[0][1]])
				screen.round.dispose()
		if played < 40:
			errors.get_or_add(String(game.id), []).append("only %d rounds could be prepared" % played)
		await get_tree().process_frame
	play.free()
	screen.free()
	host.queue_free()
	for id: String in errors:
		print("phone_bot game FAIL %s %d %s" % [id, errors[id].size(), errors[id].slice(0, 3)])
	print("phone_bot games: %d of %d played right and wrong" % [games.size() - errors.size(), games.size()])
	return errors.size()


func _plan_errors() -> int:
	var errors: PackedStringArray = []
	var seeds: Dictionary = {}
	var templates: Dictionary = {}
	for number: int in 40:
		var plan: Dictionary = PhoneBotPlan.for_clip(number)
		seeds[plan.seed] = true
		templates["%s:%s" % [plan.template, plan.locale]] = true
		var details: Dictionary = PhoneBotPlan.metadata(plan, 17)
		if str(plan.seed).length() != 32 or not str(details.title).ends_with("#Shorts") or str(details.title).contains("%") \
				or str(details.title).length() > 100 or not str(details.description).contains("play.google.com") \
				or not str(details.description).contains("apps.apple.com"):
			errors.append("clip %d: %s %s" % [number, plan, details])
	if seeds.size() != 40 or templates.size() != 6:
		errors.append("clips repeat: %d seeds, %s" % [seeds.size(), templates.keys()])
	if PhoneBotPlan.interval_seconds(6) != 14400 or PhoneBotPlan.interval_seconds(0) != 86400 or PhoneBotPlan.interval_seconds(5000) != 864:
		errors.append("interval")
	var path: String = "user://phone_bot_test.cfg"
	var file := ConfigFile.new()
	file.set_value("bot", "refresh_token", "kept")
	file.save(path)
	for on: bool in [true, false]:
		PhoneBotPlan.save_switch(on, path)
		file.load(path)
		if file.get_value("bot", "enabled") != on or file.get_value("bot", "continuous") != on or file.get_value("bot", "refresh_token") != "kept":
			errors.append("settings switch %s" % on)
	DirAccess.remove_absolute(path)
	print("phone_bot plan %s" % ("ok" if errors.is_empty() else "FAIL\n" + "\n".join(errors)))
	return errors.size()
