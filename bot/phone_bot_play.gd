extends Node

## Plays one short on the phone clock with the same pointer events a finger sends.

signal finished

const HOLD_USEC: int = 3_500_000
const RESULT_USEC: int = 3_000_000
const MAX_USEC: int = 58_000_000
## Only screens without other players' names: the videos are public.
const TOUR: PackedStringArray = ["res://scenes/main_menu.tscn", "res://scenes/mode_selection.tscn",
	"res://scenes/ai_battle.tscn", "res://scenes/game_library.tscn", "res://scenes/progression.tscn",
	"res://scenes/cosmetic_shop.tscn"]

var plan: Dictionary
## Classic: rounds cleared. Duel: correct rounds.
var score: int
var mistakes: int
var _screen: Node
var _template: String
var _started_usec: int
var _shot: int
var _shot_usec: int
var _round_id: int = -1
var _steps: int
var _delay: float
var _slip: bool
var _result_usec: int = -1
var _rng := RandomNumberGenerator.new()
var _ring := Node2D.new()
var _ring_point: Vector2
var _ring_usec: int = -1_000_000


func start(item: Dictionary) -> void:
	plan = item
	_template = str(item.template)
	_rng.seed = int(item.classic_seed)
	_started_usec = Time.get_ticks_usec()
	TranslationServer.set_locale(str(item.locale))
	SaveService.store.language = str(item.locale)
	# No finger hovers over the screen, yet Godot shows the tooltip of whatever lies at its last pointer position.
	get_tree().node_added.connect(_without_tooltip)
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	layer.add_child(_ring)
	_ring.draw.connect(_draw_ring)
	if _template == "duel":
		_open_duel()
	elif _template == "classic":
		_open_classic()


func _without_tooltip(node: Node) -> void:
	if node is Control:
		node.set_deferred("tooltip_text", "")


func _process(_delta: float) -> void:
	_ring.queue_redraw()
	if Time.get_ticks_usec() - _started_usec >= MAX_USEC:
		_finish()
	elif _template == "tour":
		_tour()
	elif not is_instance_valid(_screen):
		# The result page has replaced the game screen; keep it in the picture for a moment.
		if _result_usec < 0:
			_result_usec = Time.get_ticks_usec()
		elif Time.get_ticks_usec() - _result_usec >= RESULT_USEC:
			_finish()
	elif _template == "duel":
		_round(_screen._session, _screen._round, _slip)
	else:
		var controller: GameController = _screen.get("controller")
		score = controller.scoring.score
		_round(controller.session, controller.round, controller.session.round_id >= int(plan.rounds))


func _open_duel() -> void:
	var ticket: RankedTicket = RankedTicket.local_ai(str(plan.seed), "normal", "", MatchRules.make("easy", 2000))
	var screen: Node = (load("res://scenes/ranked.tscn") as PackedScene).instantiate()
	screen.ticket = ticket
	screen._round.resolved.connect(func(_id: int, success: bool, _reason: StringName) -> void: score += int(success))
	_show(screen)


func _open_classic() -> void:
	for id: StringName in GameCatalog.OS45_GAMES:
		SaveService.store.mark_tutorial_seen(id)
	var screen: Node = (load("res://scenes/gameplay.tscn") as PackedScene).instantiate()
	var rules: GameRules = (screen.get("rules") as GameRules).duplicate() as GameRules
	var registry := MiniGameRegistry.new()
	var wanted: PackedStringArray = str(plan.games).split(",")
	registry.definitions = rules.registry.definitions.filter(func(game: MiniGameDefinition) -> bool: return String(game.id) in wanted)
	rules.registry = registry
	screen.set("rules", rules)
	screen.set("run_configuration", RunConfiguration.new(1000, false, false, false, &"classic", &"", 0, int(plan.classic_seed)))
	_show(screen)


## The game's own router replaces current_scene at the end of a run, so the played screen has to be it.
func _show(screen: Node) -> void:
	_screen = screen
	get_tree().root.add_child(screen)
	get_tree().current_scene = screen


func _tour() -> void:
	if is_instance_valid(_screen):
		if Time.get_ticks_usec() - _shot_usec < HOLD_USEC:
			return
		_screen.queue_free()
		_screen = null
		_shot += 1
	if _shot >= TOUR.size():
		_finish()
		return
	var screen: Node = (load(TOUR[_shot]) as PackedScene).instantiate()
	if TOUR[_shot].ends_with("cosmetic_shop.tscn"):
		screen.set("page", &"customization")
	_shot_usec = Time.get_ticks_usec()
	_show(screen)


func _round(session: GameSession, round: RoundController, lose: bool) -> void:
	if session == null or session.phase != GameState.Phase.PLAYING or not is_instance_valid(round.mini_game):
		return
	if _round_id != session.round_id:
		_round_id = session.round_id
		_steps = 0
		_delay = _rng.randf_range(0.42, 0.62)
		# A duel without a single slip looks staged and always ends 10/10.
		_slip = _template == "duel" and round.mini_game is ChoiceGrid and _rng.randf() < 0.2
		mistakes += int(_slip)
		lose = lose or _slip
	_act(round.mini_game, lose)


## `lose`: pick a wrong answer, or let the time run out where there is nothing to pick.
func _act(game: BaseMiniGame, lose: bool) -> void:
	var active: int = game.context.active_elapsed_usec()
	var elapsed: float = active / 1000.0 / game.context.duration_ms
	if game is PerfectTiming:
		var zone: Vector2 = game.zone
		if _steps == 0 and not lose and absf(game.progress_at(active) - (zone.x + zone.y) * 0.5) < (zone.y - zone.x) * 0.3:
			_tap(game, game.play_area().get_center() + Vector2(0, game.size.y * 0.18))
		return
	if game is DontTap or (lose and not game is ChoiceGrid) or elapsed < _delay + 0.14 * _steps:
		return
	if game is FindPair:
		var marks: Array[int] = game.marks
		var picks: Array = range(4).filter(func(index: int) -> bool: return (marks.count(marks[index]) == 2) != lose)
		if _steps < mini(2, picks.size()):
			_tap(game, game.cells[picks[_steps]].get_center())
	elif game is DodgeObstacle:
		if _steps == 0:
			var lane := Vector2(game._lane_x(game.player_lane), game.size.y * 0.8)
			_drag(game, lane, lane + Vector2((-1 if game.is_safe(game.player_lane - 1) else 1) * game.size.x * 0.3, 0))
	elif _steps > 0:
		return
	elif game is ChoiceGrid:
		_tap(game, game.cells[(game.correct_index + (1 if lose else 0)) % game.cells.size()].get_center())
	elif game is SwipeDirection:
		var direction: Vector2i = -game.shown_direction if game.reverse else game.shown_direction
		_drag(game, game.size * 0.5, game.size * 0.5 + Vector2(direction) * minf(game.size.x, game.size.y) * 0.35)
	elif game is MovingTarget:
		_tap(game, game.center_at(active))
	elif game is FlashTarget:
		_tap(game, game.target_center())
	elif game.competitive(): # catalog tap_target places its circle on a 0-1000 board
		var board: Rect2 = game.board()
		_tap(game, board.position + board.size * Vector2(int(game.context.challenge["x"]), int(game.context.challenge["y"])) / 1000.0)
	else:
		var target: Control = game.get("_target")
		_tap(target, target.size * 0.5)


func _tap(surface: Control, at: Vector2) -> void:
	_pointer(surface, at, true)
	_pointer(surface, at, false)
	_steps += 1


func _drag(surface: Control, from: Vector2, to: Vector2) -> void:
	_pointer(surface, from, true)
	_pointer(surface, to, false)
	_steps += 1


func _pointer(surface: Control, local: Vector2, pressed: bool) -> void:
	# A press can settle the round and free the game before the release is sent.
	if not is_instance_valid(_screen) or not is_instance_valid(surface):
		return
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = surface.get_global_transform_with_canvas() * local
	event.pressed = pressed
	_ring_point = event.position
	_ring_usec = Time.get_ticks_usec()
	if _template == "duel":
		_screen._input(event)
	else:
		_screen.call("_submit_game_input", event)


func _draw_ring() -> void:
	var age: float = (Time.get_ticks_usec() - _ring_usec) / 350000.0
	if age < 1.0:
		_ring.draw_circle(_ring_point, 46.0, Color(1, 1, 1, 0.75 * (1.0 - age)), true, -1.0, true)
		_ring.draw_arc(_ring_point, 50.0 + 80.0 * age, 0.0, TAU, 64, Color(1, 1, 1, 0.9 * (1.0 - age)), 8.0, true)


func _finish() -> void:
	set_process(false)
	finished.emit()
