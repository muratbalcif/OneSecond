extends Node

signal foreground_changed(active: bool)

var foreground: bool = true
var _focused: bool = true
var _resumed: bool = true


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_focused = false
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_focused = true
		NOTIFICATION_APPLICATION_PAUSED:
			_resumed = false
		NOTIFICATION_APPLICATION_RESUMED:
			_resumed = true
		_:
			return
	var active: bool = _focused and _resumed
	if active != foreground:
		foreground = active
		foreground_changed.emit(active)
