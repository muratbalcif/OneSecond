extends SceneTree

class NullStorage extends OnlineSecureStorage:
	func write_refresh_token(_token: String) -> void:
		pass


## In-memory stand-in for the on-disk refresh token (survives "restarts" of OnlineAuth).
class MemoryStorage extends OnlineSecureStorage:
	var saved: String = ""

	func read_refresh_token() -> String:
		return saved

	func write_refresh_token(token: String) -> void:
		saved = token

	func clear_refresh_token() -> void:
		saved = ""


var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check(ResourceLoader.exists("res://scenes/auth.tscn"), "auth scene exists")
	_check(ResourceLoader.exists("res://ui/auth/auth_screen.gd"), "auth screen script exists")
	_check(ResourceLoader.exists("res://ui/auth/auth_widgets.gd"), "auth widgets script exists")
	_check(ResourceLoader.exists("res://services/online/secure_storage_adapter.gd"), "secure storage adapter exists")

	var router: String = FileAccess.get_file_as_string("res://services/scene_router.gd")
	_check(router.contains('AUTH_PATH: String = "res://scenes/auth.tscn"'), "router exposes auth path")
	_check(router.contains("func auth("), "router exposes auth()")

	var auth_api: String = FileAccess.get_file_as_string("res://services/online/online_auth.gd")
	_check(auth_api.contains("func sign_in_with_custom_token"), "OnlineAuth supports custom tokens")
	_custom_token_reply()

	var online_api: String = FileAccess.get_file_as_string("res://services/online/online_service.gd")
	for method: String in [
		"register_username", "login_username", "guest_upgrade",
		"reset_password_with_recovery", "run_cloud_sync", "clear_local_account_cache",
	]:
		_check(online_api.contains("func %s" % method), "OnlineService %s" % method)

	var economy: String = FileAccess.get_file_as_string("res://services/monetization/monetization_service.gd")
	_check(economy.contains("func refresh_online_economy"), "economy refresh after login")

	var locale: String = TranslationServer.get_locale()
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for key: String in [
			"OS28_SIGN_IN", "OS28_CREATE_ACCOUNT", "OS28_CONTINUE_GUEST", "OS28_RECOVERY_WARN",
			"OS28_SWITCH_HINT", "OS28_ACCOUNT_SETTINGS", "OS28_ERR_INVALID_CREDENTIALS",
			"OS28_PROGRESS_SIGN_IN", "OS28_PROGRESS_REGISTER",
		]:
			_check(tr(key) != key, "%s translates %s" % [language, key])
	TranslationServer.set_locale(locale)

	var source: String = FileAccess.get_file_as_string("res://ui/auth/auth_screen.gd")
	_check(source.contains("_sign_in"), "auth screen has sign-in page")
	_check(source.contains("_register"), "auth screen has register page")
	_check(source.contains("_upgrade"), "auth screen has guest upgrade page")
	_check(source.contains("_recovery_code"), "auth screen has recovery page")
	_check(source.contains("_switch_confirm"), "auth screen has account switch page")
	_check(source.contains("_sync_progress"), "auth screen has sync progress page")
	_check(not source.contains("password123"), "auth screen does not hardcode passwords")

	print("OS-28 auth: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: %s" % label)
	else:
		print("PASS: %s" % label)


## Firebase signInWithCustomToken replies without localId; the uid must come from the ID token.
func _custom_token_reply() -> void:
	var claims: String = Marshalls.utf8_to_base64(JSON.stringify({"user_id": "uid-42", "sub": "uid-42"}))
	claims = claims.replace("+", "-").replace("/", "_").trim_suffix("=").trim_suffix("=")
	var id_token: String = "e30.%s.sig" % claims
	_check(OnlineAuth.uid_from_id_token(id_token) == "uid-42", "uid is read from a Firebase ID token")
	_check(OnlineAuth.uid_from_id_token("not-a-jwt").is_empty(), "malformed ID token yields no uid")
	var auth := OnlineAuth.new()
	auth.storage = NullStorage.new()
	var reply := OnlineHttp.Reply.new()
	reply.status = 200
	reply.code = ""
	reply.data = {"idToken": id_token, "refreshToken": "refresh", "expiresIn": "3600", "isNewUser": false}
	_check(auth.call("_take", reply, 0) and auth.uid == "uid-42",
		"custom token exchange without localId signs in %s" % auth.error_code)
	auth.free()
	_session_restore(reply)


## The login must survive an app restart: the refresh token stays stored until sign-out.
func _session_restore(reply: OnlineHttp.Reply) -> void:
	var disk := MemoryStorage.new()
	var first := OnlineAuth.new()
	first.storage = disk
	_check(not first.has_stored_session(), "a fresh install has no stored session to restore")
	first.call("_take", reply, 0)
	first.free()
	var relaunched := OnlineAuth.new()
	relaunched.storage = disk
	_check(relaunched.has_stored_session(), "after a restart the stored session is found")
	relaunched.sign_out()
	_check(not relaunched.has_stored_session() and disk.saved.is_empty(), "sign out removes the stored session")
	relaunched.free()
	var service: String = FileAccess.get_file_as_string("res://services/online/online_service.gd")
	_check(service.contains("restore_session.call_deferred()") and service.contains("_auth.has_stored_session()"),
		"launch restores the stored session after config discovery")
