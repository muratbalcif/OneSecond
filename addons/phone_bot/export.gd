@tool
extends EditorExportPlugin

## The bot phone gets a debug APK. Play AAB and every release export leave this out.
const LIBRARY: String = "phone_bot/bin/phonebot-release.aar"

var _aab: bool = false


func _get_name() -> String:
	return "PhoneBotDebugOnly"


func _supports_platform(platform: EditorExportPlatform) -> bool:
	return platform is EditorExportPlatformAndroid or platform is EditorExportPlatformIOS


func _export_begin(_features: PackedStringArray, _debug: bool, path: String, _flags: int) -> void:
	_aab = path.ends_with(".aab")


func _export_file(path: String, _type: String, features: PackedStringArray) -> void:
	if not path.begins_with("res://bot/"):
		return
	if _aab or features.has("ios") or not features.has("debug"):
		skip()


func _get_android_libraries(_platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
	if not debug or _aab:
		return PackedStringArray()
	if not FileAccess.file_exists("res://addons/" + LIBRARY):
		get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_WARNING, "Phone bot",
			"Debug APK has no screen recorder. Run plugins/phonebot/android/build_plugin.sh.")
		return PackedStringArray()
	return PackedStringArray([LIBRARY])
