class_name SaveStore
extends RefCounted

const VERSION: int = 2
const LEGACY_VERSION: int = 1
const CLASSIC_DURATION_MS: int = 1000
const DEFAULT_MASTER_VOLUME: float = 1.0
const DEFAULT_SFX_VOLUME: float = 0.8
const DEFAULT_MUSIC_VOLUME: float = 0.35
const DEFAULT_UI_VOLUME: float = 0.65

enum EffectIntensity { MINIMAL, STANDARD, ENHANCED }

# Retain the legacy property for callers that explicitly target the 1-second record.
var high_score: int:
	get:
		return best_for_duration(CLASSIC_DURATION_MS)
	set(value):
		set_best_for_duration(CLASSIC_DURATION_MS, value)

var round_duration_ms: int = CLASSIC_DURATION_MS:
	set(value):
		round_duration_ms = RoundDuration.normalize(value)
var local_performance: Dictionary:
	get:
		return _local_performance.duplicate(true)
	set(value):
		_local_performance = value.duplicate(true)
var _local_performance: Dictionary = {}
var high_contrast: bool = false
var reduced_motion: bool = false
var one_handed: bool = true
var onboarding_complete: bool = false
var statistics: LocalStatistics = LocalStatistics.new()
var language: String = "en"
var sound: bool = true
var haptics: bool = true
var music_enabled: bool = false
var time_warnings: bool = true
var effect_intensity: int = EffectIntensity.STANDARD:
	set(value):
		effect_intensity = normalize_intensity(value)
var master_volume: float = DEFAULT_MASTER_VOLUME:
	set(value):
		master_volume = normalize_volume(value, DEFAULT_MASTER_VOLUME)
var sfx_volume: float = DEFAULT_SFX_VOLUME:
	set(value):
		sfx_volume = normalize_volume(value, DEFAULT_SFX_VOLUME)
var music_volume: float = DEFAULT_MUSIC_VOLUME:
	set(value):
		music_volume = normalize_volume(value, DEFAULT_MUSIC_VOLUME)
var ui_volume: float = DEFAULT_UI_VOLUME:
	set(value):
		ui_volume = normalize_volume(value, DEFAULT_UI_VOLUME)
var _scores: Dictionary[int, int] = {}
var _profile_fields: Dictionary = {}
var _preference_fields: Dictionary = {}
var _path: String
var _read_only: bool = false


func _init(path: String) -> void:
	_path = path


func best_for_duration(duration_ms: int) -> int:
	return _scores.get(RoundDuration.normalize(duration_ms), 0)


func set_best_for_duration(duration_ms: int, score: int) -> void:
	if _valid_score(score):
		_scores[RoundDuration.normalize(duration_ms)] = score


func load_data() -> Error:
	_scores.clear()
	_local_performance.clear()
	_profile_fields.clear()
	_preference_fields.clear()
	round_duration_ms = CLASSIC_DURATION_MS
	language = "en"
	sound = true
	haptics = true
	music_enabled = false
	time_warnings = true
	effect_intensity = EffectIntensity.STANDARD
	master_volume = DEFAULT_MASTER_VOLUME
	sfx_volume = DEFAULT_SFX_VOLUME
	music_volume = DEFAULT_MUSIC_VOLUME
	ui_volume = DEFAULT_UI_VOLUME
	_read_only = false
	high_contrast = false
	reduced_motion = false
	one_handed = true
	onboarding_complete = false
	statistics = LocalStatistics.new()
	if not FileAccess.file_exists(_path):
		return OK

	var file := FileAccess.open(_path, FileAccess.READ)
	if file == null:
		_read_only = true
		return FileAccess.get_open_error()
	var parser := JSON.new()
	var parse_error: Error = parser.parse(file.get_as_text())
	file.close()
	if parse_error != OK or not parser.data is Dictionary:
		return _recover_corrupt()

	var data: Dictionary = parser.data
	var version: Variant = data.get("version")
	if not (version is int or version is float):
		return _recover_corrupt()
	if version > VERSION:
		_read_only = true
		return ERR_UNAVAILABLE
	if version != LEGACY_VERSION and version != VERSION:
		return _recover_corrupt()

	if version == LEGACY_VERSION and not _valid_score(data.get("high_score")):
		return _recover_corrupt()
	_profile_fields = data
	# An existing profile predating the tutorial already belongs to a returning player.
	onboarding_complete = true
	_load_preferences(data.get("preferences"))
	statistics.restore(data.get("statistics"))
	var persisted_performance: Variant = data.get("local_performance")
	if persisted_performance is Dictionary:
		local_performance = persisted_performance
	if version == LEGACY_VERSION:
		high_score = int(data["high_score"])
		_profile_fields.erase("high_score")
		return persist()

	var raw_scores: Variant = data.get("high_scores_by_duration")
	if raw_scores is Dictionary:
		for duration_ms: int in RoundDuration.VALUES:
			var score: Variant = raw_scores.get(str(duration_ms))
			if _valid_score(score):
				_scores[duration_ms] = int(score)
	return OK


func _load_preferences(raw_preferences: Variant) -> void:
	if not raw_preferences is Dictionary:
		return
	_preference_fields = raw_preferences
	var locale: Variant = _preference_fields.get("language")
	if locale is String and locale in ["en", "tr"]:
		language = locale
	var sound_value: Variant = _preference_fields.get("sound")
	var haptic_value: Variant = _preference_fields.get("haptics")
	if sound_value is bool:
		sound = sound_value
	if haptic_value is bool:
		haptics = haptic_value
	round_duration_ms = RoundDuration.normalize(_preference_fields.get("round_duration_ms"))
	high_contrast = _read_flag("high_contrast", false)
	reduced_motion = _read_flag("reduced_motion", false)
	one_handed = _read_flag("one_handed", true)
	onboarding_complete = _read_flag("onboarding_complete", onboarding_complete)
	music_enabled = _read_flag("music_enabled", false)
	time_warnings = _read_flag("time_warnings", true)
	effect_intensity = normalize_intensity(_preference_fields.get("effect_intensity"))
	master_volume = normalize_volume(_preference_fields.get("master_volume"), DEFAULT_MASTER_VOLUME)
	sfx_volume = normalize_volume(_preference_fields.get("sfx_volume"), DEFAULT_SFX_VOLUME)
	music_volume = normalize_volume(_preference_fields.get("music_volume"), DEFAULT_MUSIC_VOLUME)
	ui_volume = normalize_volume(_preference_fields.get("ui_volume"), DEFAULT_UI_VOLUME)


static func normalize_volume(value: Variant, default: float) -> float:
	if (value is int or value is float) and is_finite(float(value)):
		return clampf(float(value), 0.0, 1.0)
	return default


static func normalize_intensity(value: Variant) -> int:
	if value is int or value is float:
		var numeric: float = float(value)
		if numeric >= EffectIntensity.MINIMAL and numeric <= EffectIntensity.ENHANCED \
				and floorf(numeric) == numeric:
			return int(value)
	return EffectIntensity.STANDARD


func _read_flag(key: String, default: bool) -> bool:
	var value: Variant = _preference_fields.get(key)
	return value if value is bool else default


func persist() -> Error:
	if _read_only:
		return ERR_UNAVAILABLE
	var temporary: String = _path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()

	var records: Dictionary[String, int] = {}
	for duration_ms: int in RoundDuration.VALUES:
		records[str(duration_ms)] = best_for_duration(duration_ms)
	_preference_fields.merge({
		"language": language,
		"sound": sound,
		"haptics": haptics,
		"round_duration_ms": round_duration_ms,
		"high_contrast": high_contrast,
		"reduced_motion": reduced_motion,
		"music_enabled": music_enabled,
		"time_warnings": time_warnings,
		"effect_intensity": effect_intensity,
		"master_volume": master_volume,
		"sfx_volume": sfx_volume,
		"music_volume": music_volume,
		"ui_volume": ui_volume,
		"one_handed": one_handed,
		"onboarding_complete": onboarding_complete,
	}, true)
	_profile_fields.merge({
		"version": VERSION,
		"high_scores_by_duration": records,
		"local_performance": _local_performance,
		"statistics": statistics.export_data(),
		"preferences": _preference_fields,
	}, true)
	file.store_string(JSON.stringify(_profile_fields))
	file.flush()
	var error: Error = file.get_error()
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(temporary, _path)
	if error != OK:
		DirAccess.remove_absolute(temporary)
	return error


func _recover_corrupt() -> Error:
	var error: Error = DirAccess.rename_absolute(
		_path, _path + ".corrupt-" + str(Time.get_unix_time_from_system()))
	if error != OK:
		_read_only = true
	return error


func _valid_score(value: Variant) -> bool:
	if not (value is int or value is float):
		return false
	var numeric: float = float(value)
	return numeric >= 0 and numeric <= 9007199254740991.0 and floorf(numeric) == numeric


func best_for_mode(mode: StringName, duration: int, category: StringName = &"") -> int:
	if mode == &"classic":
		return best_for_duration(duration)
	var records: Variant = _profile_fields.get("mode_records", {})
	if not records is Dictionary:
		return 0
	var value: Variant = records.get("%s:%s:%d" % [mode, category, RoundDuration.normalize(duration)], 0)
	return int(value) if _valid_score(value) else 0


func record_mode(mode: StringName, duration: int, category: StringName, score: int) -> void:
	if not _valid_score(score) or score <= best_for_mode(mode, duration, category):
		return
	if mode == &"classic":
		set_best_for_duration(duration, score)
		return
	if mode not in [&"survival", &"marathon", &"extreme", &"category_master"]:
		return
	var records: Variant = _profile_fields.get("mode_records", {})
	if not records is Dictionary:
		records = {}
	records["%s:%s:%d" % [mode, category, RoundDuration.normalize(duration)]] = score
	_profile_fields["mode_records"] = records


func preferred_mode() -> StringName:
	var value: StringName = StringName(str(_preference_fields.get("preferred_mode", "classic")))
	return value if value in [&"classic", &"survival", &"marathon", &"zen", &"extreme", &"category_master"] else &"classic"


func set_preferred_mode(mode: StringName) -> void:
	_preference_fields["preferred_mode"] = String(mode)
