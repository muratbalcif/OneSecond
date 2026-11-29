class_name MultiTapTracker
extends RefCounted

const NONE: int = -2
const MOUSE: int = -1

var released: bool = false
var _pointer: int = NONE


func reset() -> void:
	_pointer = NONE
	released = false


## Returns a local point only for a new press. Extra contacts cannot take ownership.
func press(surface: Control, event: InputEvent) -> Vector2:
	released = false
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return Vector2.INF
	var pointer: int
	if event is InputEventScreenTouch:
		pointer = event.index
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pointer = MOUSE
	else:
		return Vector2.INF
	if not event.pressed or event.canceled:
		if _pointer == pointer:
			_pointer = NONE
			released = not event.canceled
		return Vector2.INF
	if _pointer != NONE:
		return Vector2.INF
	var point: Vector2 = TouchTarget.press(surface, event)
	if Rect2(Vector2.ZERO, surface.size).has_point(point):
		_pointer = pointer
	return point
