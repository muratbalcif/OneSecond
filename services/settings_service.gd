extends Node

signal changed

# Session-scoped capability. This capability is independent of the saved profile.
var one_handed: bool = true
var adaptive_practice: bool = false


func set_round_duration(duration_ms: int) -> void:
	var validated: int = RoundDuration.normalize(duration_ms)
	if SaveService.store.round_duration_ms == validated:
		return
	SaveService.store.round_duration_ms = validated
	_save()


func set_language(language: String) -> void:
	if language in ["en", "tr"] and language != SaveService.store.language:
		SaveService.store.language = language
		_save()


func set_sound(enabled: bool) -> void:
	SaveService.store.sound = enabled
	_save()


func set_haptics(enabled: bool) -> void:
	SaveService.store.haptics = enabled
	_save()


func _save() -> void:
	SaveService.persist()
	changed.emit()
