class_name SaveStore
extends RefCounted

const VERSION: int = 6
const MODE_RECORDS_VERSION: int = 3
const PROGRESSION_VERSION: int = 4
const DURATION_RECORDS_VERSION: int = 2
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
## 0 welcome … 3 completion; used to resume an interrupted first-run flow.
var onboarding_step: int = 0
## Suppress banner/interstitial for the first Classic run after onboarding CTA.
var suppress_ads_for_first_run: bool = false
var statistics: LocalStatistics = LocalStatistics.new()
var language: String = device_language()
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
var _records: Dictionary[String, int] = {}
var _mode_performance: Dictionary[String, Dictionary] = {}
var _mode_statistics := ModeStatistics.new()
var _profile_fields: Dictionary = {}
var _preference_fields: Dictionary = {}
var _path: String
var _read_only: bool = false


func _init(path: String) -> void:
	_path = path


## First-launch language: the phone's when supported, otherwise English. A saved choice overrides it.
static func device_language(locale: String = OS.get_locale_language()) -> String:
	return "tr" if locale == "tr" else "en"


func best_for_duration(duration_ms: int) -> int:
	return best_for_mode(&"classic", RoundDuration.normalize(duration_ms))


func set_best_for_duration(duration_ms: int, score: int) -> void:
	if _valid_score(score):
		_records[RecordKey.new(&"classic", RoundDuration.normalize(duration_ms)).encode()] = score


func load_data() -> Error:
	_records.clear()
	_mode_performance.clear()
	_mode_statistics = ModeStatistics.new()
	_local_performance.clear()
	_profile_fields.clear()
	_preference_fields.clear()
	round_duration_ms = CLASSIC_DURATION_MS
	language = device_language()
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
	onboarding_step = 0
	suppress_ads_for_first_run = false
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
	if not (version is int or version is float) or not is_finite(float(version)):
		return _recover_corrupt()
	if version > VERSION:
		_read_only = true
		return ERR_UNAVAILABLE
	if float(version) != floorf(float(version)) or int(version) not in [LEGACY_VERSION,
			DURATION_RECORDS_VERSION, MODE_RECORDS_VERSION, PROGRESSION_VERSION, 5, VERSION]:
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
	if version >= MODE_RECORDS_VERSION:
		var canonical: Variant = data.get("competitive_records")
		if canonical is Dictionary:
			_restore_records(canonical)
		else:
			_migrate_duration_records(data)
		_restore_mode_performance(data.get("mode_performance"))
		_mode_statistics.restore(data.get("mode_statistics"))
		return OK

	if version == LEGACY_VERSION:
		high_score = int(data["high_score"])
		_profile_fields.erase("high_score")
	else:
		_migrate_duration_records(data)
	_mode_statistics.migrate_classic(statistics)
	return persist()


func _migrate_duration_records(data: Dictionary) -> void:
	var raw_scores: Variant = data.get("high_scores_by_duration")
	if raw_scores is Dictionary:
		for duration: int in RoundDuration.VALUES:
			var score: Variant = raw_scores.get(str(duration))
			if _valid_score(score):
				set_best_for_duration(duration, int(score))
	var raw_records: Variant = data.get("mode_records")
	if raw_records is Dictionary:
		for raw_key: Variant in raw_records:
			var score: Variant = raw_records[raw_key]
			if not raw_key is String or raw_key.length() > 160 or not _valid_score(score):
				continue
			var parts: PackedStringArray = raw_key.split(":")
			if parts.size() == 3 and parts[2].is_valid_int():
				record_mode(StringName(parts[0]), parts[2].to_int(), StringName(parts[1]), int(score))
	_profile_fields.erase("mode_records")


func _restore_records(payload: Variant) -> void:
	if not payload is Dictionary:
		return
	for raw_key: Variant in payload:
		var key: String = RecordKey.validate_storage_key(raw_key, false)
		if not key.is_empty() and _valid_score(payload[raw_key]):
			_records[key] = int(payload[raw_key])


func _restore_mode_performance(payload: Variant) -> void:
	if not payload is Dictionary:
		return
	for raw_key: Variant in payload:
		var key: String = RecordKey.validate_storage_key(raw_key, true)
		var profile: Variant = payload[raw_key]
		if not key.is_empty() and profile is Dictionary:
			_mode_performance[key] = _sanitize_profile(profile, key.get_slice(":", 4).to_int(), key.get_slice(":", 2) == "zen")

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
	onboarding_step = clampi(int(_preference_fields.get("onboarding_step", 0)), 0, 3)
	suppress_ads_for_first_run = _read_flag("suppress_ads_for_first_run", false)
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


func is_writable() -> bool:
	return not _read_only


func progression_payload() -> Dictionary:
	var payload: Variant = _profile_fields.get("progression")
	return payload.duplicate(true) if payload is Dictionary else {}


func cosmetic_payload() -> Dictionary:
	var payload: Variant = _profile_fields.get("cosmetics")
	return payload.duplicate(true) if payload is Dictionary else {}


func economy_payload() -> Dictionary:
	var payload: Variant = _profile_fields.get("economy")
	return payload.duplicate(true) if payload is Dictionary else {}


func monetization_payload() -> Dictionary:
	var payload: Variant = _profile_fields.get("monetization")
	return payload.duplicate(true) if payload is Dictionary else {}


func commit_cosmetic_state(cosmetics: Dictionary, economy: Dictionary) -> Error:
	if not is_writable() or not _valid_os11_section(cosmetics) or not _valid_os11_section(economy):
		return ERR_UNAVAILABLE
	var previous_cosmetics: Variant = _profile_fields.get("cosmetics")
	var previous_economy: Variant = _profile_fields.get("economy")
	if _future_section(previous_cosmetics) or _future_section(previous_economy) \
			or _future_section(_profile_fields.get("monetization")):
		return ERR_UNAVAILABLE
	var old_cosmetics: bool = _profile_fields.has("cosmetics")
	var old_economy: bool = _profile_fields.has("economy")
	_profile_fields["cosmetics"] = cosmetics.duplicate(true)
	_profile_fields["economy"] = economy.duplicate(true)
	var error: Error = persist()
	if error != OK:
		if old_cosmetics:
			_profile_fields["cosmetics"] = previous_cosmetics
		else:
			_profile_fields.erase("cosmetics")
		if old_economy:
			_profile_fields["economy"] = previous_economy
		else:
			_profile_fields.erase("economy")
	return error


func commit_monetization_state(cosmetics: Dictionary, economy: Dictionary, monetization: Dictionary) -> Error:
	if not is_writable() or not _valid_os11_section(cosmetics) or not _valid_os11_section(economy) \
			or not _valid_os12_section(monetization):
		return ERR_UNAVAILABLE
	var previous_cosmetics: Variant = _profile_fields.get("cosmetics")
	var previous_economy: Variant = _profile_fields.get("economy")
	var previous_monetization: Variant = _profile_fields.get("monetization")
	if _future_section(previous_cosmetics) or _future_section(previous_economy) or _future_section(previous_monetization):
		return ERR_UNAVAILABLE
	var old_cosmetics: bool = _profile_fields.has("cosmetics")
	var old_economy: bool = _profile_fields.has("economy")
	var old_monetization: bool = _profile_fields.has("monetization")
	_profile_fields["cosmetics"] = cosmetics.duplicate(true)
	_profile_fields["economy"] = economy.duplicate(true)
	_profile_fields["monetization"] = monetization.duplicate(true)
	var error: Error = persist()
	if error != OK:
		_restore_field("cosmetics", old_cosmetics, previous_cosmetics)
		_restore_field("economy", old_economy, previous_economy)
		_restore_field("monetization", old_monetization, previous_monetization)
	return error


func _restore_field(key: String, existed: bool, previous: Variant) -> void:
	if existed:
		_profile_fields[key] = previous
	else:
		_profile_fields.erase(key)


func _valid_os11_section(section: Dictionary) -> bool:
	return _schema_version(section) == 1


func _valid_os12_section(section: Dictionary) -> bool:
	return _schema_version(section) == 1


func _future_section(value: Variant) -> bool:
	return value is Dictionary and _schema_version(value) > 1


## JSON reloads every number as a float, so a saved schema_version of 1 comes back as 1.0.
static func _schema_version(section: Dictionary) -> int:
	var version: Variant = section.get("schema_version")
	if version is int:
		return version
	if version is float and is_finite(version) and version == floorf(version):
		return int(version)
	return -1


func commit_progression(payload: Dictionary) -> Error:
	var had_previous: bool = _profile_fields.has("progression")
	var previous: Variant = _profile_fields.get("progression")
	if previous is Dictionary:
		var previous_version: Variant = previous.get("schema_version")
		var next_version: Variant = payload.get("schema_version")
		if (previous_version is int or previous_version is float) \
				and (not (next_version is int or next_version is float) or previous_version > next_version):
			return ERR_UNAVAILABLE
	_profile_fields["progression"] = payload.duplicate(true)
	var error: Error = persist()
	if error != OK:
		if had_previous:
			_profile_fields["progression"] = previous
		else:
			_profile_fields.erase("progression")
	return error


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
		"onboarding_step": onboarding_step,
		"suppress_ads_for_first_run": suppress_ads_for_first_run,
	}, true)
	_profile_fields.merge({
		"version": VERSION,
		"high_scores_by_duration": records,
		"local_performance": _local_performance,
		"competitive_records": _records,
		"mode_performance": _mode_performance,
		"mode_statistics": _mode_statistics.export_data(),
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


func best_for_mode(mode: StringName, duration: int, category: StringName = &"",
		ruleset: int = RecordKey.CURRENT_RULESET) -> int:
	return _records.get(RecordKey.new(mode, duration, category, ruleset).encode(), 0)


func record_mode(mode: StringName, duration: int, category: StringName, score: int,
		ruleset: int = RecordKey.CURRENT_RULESET) -> bool:
	var key: String = RecordKey.new(mode, duration, category, ruleset).encode()
	if key.is_empty() or not _valid_score(score) or score <= _records.get(key, 0):
		return false
	_records[key] = score
	return true


func performance_for(configuration: RunConfigurationSnapshot) -> Dictionary:
	var key: String = RecordKey.partition_id(configuration.mode_id, configuration.duration_ms,
		configuration.selected_category, configuration.personalized, configuration.ruleset_version)
	if key.is_empty():
		return {}
	if configuration.mode_id == &"classic" and not configuration.personalized:
		return _sanitize_profile(_local_performance, configuration.duration_ms)
	return _mode_performance.get(key, {}).duplicate(true)


func set_performance_for(configuration: RunConfigurationSnapshot, data: Dictionary) -> void:
	var key: String = RecordKey.partition_id(configuration.mode_id, configuration.duration_ms,
		configuration.selected_category, configuration.personalized, configuration.ruleset_version)
	if key.is_empty():
		return
	var normalized: Dictionary = _sanitize_profile(data, configuration.duration_ms, configuration.mode_id == &"zen")
	if configuration.mode_id == &"classic" and not configuration.personalized:
		_local_performance.merge(normalized, true)
	else:
		_mode_performance[key] = normalized


func _sanitize_profile(data: Dictionary, duration: int, untimed: bool = false) -> Dictionary:
	var key: String = str(duration)
	var analyzer := PerformanceAnalyzer.new()
	analyzer.restore_profiles({key: data.get(key, [])}, untimed)
	return analyzer.export_profiles()


func mode_statistics(mode: StringName, duration: int, category: StringName = &"", practice: bool = false) -> Dictionary:
	return _mode_statistics.snapshot(RecordKey.partition_id(mode, duration, category, practice))


func record_run(summary: RunPerformance, duration: int, practice: bool) -> void:
	var partition: String = RecordKey.partition_id(summary.mode_id, duration, summary.selected_category, practice)
	_mode_statistics.record(partition, summary)
	if summary.mode_id == &"classic" and not practice:
		statistics.record(duration, summary)


func preferred_mode() -> StringName:
	var value: StringName = StringName(str(_preference_fields.get("preferred_mode", "classic")))
	return value if GameModeRegistry.by_id(value) != null else &"classic"


func set_preferred_mode(mode: StringName) -> void:
	if GameModeRegistry.by_id(mode) != null:
		_preference_fields["preferred_mode"] = String(mode)


func preferred_category() -> StringName:
	var value: Variant = _preference_fields.get("preferred_category", "")
	if value is String and RecordKey.has_category(StringName(value)):
		return StringName(value)
	return &""


func preferred_practice_difficulty() -> int:
	var level: Variant = _preference_fields.get("practice_difficulty", 0)
	if _valid_score(level) and level <= 10:
		return int(level)
	return 0


## OS45 first-encounter tutorials, stored per game id with the tutorial version inside the existing preferences map,
## so older profiles load unchanged and a version bump shows the tutorial again.
const TUTORIAL_VERSION: int = 1
const MAX_FAVORITES: int = 200


## OS46 rotation memory: its own block with its own version inside the profile (see RotationHistory).
func rotation_payload() -> Dictionary:
	var payload: Variant = _profile_fields.get("game_rotation")
	return payload.duplicate(true) if payload is Dictionary else {}


func set_rotation_payload(payload: Dictionary) -> void:
	_profile_fields["game_rotation"] = payload


## Optional play experience; empty until the player picks one.
func experience() -> StringName:
	var value: Variant = _preference_fields.get("experience")
	return StringName(value) if value is String and StringName(value) in PlayerExperience.IDS else &""


func set_experience(id: StringName) -> void:
	_preference_fields["experience"] = String(id) if id in PlayerExperience.IDS else ""


func game_text_size() -> int:
	var value: Variant = _preference_fields.get("game_text_size", 0)
	return clampi(int(value), 0, PlayerExperience.TEXT_SCALES.size() - 1) if value is int or value is float else 0


func set_game_text_size(size: int) -> void:
	_preference_fields["game_text_size"] = clampi(size, 0, PlayerExperience.TEXT_SCALES.size() - 1)


func set_preferred_practice_difficulty(level: int) -> void:
	_preference_fields["practice_difficulty"] = clampi(level, 0, 10)


func favorite_games() -> Array[StringName]:
	var games: Array[StringName] = []
	var saved: Variant = _preference_fields.get("favorite_games")
	if saved is Array:
		for id: Variant in saved.slice(0, MAX_FAVORITES):
			if id is String and StringName(id) not in games:
				games.append(StringName(id))
	return games


func set_favorite_game(id: StringName, favorite: bool) -> void:
	var games: Array[StringName] = favorite_games()
	games.erase(id)
	if favorite:
		games.push_front(id)
	_preference_fields["favorite_games"] = games.map(func(item: StringName) -> String: return String(item))


func tutorial_seen(game_id: StringName) -> bool:
	var seen: Variant = _preference_fields.get("tutorials_seen", {})
	return seen is Dictionary and int(seen.get(String(game_id), 0)) >= TUTORIAL_VERSION


func mark_tutorial_seen(game_id: StringName) -> void:
	var seen: Variant = _preference_fields.get("tutorials_seen", {})
	if not seen is Dictionary:
		seen = {}
	seen[String(game_id)] = TUTORIAL_VERSION
	_preference_fields["tutorials_seen"] = seen


func set_preferred_mode_options(mode: StringName, category: StringName, practice_difficulty: int) -> void:
	set_preferred_mode(mode)
	_preference_fields["preferred_category"] = String(category) if RecordKey.has_category(category) else ""
	_preference_fields["practice_difficulty"] = clampi(practice_difficulty, 0, 10)
