extends BaseMiniGame

@onready var _target: PanelContainer = $Center/Target


func submit_input(input: InputEvent) -> void:
	if input is InputEventScreenTouch and input.pressed and _contains(input.position):
		finish()
	elif input is InputEventMouseButton and input.button_index == MOUSE_BUTTON_LEFT \
			and input.pressed and _contains(input.position):
		finish()
	elif input is InputEventKey and input.physical_keycode == KEY_SPACE \
			and input.pressed and not input.echo:
		finish()


func _contains(point: Vector2) -> bool:
	var local_point: Vector2 = _target.get_global_transform_with_canvas().affine_inverse() * point
	return Rect2(Vector2.ZERO, _target.size).has_point(local_point)
