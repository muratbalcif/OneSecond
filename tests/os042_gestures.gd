extends RefCounted

var _host: Control
var _round: RoundController
var _now_usec: int = 0
var _round_id: int = 0
var _outcomes: Array[Array] = []


func run(runner: Node, check: Callable, registry: MiniGameRegistry) -> void:
	var hold: MiniGameDefinition
	var drag: MiniGameDefinition
	for definition: MiniGameDefinition in registry.definitions:
		match definition.id:
			&"hold_release": hold = definition
			&"drag_to_target": drag = definition
	if hold == null or drag == null:
		check.call(false, "hold and drag definitions registered")
		return
	_host = Control.new()
	_host.size = Vector2(936, 1320)
	runner.add_child(_host)
	_round = RoundController.new(RoundTimer.new(_now))
	_round.resolved.connect(_resolved)
	_check_generation(hold, drag, check)
	_test_hold(hold, check)
	_test_drag(drag, check)
	var last: BaseMiniGame = _round.mini_game
	_round.dispose()
	await runner.get_tree().process_frame
	check.call(not is_instance_valid(last), "gesture round disposes its active scene")
	_host.queue_free()


func _check_generation(hold: MiniGameDefinition, drag: MiniGameDefinition, check: Callable) -> void:
	var valid_hold: bool = true
	var valid_drag: bool = true
	var hold_windows: Dictionary = {}
	var drag_poses: Dictionary = {}
	for seed_value: int in range(1000):
		var level: int = 3 + seed_value % 3
		var first_hold := _build(hold, seed_value, level) as HoldRelease
		var second_hold := _build(hold, seed_value, level) as HoldRelease
		var window: Vector2i = first_hold.window_usec
		valid_hold = valid_hold and window == second_hold.window_usec and window.x > 0 \
			and window.y < 760000 and window.y - window.x >= 180000
		hold_windows[window] = true
		first_hold.free()
		second_hold.free()

		var first_drag := _build(drag, seed_value, level) as DragToTarget
		var second_drag := _build(drag, seed_value, level) as DragToTarget
		var start: Vector2 = first_drag.object_center()
		var correct: Vector2 = first_drag.destination_center(true)
		var wrong: Vector2 = first_drag.destination_center(false)
		var area := Rect2(Vector2.ZERO, first_drag.size)
		valid_drag = valid_drag and start == second_drag.object_center() \
			and correct == second_drag.destination_center(true) \
			and area.grow(-first_drag.object_radius()).has_point(start) \
			and area.grow(-first_drag.drop_radius()).has_point(correct) \
			and area.grow(-first_drag.drop_radius()).has_point(wrong) \
			and correct.distance_to(wrong) > first_drag.drop_radius() * 2.0 \
			and start.distance_to(correct) < first_drag.size.x * 0.78 \
			and start.distance_to(correct) > first_drag.drop_radius() \
			and start.distance_to(wrong) > first_drag.drop_radius()
		drag_poses[correct] = true
		first_drag.free()
		second_drag.free()
	check.call(valid_hold and hold_windows.size() > 1, "hold timing windows are deterministic and reachable across 1000 seeds")
	check.call(valid_drag and drag_poses.size() > 1, "drag sites are deterministic, distinct and reachable across 1000 seeds")


func _test_hold(definition: MiniGameDefinition, check: Callable) -> void:
	var game := _prepare(definition) as HoldRelease
	var point: Vector2 = game.target_center()
	_round.submit_input(_touch(game, point, false))
	_round.submit_input(_touch(game, point, true))
	_round.start()
	_round.submit_input(_touch(game, point, false))
	check.call(_outcomes.is_empty(), "hold ignores a release belonging to the countdown")
	_round.submit_input(_touch(game, point, true))
	_now_usec += game.window_usec.x
	_round.submit_input(_touch(game, point, false, 9))
	var emulated := InputEventMouseButton.new()
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	emulated.button_index = MOUSE_BUTTON_LEFT
	emulated.position = game.get_global_transform_with_canvas() * point
	_round.submit_input(emulated)
	check.call(_outcomes.is_empty(), "hold ignores unrelated and emulated releases")
	_round.submit_input(_touch(game, point, false))
	_round.submit_input(_touch(game, point, false))
	check.call(_outcomes == [[_round_id, true, &""]], "hold succeeds exactly once at the opening edge")

	game = _prepare(definition) as HoldRelease
	point = game.target_center()
	_round.start()
	_round.submit_input(_touch(game, point, true))
	_now_usec += game.window_usec.x - 1
	_round.submit_input(_touch(game, point, false))
	check.call(_outcomes == [[_round_id, false, &"ROUND_EARLY_RELEASE"]], "hold rejects an early release")

	game = _prepare(definition) as HoldRelease
	point = game.target_center()
	_round.start()
	_round.submit_input(_touch(game, point, true))
	_now_usec += game.window_usec.y + 1
	_round.submit_input(_touch(game, point, false))
	check.call(_outcomes == [[_round_id, false, &"ROUND_LATE_RELEASE"]], "hold rejects a late release")

	game = _prepare(definition) as HoldRelease
	point = game.target_center()
	_round.start()
	_round.submit_input(_touch(game, point, true))
	_now_usec += 40000
	_round.pause()
	_now_usec += 9000000
	_round.resume()
	_round.submit_input(_touch(game, point, false))
	check.call(_outcomes.is_empty(), "hold suspension discards the incomplete contact")
	_round.submit_input(_touch(game, point, true))
	_now_usec += game.window_usec.y
	_round.submit_input(_touch(game, point, false))
	check.call(_outcomes == [[_round_id, true, &""]], "a fresh hold succeeds at the inclusive upper edge after resume")

	game = _prepare(definition) as HoldRelease
	point = game.target_center()
	_round.start()
	_round.submit_input(_touch(game, point, true))
	_now_usec += game.window_usec.x
	_round.submit_input(_touch(game, Vector2(-20, -20), false))
	check.call(_outcomes.is_empty(), "release over navigation cannot finish a hold")

	game = _prepare(definition) as HoldRelease
	point = game.target_center()
	_round.start()
	_now_usec += 1000000 - game.window_usec.x
	_round.submit_input(_touch(game, point, true))
	_now_usec += game.window_usec.x
	_round.submit_input(_touch(game, point, false))
	check.call(_outcomes == [[_round_id, false, &"ROUND_TIMEOUT"]], "hold release on the round deadline cannot succeed")


func _test_drag(definition: MiniGameDefinition, check: Callable) -> void:
	var game := _prepare(definition) as DragToTarget
	_round.start()
	var start: Vector2 = game.object_center()
	var target: Vector2 = game.destination_center(true)
	var offset := Vector2(24, -14)
	_round.submit_input(_touch(game, start + offset, true))
	_round.submit_input(_move(game, target + offset, 7))
	_round.submit_input(_touch(game, target + offset, false, 7))
	check.call(game.object_center().is_equal_approx(start) and _outcomes.is_empty(), "drag rejects other pointers")
	_round.submit_input(_move(game, target + offset))
	check.call(game.object_center().is_equal_approx(target), "drag preserves the contact offset")
	_round.submit_input(_touch(game, target + offset, false))
	check.call(_outcomes == [[_round_id, true, &""]], "drag succeeds on a correct release")

	game = _prepare(definition) as DragToTarget
	_round.start()
	start = game.object_center()
	_round.submit_input(_touch(game, start, true))
	_round.submit_input(_touch(game, game.destination_center(false), false))
	check.call(_outcomes == [[_round_id, false, &"ROUND_WRONG_DROP"]], "drag rejects the incorrect destination")

	game = _prepare(definition) as DragToTarget
	_round.start()
	start = game.object_center()
	_round.submit_input(_touch(game, start, true))
	_round.submit_input(_move(game, Vector2(-200, 2000)))
	var inside := Rect2(Vector2.ZERO, game.size).grow(-game.object_radius() + 0.1)
	check.call(inside.has_point(game.object_center()), "drag clamps the full object inside the playfield")
	_now_usec += 50000
	_round.submit_input(_touch(game, Vector2(-200, 2000), false))
	check.call(game.object_center().is_equal_approx(start) and _outcomes.is_empty()
		and _round.timer.remaining_ms() == 950, "an empty drop returns to start and costs active time")
	_round.submit_input(_touch(game, start, true))
	_round.submit_input(_move(game, game.destination_center(true)))
	_round.pause()
	_now_usec += 5000000
	_round.resume()
	_round.submit_input(_touch(game, game.destination_center(true), false))
	check.call(game.object_center().is_equal_approx(start) and _outcomes.is_empty(), "drag suspension clears the old pointer and position")
	_round.submit_input(_mouse(game, start, true))
	_round.submit_input(_mouse(game, game.destination_center(true), false))
	check.call(_outcomes == [[_round_id, true, &""]], "drag supports a physical desktop mouse")


func _build(definition: MiniGameDefinition, seed_value: int, level: int) -> BaseMiniGame:
	var game := definition.scene.instantiate() as BaseMiniGame
	game.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	game.size = _host.size
	game.configure(MiniGameContext.new(definition, 1, level, seed_value))
	game.prepare()
	return game


func _prepare(definition: MiniGameDefinition) -> BaseMiniGame:
	_round.dispose()
	_outcomes.clear()
	_round_id += 1
	_round.prepare(MiniGameContext.new(definition, _round_id, 3, 42), _host)
	return _round.mini_game


func _touch(game: Control, point: Vector2, pressed: bool, index: int = 2) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.position = game.get_global_transform_with_canvas() * point
	event.pressed = pressed
	event.index = index
	return event


func _move(game: Control, point: Vector2, index: int = 2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.position = game.get_global_transform_with_canvas() * point
	event.index = index
	return event


func _mouse(game: Control, point: Vector2, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.position = game.get_global_transform_with_canvas() * point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	return event


func _now() -> int:
	return _now_usec


func _resolved(id: int, success: bool, reason: StringName) -> void:
	_outcomes.append([id, success, reason])
