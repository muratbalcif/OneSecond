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
	ChallengePrompt.mount(self, "TARGET_TAP")
	var mark := TargetMark.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.resized.connect(mark.queue_redraw)
	_target.add_child(mark)
	return true


func submit_input(input: InputEvent) -> void:
	if Rect2(Vector2.ZERO, _target.size).has_point(TouchTarget.press(_target, input)):
		finish()
	elif input is InputEventKey and (input.physical_keycode == KEY_SPACE or (input.physical_keycode == KEY_NONE and input.keycode == KEY_SPACE)) \
			and input.pressed and not input.echo:
		finish()
