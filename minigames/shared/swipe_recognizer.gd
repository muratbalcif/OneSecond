class_name SwipeRecognizer
extends RefCounted

const IDLE: int = -2
const MOUSE: int = -1
const MIN_TRAVEL: float = 0.12
const AXIS_DOMINANCE: float = 1.4

var _pointer: int = IDLE
var _origin: Vector2


func reset() -> void:
	_pointer = IDLE


func accept(event: InputEvent, surface: Control) -> Vector2i:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return Vector2i.ZERO
	if event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		match key:
			KEY_UP: return Vector2i.UP
			KEY_DOWN: return Vector2i.DOWN
			KEY_LEFT: return Vector2i.LEFT
			KEY_RIGHT: return Vector2i.RIGHT
	if event is InputEventScreenTouch:
		return _contact(event.index, event.position, event.pressed, event.canceled, surface)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		return _contact(MOUSE, event.position, event.pressed, event.canceled, surface)
	return Vector2i.ZERO


func _contact(pointer: int, position: Vector2, pressed: bool, canceled: bool, surface: Control) -> Vector2i:
	var local: Vector2 = TouchTarget.local_point(surface, position)
	var inside: bool = Rect2(Vector2.ZERO, surface.size).has_point(local)
	if pressed and not canceled:
		if _pointer == IDLE and inside:
			_pointer = pointer
			_origin = local
		return Vector2i.ZERO
	if pointer != _pointer:
		return Vector2i.ZERO
	reset()
	if canceled or not inside:
		return Vector2i.ZERO
	return classify(local - _origin, minf(surface.size.x, surface.size.y))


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
