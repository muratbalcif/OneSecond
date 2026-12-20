extends Node

## Plays one short on the phone clock with the same pointer events a finger sends.

signal finished

const HOLD_USEC: int = 3_500_000
const RESULT_USEC: int = 3_000_000
const MAX_USEC: int = 58_000_000
## A classic run is lost on purpose after this, so the result page still fits in the clip.
const LAST_ROUND_USEC: int = 43_000_000
## Every game is open from the fifth round on; a normal run needs fifty points for that.
const LEVELS: Array[int] = [0, 1, 2, 3, 4, 8, 12, 16, 20, 24]
## Only screens without other players' names: the videos are public.
const TOUR: PackedStringArray = ["res://scenes/main_menu.tscn", "res://scenes/mode_selection.tscn",
	"res://scenes/ai_battle.tscn", "res://scenes/game_library.tscn", "res://scenes/progression.tscn",
	"res://scenes/cosmetic_shop.tscn"]

var plan: Dictionary
## Classic: rounds cleared. Duel: correct rounds.
var score: int
var mistakes: int
## The round the classic run gave away; 0 while it still tries to win.
var lost_round: int
var _screen: Node
var _template: String
var _started_usec: int
var _shot: int
var _shot_usec: int
var _round_id: int = -1
var _steps: int
## Active time of the first touch, and between touches.
var _first_usec: int
var _gap_usec: int
var _pressed_usec: int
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
		_round(controller.session, controller.round, controller.session.round_id >= int(plan.rounds) \
			or Time.get_ticks_usec() - _started_usec >= LAST_ROUND_USEC)


func _open_duel() -> void:
	var ticket: RankedTicket = RankedTicket.local_ai(str(plan.seed), "normal", "", MatchRules.make("easy", 2000))
	var screen: Node = (load("res://scenes/ranked.tscn") as PackedScene).instantiate()
	screen.ticket = ticket
	screen._round.resolved.connect(func(_id: int, success: bool, _reason: StringName) -> void: score += int(success))
	_show(screen)


func _open_classic() -> void:
	var screen: Node = (load("res://scenes/gameplay.tscn") as PackedScene).instantiate()
	var rules: GameRules = (screen.get("rules") as GameRules).duplicate() as GameRules
	for game: MiniGameDefinition in rules.registry.definitions:
		SaveService.store.mark_tutorial_seen(game.id)
	rules.difficulty = DifficultyManager.new()
	rules.difficulty.score_thresholds = LEVELS
	screen.set("rules", rules)
	screen.set("run_configuration", RunConfiguration.new(int(plan.duration_ms), true, false, true, &"classic", &"", 0, int(plan.classic_seed)))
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
		_begin(round.mini_game)
		# A duel without a single slip looks staged and always ends 10/10.
		_slip = _template == "duel" and round.mini_game is ChoiceGrid and _rng.randf() < 0.2
		mistakes += int(_slip)
		lose = lose or _slip
	if lose and _template == "classic" and lost_round == 0:
		lost_round = _round_id
	_act(round.mini_game, lose)


func _begin(game: BaseMiniGame) -> void:
	var limit: int = game.context.duration_ms * 1000
	var touches: int = _touches(game)
	_steps = 0
	_first_usec = _rng.randi_range(420_000, 620_000) if limit <= 1_000_000 else _rng.randi_range(600_000, 1_000_000)
	if game is GravitySwitch or game is HoldRelease: # both need an early touch at one second
		_first_usec = 220_000
	elif touches > 1:
		_first_usec = mini(_first_usec, int(limit * 0.35))
	_gap_usec = mini(280_000, int(limit * 0.85 - _first_usec) / touches)


func _touches(game: BaseMiniGame) -> int:
	if game is MemorySequence or game is MultiSelect:
		return game.required.size()
	if game is SequenceTap:
		return game.order.size()
	if game is AdvancedMotion:
		return maxi(1, game.roles.count(AdvancedMotion.Role.NUMBERED))
	if game is CoordinationRound:
		return (game.data.get("steps", game.data.get("path", [0])) as Array).size()
	return 2 if game is FindPair or game is DoubleTap else 1


## `lose`: pick a wrong answer, or let the time run out where there is nothing to pick.
func _act(game: BaseMiniGame, lose: bool) -> void:
	var now: int = game.context.active_elapsed_usec()
	if game is PerfectTiming:
		var zone: Vector2 = game.zone
		if _steps == 0 and not lose and absf(game.progress_at(now) - (zone.x + zone.y) * 0.5) < (zone.y - zone.x) * 0.3:
			_tap(game, game.play_area().get_center() + Vector2(0, game.size.y * 0.18))
		return
	if game is AdvancedMotion or game is CoordinationRound:
		if not lose:
			_act_timed(game, now)
		return
	if game is HoldRelease:
		if _steps == 0 and not lose and now >= _first_usec:
			_pressed_usec = now
			_pointer(game, game.target_center(), true)
			_steps = 1
		elif _steps == 1 and now - _pressed_usec >= (game.window_usec.x + game.window_usec.y) / 2:
			_pointer(game, game.target_center(), false)
			_steps = 2
		return
	if now < _first_usec + _gap_usec * _steps or _steps >= _touches(game):
		return
	if game is DontTap or game is WordColorMatch:
		if (game is WordColorMatch and game.matching) != lose:
			_tap(game, game.size * Vector2(0.5, 0.57))
	elif game is GravitySwitch:
		if (game.initial_side != game.safe_side) != lose:
			_tap(game, game.play_area().get_center())
	elif game is FindPair:
		var marks: Array[int] = game.marks
		var picks: Array = range(4).filter(func(index: int) -> bool: return (marks.count(marks[index]) == 2) != lose)
		if _steps < picks.size():
			_tap(game, game.cells[picks[_steps]].get_center())
	elif lose and (not game is ChoiceGrid or game is MemorySequence or game is MultiSelect or game is SequenceTap):
		return
	elif game is MemorySequence:
		_tap(game, game.cells[game.expected_taps()[_steps]].get_center())
	elif game is MultiSelect:
		_tap(game, game.cells[game.required[_steps]].get_center())
	elif game is SequenceTap:
		_tap(game, game.cells[game.order.find(_steps)].get_center())
	elif game is ChoiceGrid:
		_tap(game, game.cells[(game.correct_index + (1 if lose else 0)) % game.cells.size()].get_center())
	elif game is DodgeObstacle:
		var lane := Vector2(game._lane_x(game.player_lane), game.size.y * 0.8)
		_drag(game, lane, lane + Vector2((-1 if game.is_safe(game.player_lane - 1) else 1) * game.size.x * 0.3, 0))
	elif game is SwipeDirection:
		_swipe(game, -game.shown_direction if game.reverse else game.shown_direction)
	elif game is SwipeRule:
		_swipe(game, game.expected)
	elif game is DragToTarget:
		_drag(game, game.object_center(), game.destination_center(true))
	elif game is MultiTouchChallenge:
		for finger: int in 2:
			var touch := InputEventScreenTouch.new()
			touch.index = finger
			touch.pressed = true
			_send(game, game.target_rect(finger).get_center(), touch)
		_steps += 1
	elif game is EscapeGap:
		_tap(game, game.lane_rect(game.safe_lane).get_center())
	elif game is DoubleTap:
		_tap(game, game.target_rect().get_center())
	elif game is MovingTarget:
		_tap(game, game.center_at(now))
	elif game is FlashTarget:
		_tap(game, game.target_center())
	elif game.competitive(): # catalog tap_target places its circle on a 0-1000 board
		var board: Rect2 = game.board()
		_tap(game, board.position + board.size * Vector2(int(game.context.challenge["x"]), int(game.context.challenge["y"])) / 1000.0)
	else:
		var target: Control = game.get("_target")
		_tap(target, target.size * 0.5)


## Games where the right moment or place keeps changing.
func _act_timed(game: BaseMiniGame, now: int) -> void:
	var due: bool = now >= _first_usec + _gap_usec * _steps
	match game.context.definition.id:
		&"fake_target":
			if due and _steps == 0:
				_tap(game, game.center_at(game.roles.find(AdvancedMotion.Role.REAL), now))
		&"target_sequence":
			if due and _steps < _touches(game):
				_tap(game, game.center_at(game.numbers.find(_steps + 1), now))
		&"dual_focus":
			for index: int in game.roles.size():
				# 0.2 s after a light comes on, like an eye that has to see it first.
				if index not in game.cleared and game.light_at_ms[index] >= 0 and now >= game.light_at_ms[index] * 1000 + 200_000:
					_tap(game, game.center_at(index, now))
					return
		&"precision_stop":
			if _steps == 0 and absf(angle_difference(game.needle_angle(now), game.zone_center)) < game.zone_half * 0.5:
				_tap(game, game.play_area().get_center())
		&"multi_tracker":
			var tracked: Array = game.data["tracked"]
			if _steps < tracked.size() and now >= game.shuffle_ms() * 1000 + 200_000 * (_steps + 1):
				_tap(game, game.disc_center(tracked[_steps], now))
		&"rhythm_tap":
			var beats: Array = game.data["beats"]
			if _steps < beats.size() and now >= beats[_steps] * 1000:
				_tap(game, game.play_area().get_center())
		&"swipe_combo":
			if due and _steps < _touches(game):
				_swipe(game, CoordinationRound.DIRECTIONS[game.data["steps"][_steps]])
		&"trace_path":
			if due and _steps < _touches(game):
				var node: Vector2 = game.node_center(game.data["path"][_steps])
				if _steps == 0:
					_pointer(game, node, true)
				else:
					_send(game, node, InputEventMouseMotion.new())
				_steps += 1


func _tap(surface: Control, at: Vector2) -> void:
	_pointer(surface, at, true)
	_pointer(surface, at, false)
	_steps += 1


func _swipe(surface: Control, direction: Vector2i) -> void:
	_drag(surface, surface.size * 0.5, surface.size * 0.5 + Vector2(direction) * minf(surface.size.x, surface.size.y) * 0.35)


func _drag(surface: Control, from: Vector2, to: Vector2) -> void:
	_pointer(surface, from, true)
	_pointer(surface, to, false)
	_steps += 1


func _pointer(surface: Control, local: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	_send(surface, local, event)


func _send(surface: Control, local: Vector2, event: InputEvent) -> void:
	# A press can settle the round and free the game before the release is sent.
	if not is_instance_valid(_screen) or not is_instance_valid(surface):
		return
	event.position = surface.get_global_transform_with_canvas() * local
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
