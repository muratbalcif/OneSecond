extends Node


func pulse(duration_ms: int = 35) -> void:
	if SaveService.store.haptics and AppState.foreground and OS.has_feature("mobile"):
		Input.vibrate_handheld(duration_ms)
