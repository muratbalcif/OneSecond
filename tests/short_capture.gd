extends Node

## Vertical footage for one daily Short. Classic stays in promo_capture.gd.
## godot --path . --fixed-fps 60 --write-movie <clip.avi> res://tests/short_capture.tscn -- <events.json> <duel|tour> <tr|en> <seed>
## duel seed is 32 hex. The movie clock follows frames, because the writer is slower than real time.

const FPS: int = 60
const HOLD_FRAMES: int = 210
const RESULT_FRAMES: int = 150
const MAX_FRAMES: int = FPS * 58
const TOUR: Array[String] = [
	"res://scenes/main_menu.tscn",
	"res://scenes/mode_selection.tscn",
	"res://scenes/competition.tscn",
	"res://scenes/ai_battle.tscn",
	"res://scenes/ranked_dashboard.tscn",
	"res://scenes/duels_dashboard.tscn",
	"res://scenes/progression.tscn",
	"res://scenes/game_library.tscn",
	"res://scenes/cosmetic_shop.tscn",
]

var _frame: int
var _started: bool
var _template: String
var _file: String
var _screen: Node
var _shot: int
var _shot_frame: int
var _playing_round: int = -1
var _playing_since: int = -1
var _acted: int = -1
var _result_frame: int = -1


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 4 or args[1] not in ["duel", "tour"]:
		push_error("usage: short_capture <events.json> <duel|tour> <tr|en> <seed>")
		get_tree().quit(1)
		return
	_file = args[0]
	_template = args[1]
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	TranslationServer.set_locale(args[2])
	SaveService.store.language = args[2]
	await get_tree().process_frame
	reparent(get_tree().root)
	if _template == "duel" and not _open_duel(args[3]):
		return
	_started = true
	process_priority = -100


func _open_duel(seed: String) -> bool:
	var ticket: RankedTicket = RankedTicket.local_ai(seed, "normal", "", MatchRules.make("easy", 2000))
	if ticket == null:
		push_error("duel seed must be 32 hex characters")
		get_tree().quit(1)
		return false
	_screen = (load("res://scenes/ranked.tscn") as PackedScene).instantiate()
	var clock := Callable(self, "_now")
	_screen._phase._clock = clock
	_screen._round.timer._clock = clock
	_screen.ticket = ticket
	get_tree().root.add_child(_screen)
	get_tree().current_scene = _screen
	# Movie Writer runs in a window that loses focus; a pause would freeze the match.
	AppState.foreground = true
	if AppState.foreground_changed.is_connected(_screen._foreground):
		AppState.foreground_changed.disconnect(_screen._foreground)
	return true


func _now() -> int:
	return roundi(_frame * 1000000.0 / FPS)


func _process(_delta: float) -> void:
	if not _started:
		return
	_frame += 1
	AppState.foreground = true
	if _frame >= MAX_FRAMES:
		_finish()
		return
	if _template == "tour":
		_tour()
	else:
		_duel()


func _tour() -> void:
	if _shot >= TOUR.size():
		_finish()
		return
	if _screen == null:
		_screen = (load(TOUR[_shot]) as PackedScene).instantiate()
		if TOUR[_shot] == "res://scenes/cosmetic_shop.tscn":
			_screen.set("page", &"customization")
		get_tree().root.add_child(_screen)
		get_tree().current_scene = _screen
		_shot_frame = _frame
		return
	if _frame - _shot_frame < HOLD_FRAMES:
		return
	_screen.queue_free()
	_screen = null
	_shot += 1


func _duel() -> void:
	if _result_frame >= 0:
		if _frame - _result_frame >= RESULT_FRAMES:
			_finish()
		return
	if not is_instance_valid(_screen):
		_result_frame = _frame
		return
	var session: GameSession = _screen._session
	if session != null and session.phase == GameState.Phase.PAUSED:
		_screen._toggle_pause()
		return
	if session == null or session.phase != GameState.Phase.PLAYING:
		_playing_since = -1
		return
	if _playing_round != session.round_id:
		_playing_round = session.round_id
		_playing_since = _frame
	var game: BaseMiniGame = _screen._round.mini_game
	if game == null or _acted == session.round_id:
		return
	if _frame - _playing_since < roundi(game.context.duration_ms / 1000.0 * FPS * 0.35):
		return
	_acted = session.round_id
	_play(game)


func _play(game: BaseMiniGame) -> void:
	if game is DontTap:
		return
	if game is SwipeDirection:
		var expected: Vector2i = -game.shown_direction if game.reverse else game.shown_direction
		var origin := game.size * 0.5
		_pointer(game, origin, true)
		_pointer(game, origin + Vector2(expected) * minf(game.size.x, game.size.y) * 0.45, false)
	elif game is ChoiceGrid and game.correct_index >= 0 and game.correct_index < game.cells.size():
		_pointer(game, game.cells[game.correct_index].get_center(), true)
		_pointer(game, game.cells[game.correct_index].get_center(), false)
	else:
		var target: Variant = game.get("_target")
		if target is Control:
			_pointer(target, (target as Control).size * 0.5, true)
			_pointer(target, (target as Control).size * 0.5, false)


func _pointer(surface: Control, local: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = surface.get_global_transform_with_canvas() * local
	event.pressed = pressed
	_screen._input(event)


func _finish() -> void:
	var payload := {"template": _template, "frames": _frame}
	FileAccess.open(_file, FileAccess.WRITE).store_string(JSON.stringify(payload))
	get_tree().quit()
