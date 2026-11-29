class_name MultiTouchChallenge
extends BaseMiniGame

var tracker := MultiTouchTracker.new()


func prepare() -> bool:
	ChallengePrompt.mount(self, "TOUCH_BOTH_TARGETS")
	resized.connect(queue_redraw)
	return true


func target_rect(index: int) -> Rect2:
	var side: float = minf(size.x * 0.36, size.y * 0.31)
	var center := Vector2(size.x * (0.25 if index == 0 else 0.75), size.y * 0.56)
	return Rect2(center - Vector2.ONE * side * 0.5, Vector2.ONE * side)


func _draw() -> void:
	for index: int in range(2):
		var rect: Rect2 = target_rect(index)
		if not rect.has_area():
			continue
		var pressed: bool = tracker.occupied(index)
		var edge := Color("#79E8B0") if pressed else Color("#79A9FF")
		draw_rect(rect, Color("#202231"))
		draw_rect(rect, edge, false, 8.0 if pressed else 4.0)
		ProceduralShapeRenderer.draw_mark(self, index, rect.get_center(), rect.size.x * 0.25, edge)
		if pressed:
			draw_circle(rect.position + Vector2.ONE * rect.size.x * 0.12, rect.size.x * 0.04, Color.WHITE)


func submit_input(input: InputEvent) -> void:
	if input.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if input is InputEventScreenTouch:
		if input.canceled or not input.pressed:
			tracker.release(input.index)
			queue_redraw()
			return
		var point: Vector2 = TouchTarget.local_point(self, input.position)
		if not Rect2(Vector2.ZERO, size).has_point(point):
			return
		var target: int = -1
		for index: int in range(2):
			if target_rect(index).has_point(point):
				target = index
				break
		_press(input.index, target)
	elif input is InputEventScreenDrag and tracker.owns(input.index):
		var point: Vector2 = TouchTarget.local_point(self, input.position)
		if not target_rect(tracker.touches[input.index]).has_point(point):
			tracker.release(input.index)
			queue_redraw()
	elif input is InputEventKey and not OS.has_feature("mobile") and not input.echo:
		var key: Key = input.physical_keycode if input.physical_keycode != KEY_NONE else input.keycode
		if key != KEY_A and key != KEY_L:
			return
		var target: int = 0 if key == KEY_A else 1
		var desktop_id: int = -2 - target
		if input.pressed:
			# The adapter emulates an overlapping keyboard chord on desktop only.
			_press(desktop_id, target)
		else:
			tracker.release(desktop_id)
			queue_redraw()


func _press(id: int, target: int) -> void:
	if tracker.owns(id):
		return
	for active_id: int in tracker.touches:
		if (active_id < 0) != (id < 0):
			return
	if target < 0 or tracker.occupied(target):
		fail(&"ROUND_WRONG_TOUCH")
		return
	note_reaction(context.active_elapsed_usec())
	tracker.press(id, target)
	queue_redraw()
	if tracker.occupied(0) and tracker.occupied(1):
		finish()
	else:
		report_progress()


func set_suspended(suspended: bool) -> void:
	super(suspended)
	tracker.reset()
	queue_redraw()


func cancel() -> void:
	super()
	tracker.reset()
	queue_redraw()
