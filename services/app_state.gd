extends Node

signal foreground_changed(active: bool)

var foreground: bool = true
var _focused: bool = true
var _resumed: bool = true
var _last_back_ms: int = -BACK_DEBOUNCE_MS

const BACK_DEBOUNCE_MS: int = 250


func _ready() -> void:
	get_tree().quit_on_go_back = false
	# First autoload: the debug phone bot has to leave the player's profile and server before they are opened.
	if OS.is_debug_build() and ResourceLoader.exists("res://bot/phone_bot_plan.gd"):
		var bot: Script = load("res://bot/phone_bot_plan.gd")
		if bot.enabled():
			bot.isolate()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			# Android delivers one Back press as two requests a frame apart; a page-by-page back would skip a level.
			var now: int = Time.get_ticks_msec()
			if now - _last_back_ms < BACK_DEBOUNCE_MS:
				return
			_last_back_ms = now
			var screen: Node = get_tree().current_scene
			if screen != null:
				if OS.has_feature("android") and screen.scene_file_path == "res://scenes/main_menu.tscn":
					get_tree().quit()
				elif screen.has_method("handle_back"):
					screen.call("handle_back")
			return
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
