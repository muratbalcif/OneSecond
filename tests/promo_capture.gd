extends Node

## Ad footage: a bot plays the real Classic mode and Godot's movie writer records it. Use a throwaway HOME so the
## desktop save is untouched, and an invalid API address so nothing goes online:
## Needs a temporary override.cfg with [display] window/size/window_width_override=1080, window_height_override=1920,
## window/size/always_on_top=true (macOS freezes the picture of a covered window).
## HOME=<tmp> ONESECOND_API_BASE_URL=http://invalid.test godot --path . --fixed-fps 60 \
##   --write-movie <clip.avi> res://tests/promo_capture.tscn -- <events.json> <tr|en> <duration_ms> <seed> <rounds> [game,game,…]
## The last round is lost on purpose. The events file holds the frame of every round for editing.

const FPS: int = 60
## Games that read at a glance in a one second cut.
const GAMES: Array[StringName] = [&"tap_target", &"color_choice", &"largest_shape", &"odd_shape", &"smallest_shape",
	&"moving_target", &"find_pair", &"arrow_hunt", &"color_conflict", &"flash_target", &"biggest_number", &"true_false",
	&"shadow_match", &"stop_the_bar", &"catch_falling", &"dodge_obstacle"]

var _frame: int
var _started: bool
var _screen: Control
var _controller: GameController
var _rounds: int
var _round_start: int = -1
var _acted: int = -1
var _steps: int
var _press: Vector2
var _tap_frame: int = -100
var _ring := Node2D.new()
var _events: Array[Dictionary] = []
var _end_frame: int = -1
var _file: String


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_file = args[0]
	TranslationServer.set_locale(args[1])
	SaveService.store.language = args[1]
	SaveService.store.music_enabled = false # the edit lays one unbroken track under the cuts
	_rounds = int(args[4])
	var wordmark := Image.new()
	wordmark.load_svg_from_string(FileAccess.get_file_as_string("res://assets/branding/wordmark.svg"), 5.0)
	wordmark.save_png(_file.get_base_dir().path_join("wordmark.png"))
	for id: StringName in GameCatalog.OS45_GAMES:
		SaveService.store.mark_tutorial_seen(id)
	_screen = (load("res://scenes/gameplay.tscn") as PackedScene).instantiate() as Control
	var rules: GameRules = (_screen.get("rules") as GameRules).duplicate() as GameRules
	var registry := MiniGameRegistry.new()
	var wanted: Array = Array(args[5].split(",")) if args.size() > 5 else GAMES
	registry.definitions = rules.registry.definitions.filter(func(game: MiniGameDefinition) -> bool: return String(game.id) in wanted)
	rules.registry = registry
	_screen.set("rules", rules)
	_screen.set("run_configuration", RunConfiguration.new(int(args[2]), false, false, false, &"classic", &"", 0, int(args[3])))
	# The result page replaces the current scene, so this node must not be it.
	await get_tree().process_frame
	reparent(get_tree().root)
	get_tree().root.add_child(_screen)
	get_tree().current_scene = _screen
	_controller = _screen.get("controller")
	# The movie writer renders slower than real time, so the round clock has to follow frames.
	var clock: Callable = func() -> int: return roundi(_frame * 1000000.0 / FPS)
	_controller.round.timer._clock = clock
	_controller._phase_timer._clock = clock
	_controller._phase_timer.start(rules.countdown_ms)
	AppState.foreground_changed.disconnect(_controller.set_foreground)
	_controller.round_began.connect(func(id: StringName, level: int) -> void:
		_round_start = _frame
		_acted = -1
		_steps = 0
		_log("start", {"game": String(id), "level": level}))
	_controller.round.resolved.connect(func(id: int, success: bool, reason: StringName) -> void:
		_log("end", {"round": id, "success": success, "reason": String(reason)})
		if not success:
			_end_frame = _frame + 150)
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	layer.add_child(_ring)
	_ring.draw.connect(_draw_ring)
	process_priority = -10
	_started = true


func _log(kind: String, data: Dictionary) -> void:
	data.merge({"kind": kind, "frame": _frame, "score": _controller.scoring.score})
	_events.append(data)


func _process(_delta: float) -> void:
	if not _started:
		return
	_frame += 1
	AppState.foreground = true
	_ring.queue_redraw()
	if _frame == _end_frame or _frame > FPS * 150:
		FileAccess.open(_file, FileAccess.WRITE).store_string(JSON.stringify({"offset": Engine.get_frames_drawn() - _frame, "events": _events}))
		get_tree().quit()
		return
	if not is_instance_valid(_controller):
		return
	_controller.set_foreground(true)
	if _controller.session.phase == GameState.Phase.PLAYING and _round_start >= 0:
		_play(_controller.round.mini_game, _controller.session.round_id >= _rounds)


func _play(game: BaseMiniGame, lose: bool) -> void:
	var elapsed: float = float(_frame - _round_start) / FPS / (game.context.duration_ms / 1000.0)
	if game is PerfectTiming:
		var zone: Vector2 = game.zone
		if _steps == 0 and not lose and absf(game.progress_at(game.context.active_elapsed_usec()) - (zone.x + zone.y) * 0.5) < (zone.y - zone.x) * 0.3:
			_touch(game, game.play_area().get_center() + Vector2(0, game.size.y * 0.18))
		return
	if lose and not game is ChoiceGrid:
		return
	if game is MemorySequence and not lose:
		if _steps < game.required.size() and elapsed >= 0.2 + 0.13 * _steps:
			_touch(game, game.cells[game.expected_taps()[_steps]].get_center())
		return
	if elapsed < 0.62 + 0.14 * _steps:
		return
	if game is FindPair:
		var marks: Array[int] = game.marks
		var pair: Array = range(4).filter(func(index: int) -> bool: return (marks.count(marks[index]) == 2) != lose)
		if _steps < 2 and _steps < pair.size():
			_touch(game, game.cells[pair[_steps]].get_center())
	elif game is ChoiceGrid:
		if _steps == 0:
			var index: int = (game.correct_index + 1) % game.cells.size() if lose else game.correct_index
			_touch(game, game.cells[index].get_center())
	elif game is MovingTarget:
		if _steps == 0:
			_touch(game, game.center_at(game.context.active_elapsed_usec()))
	elif game is FlashTarget:
		if _steps == 0:
			_touch(game, game.target_center())
	elif game is DodgeObstacle:
		var origin := Vector2(game._lane_x(game.player_lane), game.size.y * 0.8)
		var side: int = -1 if game.is_safe(game.player_lane - 1) else 1
		if _steps == 0:
			_touch(game, origin)
		elif _steps == 1:
			_steps = 2
			var motion := InputEventMouseMotion.new()
			motion.position = game.get_global_transform_with_canvas() * (origin + Vector2(side * game.size.x * 0.3, 0))
			_press = motion.position
			_tap_frame = _frame
			_screen.call("_submit_game_input", motion)
	elif _steps == 0: # tap_target
		var target: Control = game.get("_target")
		_touch(target, target.size * 0.5)


func _touch(surface: Control, local: Vector2) -> void:
	_steps += 1
	_press = surface.get_global_transform_with_canvas() * local
	_tap_frame = _frame
	for pressed: bool in [true, false]:
		if not pressed and _controller.round.mini_game is DodgeObstacle:
			return
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = _press
		event.pressed = pressed
		_screen.call("_submit_game_input", event)


func _draw_ring() -> void:
	var age: float = float(_frame - _tap_frame) / (FPS * 0.35)
	if age < 0.0 or age >= 1.0:
		return
	_ring.draw_circle(_press, 46.0, Color(1, 1, 1, 0.75 * (1.0 - age)), true, -1.0, true)
	_ring.draw_arc(_press, 50.0 + 80.0 * age, 0.0, TAU, 64, Color(1, 1, 1, 0.9 * (1.0 - age)), 8.0, true)
