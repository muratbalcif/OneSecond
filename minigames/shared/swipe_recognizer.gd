class_name SwipeRecognizer
extends RefCounted

const IDLE: int = -2
const MOUSE: int = -1
const MIN_TRAVEL: float = 0.12
const AXIS_DOMINANCE: float = 1.4

var accepted_start_usec: int = -1
var _started_usec: int = -1
var _pointer: int = IDLE
var _origin: Vector2


func reset() -> void:
	_pointer = IDLE
	accepted_start_usec = -1


func accept(event: InputEvent, surface: Control, active_usec: int = -1) -> Vector2i:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return Vector2i.ZERO
	if event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		var direction: Vector2i
		match key:
			KEY_UP: direction = Vector2i.UP
			KEY_DOWN: direction = Vector2i.DOWN
			KEY_LEFT: direction = Vector2i.LEFT
			KEY_RIGHT: direction = Vector2i.RIGHT
		if direction != Vector2i.ZERO:
			accepted_start_usec = active_usec
			return direction
	if event is InputEventScreenTouch:
		return _contact(event.index, event.position, event.pressed, event.canceled, surface, active_usec)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		return _contact(MOUSE, event.position, event.pressed, event.canceled, surface, active_usec)
	return Vector2i.ZERO


func _contact(pointer: int, position: Vector2, pressed: bool, canceled: bool, surface: Control, active_usec: int) -> Vector2i:
	var local: Vector2 = TouchTarget.local_point(surface, position)
	var inside: bool = Rect2(Vector2.ZERO, surface.size).has_point(local)
	if pressed and not canceled:
		if _pointer == IDLE and inside:
			_pointer = pointer
			_origin = local
			_started_usec = active_usec
		return Vector2i.ZERO
	if pointer != _pointer:
		return Vector2i.ZERO
	reset()
	if canceled or not inside:
		return Vector2i.ZERO
	var direction: Vector2i = classify(local - _origin, minf(surface.size.x, surface.size.y))
	if direction != Vector2i.ZERO:
		accepted_start_usec = _started_usec
	return direction


static func classify(displacement: Vector2, play_span: float) -> Vector2i:
	var x: float = absf(displacement.x)
	var y: float = absf(displacement.y)
	if maxf(x, y) < play_span * MIN_TRAVEL or maxf(x, y) < minf(x, y) * AXIS_DOMINANCE:
		return Vector2i.ZERO
	if x > y:
		return Vector2i.RIGHT if displacement.x > 0 else Vector2i.LEFT
	if y > x:
		return Vector2i.DOWN if displacement.y > 0 else Vector2i.UP
	return Vector2i.ZERO
