class_name PointerTracker
extends RefCounted

enum Phase { NONE, PRESS, MOVE, RELEASE, CANCEL }

const NO_POINTER: int = -2
const MOUSE: int = -1

var active_id: int = NO_POINTER
var point: Vector2


func reset() -> void:
	active_id = NO_POINTER


func consume(surface: Control, event: InputEvent) -> Phase:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return Phase.NONE
	if event is InputEventScreenTouch:
		return _contact(surface, event.index, event.position, event.pressed, event.canceled)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		return _contact(surface, MOUSE, event.position, event.pressed, event.canceled)
	if event is InputEventScreenDrag and active_id == event.index:
		point = TouchTarget.local_point(surface, event.position)
		return Phase.MOVE
	if event is InputEventMouseMotion and active_id == MOUSE:
		point = TouchTarget.local_point(surface, event.position)
		return Phase.MOVE
	return Phase.NONE


func _contact(surface: Control, id: int, position: Vector2, pressed: bool, canceled: bool) -> Phase:
	if canceled or not pressed:
		if active_id != id:
			return Phase.NONE
		point = TouchTarget.local_point(surface, position)
		reset()
		return Phase.CANCEL if canceled else Phase.RELEASE
	if active_id != NO_POINTER:
		return Phase.NONE
	point = TouchTarget.local_point(surface, position)
	active_id = id
	return Phase.PRESS
