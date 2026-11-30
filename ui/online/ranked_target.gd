class_name RankedTarget
extends BaseMiniGame

var manifest: Dictionary
var evidence: Array[Dictionary] = []


func _ready() -> void:
	resized.connect(queue_redraw)


func start() -> void:
	super()
	queue_redraw()


func _draw() -> void:
	if not _active or manifest.is_empty():
		return
	var board := Rect2(Vector2.ZERO, size)
	var center := board.size * Vector2(float(manifest["x"]), float(manifest["y"])) / 1000.0
	draw_set_transform(center, 0.0, size / 1000.0)
	draw_circle(Vector2.ZERO, 120.0, DesignTokens.SURFACE_ELEVATED, true, -1.0, true)
	var primary: Color = Color.WHITE if SettingsService.high_contrast else DesignTokens.PRIMARY
	draw_arc(Vector2.ZERO, 115.0, 0.0, TAU, 64, primary, 9.0, true)
	draw_circle(Vector2.ZERO, 20.0, primary, true, -1.0, true)
	draw_set_transform(Vector2.ZERO)


func submit_input(event: InputEvent) -> void:
	var point: Vector2 = TouchTarget.press(self, event)
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return
	var x: int = roundi(1000.0 * point.x / size.x)
	var y: int = roundi(1000.0 * point.y / size.y)
	var dx: int = x - int(manifest["x"])
	var dy: int = y - int(manifest["y"])
	@warning_ignore("integer_division")
	var elapsed: int = context.active_elapsed_usec() / 1000
	evidence.append({"x": x, "y": y, "at_ms": elapsed})
	if dx * dx + dy * dy <= 120 * 120:
		finish()
	else:
		fail(&"ROUND_WRONG_TOUCH")


func cancel() -> void:
	super()
	queue_redraw()
