extends BaseMiniGame

@onready var _target: PanelContainer = $Center/Target


class TargetMark extends Control:
	func _draw() -> void:
		var center: Vector2 = size * 0.5
		var radius: float = minf(size.x, size.y) * 0.28
		if radius < 12.0:
			return
		draw_arc(center, radius, 0.0, TAU, 64, DesignTokens.PRIMARY, 8.0, true)
		draw_arc(center, radius * 0.61, 0.0, TAU, 48, DesignTokens.ACCENT, 4.0, true)
		draw_circle(center, radius * 0.20, DesignTokens.PRIMARY, true, -1.0, true)


func prepare() -> bool:
	var instruction: ChallengePrompt = ChallengePrompt.mount(self, "TARGET_TAP")
	if competitive():
		# Catalog rounds place the target; the centred panel is Classic's layout.
		$Center.hide()
		resized.connect(queue_redraw)
		return true
	# Keep the casual cue just above the target on tall displays.
	instruction.anchor_top = 0.12
	instruction.anchor_bottom = 0.27
	var center: CenterContainer = $Center
	center.anchor_top = instruction.anchor_bottom
	center.anchor_bottom = instruction.anchor_bottom
	center.offset_top = ArenaPremiumTheme.px(6)
	center.offset_bottom = center.offset_top + _target.get_combined_minimum_size().y
	var mark := TargetMark.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.resized.connect(mark.queue_redraw)
	_target.add_child(mark)
	return true


## Catalog geometry lives on a 0-1000 grid over the centred square, so the circle stays round on any screen.
func board() -> Rect2:
	var side: float = minf(size.x, size.y)
	return Rect2((size - Vector2.ONE * side) * 0.5, Vector2.ONE * side)


func is_challenge_valid() -> bool:
	return not competitive() or (int(context.challenge.get("radius", 0)) > 0 and str(context.challenge.get("input_kind", "")) == "tap")


func _draw() -> void:
	if not competitive():
		return
	var area: Rect2 = board()
	var center: Vector2 = area.position + area.size * Vector2(int(context.challenge["x"]), int(context.challenge["y"])) / 1000.0
	var radius: float = area.size.x * int(context.challenge["radius"]) / 1000.0
	draw_circle(center, radius, ArenaPremiumTheme.GAME_ELEVATED, true, -1.0, true)
	draw_arc(center, radius * 0.94, 0.0, TAU, 64, DesignTokens.PRIMARY, 8.0, true)
	draw_arc(center, radius * 0.58, 0.0, TAU, 48, DesignTokens.ACCENT, 4.0, true)
	draw_circle(center, radius * 0.2, DesignTokens.PRIMARY, true, -1.0, true)


func submit_input(input: InputEvent) -> void:
	if competitive():
		var point: Vector2 = TouchTarget.press(self, input)
		var area: Rect2 = board()
		if not point.is_finite() or not area.has_point(point):
			return
		var grid: Vector2i = Vector2i(((point - area.position) * 1000.0 / area.size.x).round())
		record_evidence(grid.x, grid.y)
		var delta: Vector2i = grid - Vector2i(int(context.challenge["x"]), int(context.challenge["y"]))
		var radius: int = int(context.challenge["radius"])
		if delta.x * delta.x + delta.y * delta.y <= radius * radius:
			finish()
		else:
			fail(&"ROUND_WRONG_TOUCH")
		return
	if Rect2(Vector2.ZERO, _target.size).has_point(TouchTarget.press(_target, input)):
		finish()
	elif input is InputEventKey and (input.physical_keycode == KEY_SPACE or (input.physical_keycode == KEY_NONE and input.keycode == KEY_SPACE)) \
			and input.pressed and not input.echo:
		finish()
