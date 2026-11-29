class_name SelectionTracker
extends RefCounted

var first: int = -1


func remember(index: int) -> bool:
	if first < 0:
		first = index
		return false
	return first != index
