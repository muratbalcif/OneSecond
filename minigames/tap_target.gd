extends BaseMiniGame

@onready var _target: PanelContainer = $Center/Target


func submit_input(input: InputEvent) -> void:
	if Rect2(Vector2.ZERO, _target.size).has_point(TouchTarget.press(_target, input)):
		finish()
	elif input is InputEventKey and (input.physical_keycode == KEY_SPACE or (input.physical_keycode == KEY_NONE and input.keycode == KEY_SPACE)) \
			and input.pressed and not input.echo:
		finish()
