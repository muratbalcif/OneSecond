extends Node

## Manual capture of AI Battle gameplay, one shot per catalog microgame (needs a window, not headless):
## godot --path . res://tests/ai_battle_gameplay_capture.tscn -- /absolute/output/folder [WxH] [locale] [prefix]
## Uses a local AI ticket and a throwaway save; nothing reaches a server or the player's profile.

func _ready() -> void:
	_run.call_deferred()


## First seed whose round 1 is the given microgame (deterministic, so captures are reproducible).
static func seed_for(microgame_id: String) -> String:
	for index: int in range(10000):
		var candidate: String = ("capture:%d" % index).md5_text()
		if RankedCatalog.round_order(candidate)[0] == microgame_id:
			return candidate
	return ""


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path():
		get_tree().quit(1)
		return
	var folder: String = args[0]
	var window_size := Vector2i(390, 844)
	if args.size() > 1 and "x" in args[1]:
		var parts: PackedStringArray = args[1].split("x")
		window_size = Vector2i(int(parts[0]), int(parts[1]))
	var locale: String = args[2] if args.size() > 2 else "en"
	var prefix: String = args[3] if args.size() > 3 else "ai"
	get_window().size = window_size
	SaveService.store = SaveStore.new(folder.path_join("ai-capture.json"))
	SaveService.store.onboarding_complete = true
	TranslationServer.set_locale(locale)
	SaveService.store.language = locale
	if prefix == "classic":
		await _classic(folder, locale)
		DirAccess.remove_absolute(folder.path_join("ai-capture.json"))
		get_tree().quit()
		return
	for game: Dictionary in RankedCatalog.GAMES:
		var id: String = str(game["id"])
		var screen := (load("res://scenes/ranked.tscn") as PackedScene).instantiate() as Control
		screen.set("ticket", RankedTicket.local_ai(seed_for(id), "hard"))
		add_child(screen)
		# Countdown is 650 ms; wait until the round is live, then let layout settle.
		var deadline: int = Time.get_ticks_msec() + 2500
		while Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
			var session: GameSession = screen.get("_session")
			if session != null and session.phase == GameState.Phase.PLAYING:
				break
		for frame: int in range(6):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(folder.path_join("%s_%s_%s.png" % [prefix, id, locale]))
		var state: String = {"missing_number": "correct", "quick_math": "wrong", "tap_target": "timeout",
			"color_choice": "leave"}.get(id, "")
		if not state.is_empty() and prefix != "before":
			await _feedback_shot(screen, state)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(folder.path_join("%s_%s_%s_%s.png" % [prefix, id, state, locale]))
		screen.free()
	DirAccess.remove_absolute(folder.path_join("ai-capture.json"))
	get_tree().quit()


## Drives one round to a feedback state through the screen's own input path.
func _feedback_shot(screen: Control, state: String) -> void:
	var round: RoundController = screen.get("_round")
	var game := round.mini_game as ChoiceGrid
	match state:
		"correct", "wrong":
			var index: int = game.correct_index if state == "correct" else (game.correct_index + 1) % 4
			var touch := InputEventScreenTouch.new()
			touch.pressed = true
			touch.position = game.get_global_transform_with_canvas() * game.cells[index].get_center()
			screen.call("_input", touch)
		"timeout":
			var deadline: int = Time.get_ticks_msec() + 3000
			while Time.get_ticks_msec() < deadline and (screen.get("_session") as GameSession).phase == GameState.Phase.PLAYING:
				await get_tree().process_frame
		"leave":
			screen.call("_ask_leave")
	for frame: int in range(4):
		await get_tree().process_frame


## Classic gameplay with a single-game registry, to confirm the shared scenes still look right there.
func _classic(folder: String, locale: String) -> void:
	var rules := load("res://data/game_rules.tres") as GameRules
	for definition: MiniGameDefinition in rules.registry.definitions:
		if not RankedCatalog.COMPATIBILITY.has(str(definition.id)):
			continue
		var entry := definition.duplicate() as MiniGameDefinition
		entry.minimum_difficulty = 1
		var single := MiniGameRegistry.new()
		single.definitions.append(entry)
		var local_rules := rules.duplicate() as GameRules
		local_rules.registry = single
		var screen := (load("res://scenes/gameplay.tscn") as PackedScene).instantiate() as SafeScreen
		screen.set("rules", local_rules)
		add_child(screen)
		for frame: int in range(30):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(folder.path_join("classic_%s_%s.png" % [definition.id, locale]))
		screen.free()
