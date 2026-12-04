class_name RankedChallenge
extends BaseMiniGame

var challenge: Dictionary = {}
var evidence: Array[Dictionary] = []
var _press: Vector2 = Vector2.INF
var _choice_rects: Array[Rect2] = []


func _ready() -> void:
	resized.connect(_on_resized)


func start() -> void:
	super()
	queue_redraw()


func deadline_policy() -> DeadlineOutcomePolicy:
	if str(challenge.get("input_kind", "")) == "none":
		return DeadlineOutcomePolicy.SUCCESS_IF_UNTOUCHED
	return DeadlineOutcomePolicy.FAILURE


func submit_input(event: InputEvent) -> void:
	if not _active or challenge.is_empty():
		return
	var kind: String = str(challenge.get("input_kind", ""))
	match kind:
		"tap":
			_handle_tap(event)
		"choice":
			_handle_choice(event)
		"swipe":
			_handle_swipe(event)
		"none":
			if TouchTarget.press(self, event).is_finite():
				@warning_ignore("integer_division")
				var elapsed: int = context.active_elapsed_usec() / 1000
				evidence.append({"x": 0, "y": 0, "at_ms": elapsed})
				fail(&"ROUND_WRONG_TOUCH")


func _handle_tap(event: InputEvent) -> void:
	var point: Vector2 = TouchTarget.press(self, event)
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return
	var x: int = roundi(1000.0 * point.x / size.x)
	var y: int = roundi(1000.0 * point.y / size.y)
	var dx: int = x - int(challenge.get("x", 0))
	var dy: int = y - int(challenge.get("y", 0))
	var radius: int = int(challenge.get("radius", 120))
	@warning_ignore("integer_division")
	var elapsed: int = context.active_elapsed_usec() / 1000
	evidence.append({"x": x, "y": y, "at_ms": elapsed})
	if dx * dx + dy * dy <= radius * radius:
		finish()
	else:
		fail(&"ROUND_WRONG_TOUCH")


func _handle_choice(event: InputEvent) -> void:
	var point: Vector2 = TouchTarget.press(self, event)
	if not point.is_finite():
		return
	for index: int in _choice_rects.size():
		if _choice_rects[index].has_point(point):
			@warning_ignore("integer_division")
			var elapsed: int = context.active_elapsed_usec() / 1000
			evidence.append({"x": index, "y": 0, "at_ms": elapsed})
			if index == int(challenge.get("expected", -1)):
				finish()
			else:
				fail(&"ROUND_WRONG_TOUCH")
			return


func _handle_swipe(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		if event.pressed:
			_press = event.position if event is InputEventMouseButton else event.position
		elif _press.is_finite():
			var release: Vector2 = event.position
			var delta: Vector2 = release - _press
			_press = Vector2.INF
			if delta.length() < 48.0:
				return
			var direction: int = 0
			if absf(delta.y) >= absf(delta.x):
				direction = 0 if delta.y < 0.0 else 1
			else:
				direction = 2 if delta.x < 0.0 else 3
			@warning_ignore("integer_division")
			var elapsed: int = context.active_elapsed_usec() / 1000
			evidence.append({"x": direction, "y": 0, "at_ms": elapsed})
			if direction == int(challenge.get("expected", -1)):
				finish()
			else:
				fail(&"ROUND_WRONG_TOUCH")


func cancel() -> void:
	super()
	queue_redraw()


func _on_resized() -> void:
	_layout_choices()
	queue_redraw()


func _layout_choices() -> void:
	_choice_rects.clear()
	if str(challenge.get("input_kind", "")) != "choice":
		return
	var labels: Variant = challenge.get("labels", [])
	var count: int = labels.size() if labels is Array or labels is PackedStringArray else 4
	count = clampi(count, 1, 4)
	var pad: float = mini(size.x, size.y) * 0.04
	var cell_w: float = (size.x - pad * 3.0) * 0.5
	var cell_h: float = (size.y * 0.42 - pad) * 0.5
	var origin := Vector2(pad, size.y * 0.52)
	for index: int in count:
		var col: int = index % 2
		var row: int = index / 2
		_choice_rects.append(Rect2(
			origin + Vector2(col * (cell_w + pad), row * (cell_h + pad)),
			Vector2(cell_w, cell_h)))


func _draw() -> void:
	if not _active or challenge.is_empty():
		return
	var kind: String = str(challenge.get("input_kind", ""))
	match kind:
		"tap":
			_draw_tap()
		"choice":
			_draw_choices()
		"swipe":
			_draw_swipe()
		"none":
			_draw_hold()


func _draw_tap() -> void:
	var center := size * Vector2(float(challenge.get("x", 500)), float(challenge.get("y", 500))) / 1000.0
	var radius: float = float(challenge.get("radius", 120)) * mini(size.x, size.y) / 1000.0
	draw_circle(center, radius, DesignTokens.SURFACE_ELEVATED, true, -1.0, true)
	var primary: Color = Color.WHITE if SettingsService.high_contrast else DesignTokens.PRIMARY
	draw_arc(center, radius * 0.96, 0.0, TAU, 64, primary, 9.0, true)
	draw_circle(center, radius * 0.17, primary, true, -1.0, true)


func _draw_choices() -> void:
	if _choice_rects.is_empty():
		_layout_choices()
	var expression: String = str(challenge.get("expression", ""))
	if not expression.is_empty():
		draw_string(ThemeDB.fallback_font, Vector2(size.x * 0.5 - 80.0, size.y * 0.28),
			expression, HORIZONTAL_ALIGNMENT_LEFT, -1, 42, DesignTokens.TEXT_PRIMARY)
	var labels: Variant = challenge.get("labels", [])
	for index: int in _choice_rects.size():
		var cell: Rect2 = _choice_rects[index]
		draw_rect(cell, DesignTokens.SURFACE_ELEVATED, true)
		draw_rect(cell, DesignTokens.PRIMARY, false, 3.0)
		var text: String = str(labels[index]) if labels is Array or labels is PackedStringArray else str(index)
		draw_string(ThemeDB.fallback_font, cell.position + Vector2(16.0, cell.size.y * 0.58),
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, DesignTokens.TEXT_PRIMARY)


func _draw_swipe() -> void:
	var labels: Variant = challenge.get("labels", [])
	var text: String = str(labels[0]) if labels is Array or labels is PackedStringArray else "→"
	draw_string(ThemeDB.fallback_font, Vector2(size.x * 0.35, size.y * 0.45),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, 48, DesignTokens.PRIMARY)


func _draw_hold() -> void:
	draw_circle(size * 0.5, mini(size.x, size.y) * 0.12, DesignTokens.SURFACE_ELEVATED, true, -1.0, true)
	draw_arc(size * 0.5, mini(size.x, size.y) * 0.12, 0.0, TAU, 64, DesignTokens.WARNING, 8.0, true)
