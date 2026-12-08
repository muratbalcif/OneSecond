extends RefCounted

var _clock_usec: int
var _outcomes: Array[Array] = []


func run(runner: Node, check: Callable, registry: MiniGameRegistry) -> void:
	var host := Control.new()
	host.size = Vector2(936, 1200)
	runner.add_child(host)
	_test_multitouch(check, registry, host)
	await _stress(runner, check, registry, host)
	host.queue_free()
	await runner.get_tree().process_frame


func _test_multitouch(check: Callable, registry: MiniGameRegistry, host: Control) -> void:
	var entry: MiniGameDefinition
	for definition: MiniGameDefinition in registry.definitions:
		if definition.id == &"multi_touch":
			entry = definition
			break
	var selector := MiniGameSelector.new(73)
	var assisted := MiniGameSelector.new(73)
	var unrestricted := MiniGameSelector.new(73)
	var selectable: bool = false
	var repeatable: bool = true
	var previous: StringName
	for index: int in range(160):
		var game: MiniGameDefinition = selector.pick(registry, 5, true)
		repeatable = repeatable and game.id != previous and game == unrestricted.pick(registry, 5, true) \
			and assisted.pick(registry, 5).id != &"multi_touch"
		selectable = selectable or game == entry
		previous = game.id
	check.call(entry != null and entry not in registry.eligible(5)
		and entry in registry.eligible(5, true) and repeatable and selectable,
		"multitouch is opt-in while eligible selection stays seeded and avoids repetitions")
	if entry == null:
		return
	var round := RoundController.new(RoundTimer.new(_now))
	round.resolved.connect(_resolved)
	if not round.prepare(MiniGameContext.new(entry, 1, 3, 91), host):
		check.call(false, "multitouch scene prepares")
		round.dispose()
		return
	var game := round.mini_game as MultiTouchChallenge
	var left: Vector2 = game.get_global_transform_with_canvas() * game.target_rect(0).get_center()
	var right: Vector2 = game.get_global_transform_with_canvas() * game.target_rect(1).get_center()
	round.submit_input(_touch(left, 0))
	round.start()
	round.submit_input(_touch(left, 0))
	var mouse := InputEventMouseButton.new()
	mouse.device = InputEvent.DEVICE_ID_EMULATION
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	mouse.position = right
	round.submit_input(mouse)
	round.submit_input(_touch(right, 0))
	check.call(_outcomes.is_empty() and game.tracker.touches.size() == 1,
		"multitouch rejects one index and emulated mouse as a second contact")
	var move := InputEventScreenDrag.new()
	move.index = 0
	move.position = right
	round.submit_input(move)
	round.submit_input(_touch(right, 1))
	check.call(_outcomes.is_empty() and game.tracker.touches.size() == 1,
		"multitouch requires overlapping presses on their original targets")
	round.pause()
	round.resume()
	round.submit_input(_touch(left, 0))
	check.call(_outcomes.is_empty() and game.tracker.touches.size() == 1,
		"suspension discards a held touch")
	round.submit_input(_touch(right, 1))
	round.submit_input(_touch(right, 2))
	check.call(_outcomes == [[1, true, &""]], "two distinct overlapping touches complete exactly once")
	round.dispose()

	_outcomes.clear()
	round.prepare(MiniGameContext.new(entry, 2, 3, 91), host)
	round.start()
	round.submit_input(_touch(left, 0))
	round.submit_input(_touch(left, 1))
	check.call(_outcomes == [[2, false, &"ROUND_WRONG_TOUCH"]], "two fingers on one target are rejected")
	round.dispose()

	if not OS.has_feature("mobile"):
		_outcomes.clear()
		round.prepare(MiniGameContext.new(entry, 3, 3, 91), host)
		round.start()
		round.submit_input(_touch(left, 0))
		round.submit_input(_key(KEY_L))
		check.call(_outcomes.is_empty(), "desktop adapter cannot combine a key and a physical touch")
		round.submit_input(_touch(left, 0, false))
		round.submit_input(_key(KEY_A))
		round.submit_input(_key(KEY_A, false))
		round.submit_input(_key(KEY_L))
		check.call(_outcomes.is_empty(), "desktop adapter requires an overlapping chord")
		round.submit_input(_key(KEY_A))
		check.call(_outcomes == [[3, true, &""]], "desktop adapter accepts the A+L chord")
		round.dispose()


func _stress(runner: Node, check: Callable, registry: MiniGameRegistry, host: Control) -> void:
	var refs: Array[WeakRef] = []
	var valid: bool = true
	var count: int = registry.definitions.size()
	var round := RoundController.new(RoundTimer.new(_now))
	for index: int in range(1200):
		var entry: MiniGameDefinition = registry.definitions[index % count]
		if not round.prepare(MiniGameContext.new(entry, index + 1, entry.minimum_difficulty, index, entry.minimum_duration_ms), host):
			valid = false
			round.dispose()
			continue
		var expected: BaseMiniGame.DeadlineOutcomePolicy = BaseMiniGame.DeadlineOutcomePolicy.FAILURE
		if entry.id == &"dont_tap" or (entry.id == &"word_color_match" and not round.mini_game.matching):
			expected = BaseMiniGame.DeadlineOutcomePolicy.SUCCESS_IF_UNTOUCHED
		valid = valid and round.mini_game.deadline_policy() == expected
		refs.append(weakref(round.mini_game))
		round.start()
		round.dispose()
		if index % 32 == 31:
			await runner.get_tree().process_frame
	await runner.get_tree().process_frame
	check.call(valid and refs.size() == 1200 and refs.all(_released) and host.get_child_count() == 0,
		"stress: 1200 rounds across the whole catalog use the correct deadline policy and release every instance")


func _released(reference: WeakRef) -> bool:
	return reference.get_ref() == null


func _touch(point: Vector2, index: int, pressed: bool = true) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.index = index
	event.pressed = pressed
	return event


func _key(code: Key, pressed: bool = true) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	return event


func _now() -> int:
	return _clock_usec


func _resolved(id: int, success: bool, reason: StringName) -> void:
	_outcomes.append([id, success, reason])
