class_name OnlineSecureStorage
extends RefCounted

## Platform Keystore/Keychain plugins can replace this adapter.
## Fallback persists an obfuscated refresh token under user:// for cross-launch sessions.

const PATH: String = "user://.rr_auth_v1.bin"


func read_refresh_token() -> String:
	if not FileAccess.file_exists(PATH):
		return ""
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file == null:
		return ""
	var packed: PackedByteArray = file.get_buffer(file.get_length())
	if packed.is_empty():
		return ""
	var decoded := _xor(packed)
	var text := decoded.get_string_from_utf8()
	return text if text.length() >= 20 and text.length() <= 4096 else ""


func write_refresh_token(token: String) -> void:
	if token.is_empty():
		clear_refresh_token()
		return
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_buffer(_xor(token.to_utf8_buffer()))


func clear_refresh_token() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func _xor(data: PackedByteArray) -> PackedByteArray:
	var key := ("rr|" + OS.get_unique_id() + "|auth").to_utf8_buffer()
	var out := PackedByteArray()
	out.resize(data.size())
	for index in data.size():
		out[index] = data[index] ^ key[index % key.size()]
	return out
