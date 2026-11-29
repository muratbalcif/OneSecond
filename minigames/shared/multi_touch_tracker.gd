class_name MultiTouchTracker
extends RefCounted

const EMPTY: int = -1

var touches: Dictionary[int, int] = {}


func reset() -> void:
	touches.clear()


func release(id: int) -> void:
	touches.erase(id)


func owns(id: int) -> bool:
	return touches.has(id)


func occupied(target: int) -> bool:
	for id: int in touches:
		if touches[id] == target:
			return true
	return false


func press(id: int, target: int) -> void:
	touches[id] = target
