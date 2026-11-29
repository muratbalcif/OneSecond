extends Node

var _player: AudioStreamPlayer


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	add_child(_player)
	SettingsService.changed.connect(_apply)
	AppState.foreground_changed.connect(_on_foreground_changed)
	_apply()


func play_effect(stream: AudioStream) -> void:
	if stream != null and SaveService.store.sound and AppState.foreground:
		_player.stream = stream
		_player.play()


func _apply() -> void:
	AudioServer.set_bus_mute(0, not SaveService.store.sound)
	if not SaveService.store.sound:
		_player.stop()


func _on_foreground_changed(active: bool) -> void:
	if not active:
		_player.stop()
