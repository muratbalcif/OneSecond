class_name TouchTarget
extends RefCounted


static func local_point(surface: Control, viewport_point: Vector2) -> Vector2:
	return surface.get_global_transform_with_canvas().affine_inverse() * viewport_point


static func press(surface: Control, event: InputEvent) -> Vector2:
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		return local_point(surface, event.position)
	if event is InputEventMouseButton and event.pressed and not event.canceled \
			and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		return local_point(surface, event.position)
	return Vector2.INF
