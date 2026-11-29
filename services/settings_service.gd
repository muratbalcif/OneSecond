extends Node

signal changed

var one_handed: bool:
	get: return SaveService.store.one_handed
	set(value): SaveService.store.one_handed = value

var high_contrast: bool:
	get: return SaveService.store.high_contrast

var reduced_motion: bool:
	get: return SaveService.store.reduced_motion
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


func set_one_handed(enabled: bool) -> void:
	SaveService.store.one_handed = enabled
	_save()


func set_high_contrast(enabled: bool) -> void:
	SaveService.store.high_contrast = enabled
	_save()


func set_reduced_motion(enabled: bool) -> void:
	SaveService.store.reduced_motion = enabled
	_save()


func complete_onboarding() -> void:
	if not SaveService.store.onboarding_complete:
		SaveService.store.onboarding_complete = true
		_save()
