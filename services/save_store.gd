class_name SaveStore
extends RefCounted

const VERSION: int = 1

var high_score: int = 0
var language: String = "en"
var sound: bool = true
var haptics: bool = true
var _path: String
var _read_only: bool = false


func _init(path: String) -> void:
	_path = path


func load_data() -> Error:
	high_score = 0
	language = "en"
	sound = true
	haptics = true
	_read_only = false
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
	if not (version is float or version is int):
		return _recover_corrupt()
	if version > VERSION:
		_read_only = true
		return ERR_UNAVAILABLE
	if version != VERSION or not _valid_score(data.get("high_score")):
		return _recover_corrupt()
	high_score = int(data["high_score"])
	var raw_preferences: Variant = data.get("preferences")
	if raw_preferences is Dictionary:
		var preferences: Dictionary = raw_preferences
		var locale: Variant = preferences.get("language")
		if locale is String and locale in ["en", "tr"]:
			language = locale
		var sound_value: Variant = preferences.get("sound")
		var haptic_value: Variant = preferences.get("haptics")
		if sound_value is bool:
			sound = sound_value
		if haptic_value is bool:
			haptics = haptic_value
	return OK


func persist() -> Error:
	if _read_only:
		return ERR_UNAVAILABLE
	var temporary: String = _path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({
		"version": VERSION,
		"high_score": high_score,
		"preferences": {"language": language, "sound": sound, "haptics": haptics},
	}))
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
