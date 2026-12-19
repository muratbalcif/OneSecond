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


func _ready() -> void:
	_apply_text_size()


func set_game_text_size(size: int) -> void:
	SaveService.store.set_game_text_size(size)
	_apply_text_size()
	_save()


func _apply_text_size() -> void:
	ArenaPremiumTheme.game_scale = PlayerExperience.TEXT_SCALES[SaveService.store.game_text_size()]


## Copies the profile's suggested settings once; every one of them stays editable afterwards.
func set_experience(id: StringName) -> void:
	var store: SaveStore = SaveService.store
	store.set_experience(id)
	if id in PlayerExperience.PRESETS:
		var preset: Dictionary = PlayerExperience.PRESETS[id]
		store.round_duration_ms = preset["duration_ms"]
		# A profile may switch an accessibility aid on, never off.
		store.reduced_motion = store.reduced_motion or preset["reduced_motion"]
		store.high_contrast = store.high_contrast or preset["high_contrast"]
		store.set_game_text_size(preset["text_size"])
		store.set_preferred_practice_difficulty(preset["practice_level"])
		_apply_text_size()
	_save()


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


func set_music_enabled(enabled: bool) -> void:
	SaveService.store.music_enabled = enabled
	_save()


func set_time_warnings(enabled: bool) -> void:
	SaveService.store.time_warnings = enabled
	_save()


func set_effect_intensity(intensity: int) -> void:
	SaveService.store.effect_intensity = intensity
	_save()


func set_master_volume(gain: float, persist_value: bool = true) -> void:
	SaveService.store.master_volume = gain
	_volume_changed(persist_value)


func set_sfx_volume(gain: float, persist_value: bool = true) -> void:
	SaveService.store.sfx_volume = gain
	_volume_changed(persist_value)


func set_music_volume(gain: float, persist_value: bool = true) -> void:
	SaveService.store.music_volume = gain
	_volume_changed(persist_value)


func set_ui_volume(gain: float, persist_value: bool = true) -> void:
	SaveService.store.ui_volume = gain
	_volume_changed(persist_value)


func _volume_changed(persist_value: bool) -> void:
	if persist_value:
		_save()
	else:
		changed.emit()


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
		SaveService.store.onboarding_step = 0
		_save()


## One-time 100 SC welcome bonus. Idempotent via wallet transaction id.
func grant_onboarding_reward() -> bool:
	return CosmeticService.earn("onboarding_welcome_bonus", 100, "onboarding_reward")
