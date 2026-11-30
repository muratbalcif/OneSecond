class_name OnlineSecureStorage
extends RefCounted

# The verified platform plugin can replace this interface without changing auth.
# With no secure plugin available, credentials are retained in memory only.
func read_refresh_token() -> String:
	return ""


func write_refresh_token(_token: String) -> void:
	pass


func clear_refresh_token() -> void:
	pass
