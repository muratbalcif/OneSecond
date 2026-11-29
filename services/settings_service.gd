extends Node

signal changed

# Session-scoped capability. The saved profile schema stays version 1.
var one_handed: bool = true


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
