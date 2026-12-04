extends SafeScreen

## Username authentication flow (OS-28). Pages: sign_in, register, upgrade, forgot,
## recovery_code, reset, settings, change_password, switch_confirm, sync.

@export var page: StringName = &"sign_in"

var _body: VBoxContainer
var _status: Label
var _generation: int
var _password_visible: bool = false
var _pending_recovery: String = ""
var _switch_username: String = ""
var _switch_password: String = ""


func _ready() -> void:
	super()
	button("ACTION_MENU", SceneRouter.menu)
	_status = label("", DesignTokens.CAPTION, DesignTokens.ACCENT)
	OnlineService.changed.connect(_on_online_changed)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	content.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 16)
	scroll.add_child(_body)
	_open(page)


func _on_online_changed() -> void:
	if _status != null:
		_status.text = OnlineService.status_key()


func _open(section: StringName) -> void:
	_generation += 1
	page = section
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_status.text = OnlineService.status_key()
	match section:
		&"register": _register()
		&"upgrade": _upgrade()
		&"forgot": _forgot()
		&"recovery_code": _recovery_code()
		&"reset": _reset()
		&"settings": _settings()
		&"change_password": _change_password()
		&"switch_confirm": _switch_confirm()
		&"sync": _sync_progress()
		_: _sign_in()


func _sign_in() -> void:
	ProgressionWidgets.text(_body, "OS28_SIGN_IN_TITLE", DesignTokens.HEADING)
	ProgressionWidgets.text(_body, "OS28_SIGN_IN_HINT", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var username := _field("OS28_USERNAME", 20)
	var password := _secret("OS28_PASSWORD", 128)
	ProgressionWidgets.action(_body, "OS28_TOGGLE_PASSWORD", _toggle_password.bind(password))
	ProgressionWidgets.action(_body, "OS28_SIGN_IN", func() -> void:
		await _do_login(username.text, password.text), true)
	if OnlineService.enabled("FEATURE_ACCOUNT_RECOVERY"):
		ProgressionWidgets.action(_body, "OS28_FORGOT_PASSWORD", _open.bind(&"forgot"))
	if OnlineService.enabled("FEATURE_USERNAME_AUTH"):
		ProgressionWidgets.action(_body, "OS28_CREATE_ACCOUNT", _open.bind(&"register"))
	ProgressionWidgets.action(_body, "OS28_CONTINUE_GUEST", _continue_guest)


func _register() -> void:
	ProgressionWidgets.text(_body, "OS28_CREATE_ACCOUNT", DesignTokens.HEADING)
	ProgressionWidgets.text(_body, "OS28_REGISTER_HINT", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var username := _field("OS28_USERNAME", 20)
	var password := _secret("OS28_PASSWORD", 128)
	var confirm := _secret("OS28_CONFIRM_PASSWORD", 128)
	ProgressionWidgets.action(_body, "OS28_TOGGLE_PASSWORD", _toggle_password.bind(password))
	ProgressionWidgets.action(_body, "OS28_CREATE_ACCOUNT", func() -> void:
		await _do_register(username.text, password.text, confirm.text), true)
	ProgressionWidgets.action(_body, "OS28_SIGN_IN", _open.bind(&"sign_in"))
	ProgressionWidgets.action(_body, "OS28_CONTINUE_GUEST", _continue_guest)


func _upgrade() -> void:
	ProgressionWidgets.text(_body, "OS28_UPGRADE_TITLE", DesignTokens.HEADING)
	ProgressionWidgets.text(_body, "OS28_UPGRADE_HINT", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var username := _field("OS28_USERNAME", 20)
	var password := _secret("OS28_PASSWORD", 128)
	var confirm := _secret("OS28_CONFIRM_PASSWORD", 128)
	ProgressionWidgets.action(_body, "OS28_UPGRADE", func() -> void:
		await _do_upgrade(username.text, password.text, confirm.text), true)
	ProgressionWidgets.action(_body, "ACTION_BACK", _open.bind(&"settings"))


func _forgot() -> void:
	ProgressionWidgets.text(_body, "OS28_FORGOT_TITLE", DesignTokens.HEADING)
	ProgressionWidgets.text(_body, "OS28_FORGOT_HINT", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	ProgressionWidgets.action(_body, "OS28_RESET_PASSWORD", _open.bind(&"reset"), true)
	ProgressionWidgets.action(_body, "OS28_SIGN_IN", _open.bind(&"sign_in"))


func _reset() -> void:
	ProgressionWidgets.text(_body, "OS28_RESET_TITLE", DesignTokens.HEADING)
	ProgressionWidgets.text(_body, "OS28_RESET_HINT", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var username := _field("OS28_USERNAME", 20)
	var recovery := _field("OS28_RECOVERY_CODE", 32)
	var password := _secret("OS28_NEW_PASSWORD", 128)
	ProgressionWidgets.action(_body, "OS28_RESET_PASSWORD", func() -> void:
		await _do_reset(username.text, recovery.text, password.text), true)
	ProgressionWidgets.action(_body, "OS28_SIGN_IN", _open.bind(&"sign_in"))


func _recovery_code() -> void:
	ProgressionWidgets.text(_body, "OS28_RECOVERY_TITLE", DesignTokens.HEADING)
	ProgressionWidgets.text(_body, "OS28_RECOVERY_WARN", DesignTokens.CAPTION, DesignTokens.WARNING)
	var code := TextEdit.new()
	code.editable = false
	code.custom_minimum_size.y = 96
	code.text = _pending_recovery
	_body.add_child(code)
	ProgressionWidgets.action(_body, "OS28_COPY_RECOVERY", func() -> void:
		DisplayServer.clipboard_set(_pending_recovery)
		_status.text = "OS28_RECOVERY_COPIED")
	ProgressionWidgets.action(_body, "OS28_RECOVERY_SAVED", func() -> void:
		_pending_recovery = ""
		_open(&"sync"), true)


func _settings() -> void:
	ProgressionWidgets.text(_body, "OS28_ACCOUNT_SETTINGS", DesignTokens.HEADING)
	if OnlineService.player.is_empty():
		ProgressionWidgets.action(_body, "OS28_SIGN_IN", _open.bind(&"sign_in"), true)
		return
	var username: String = str(OnlineService.player.get("username", ""))
	if username.is_empty():
		ProgressionWidgets.text(_body, "OS28_GUEST")
		if OnlineService.enabled("FEATURE_GUEST_ACCOUNT_UPGRADE"):
			ProgressionWidgets.action(_body, "OS28_UPGRADE", _open.bind(&"upgrade"), true)
	else:
		ProgressionWidgets.text(_body, tr("OS28_USERNAME_VALUE") % username)
		ProgressionWidgets.action(_body, "OS28_CHANGE_PASSWORD", _open.bind(&"change_password"))
		if OnlineService.enabled("FEATURE_ACCOUNT_RECOVERY"):
			var password := _secret("OS28_PASSWORD", 128)
			ProgressionWidgets.action(_body, "OS28_REGENERATE_RECOVERY", func() -> void:
				await _do_regenerate(password.text))
		var logout_password := _secret("OS28_PASSWORD", 128)
		ProgressionWidgets.action(_body, "OS28_LOGOUT_ALL", func() -> void:
			await _do_logout_all(logout_password.text))
	ProgressionWidgets.action(_body, "OS10_SIGN_OUT", func() -> void:
		OnlineService.sign_out()
		_open(&"sign_in"))
	ProgressionWidgets.action(_body, "OS10_CLOUD_SYNC", _open.bind(&"sync"))


func _change_password() -> void:
	ProgressionWidgets.text(_body, "OS28_CHANGE_PASSWORD", DesignTokens.HEADING)
	var current := _secret("OS28_CURRENT_PASSWORD", 128)
	var next := _secret("OS28_NEW_PASSWORD", 128)
	var confirm := _secret("OS28_CONFIRM_PASSWORD", 128)
	ProgressionWidgets.action(_body, "OS28_CHANGE_PASSWORD", func() -> void:
		await _do_change_password(current.text, next.text, confirm.text), true)
	ProgressionWidgets.action(_body, "ACTION_BACK", _open.bind(&"settings"))


func _switch_confirm() -> void:
	ProgressionWidgets.text(_body, "OS28_SWITCH_TITLE", DesignTokens.HEADING)
	ProgressionWidgets.text(_body, "OS28_SWITCH_HINT", DesignTokens.CAPTION, DesignTokens.WARNING)
	ProgressionWidgets.action(_body, "OS28_SWITCH_CONFIRM", func() -> void:
		await _finish_switch_login(), true)
	ProgressionWidgets.action(_body, "OS28_SWITCH_CANCEL", func() -> void:
		_switch_username = ""
		_switch_password = ""
		_open(&"sign_in"))


func _sync_progress() -> void:
	ProgressionWidgets.text(_body, "OS28_SYNC_TITLE", DesignTokens.HEADING)
	var key: String = "OS28_SYNC_PENDING" if OnlineService.sync_status == "pending" \
		else ("OS28_SYNC_DONE" if OnlineService.sync_status == "completed" or OnlineService.sync_status.is_empty() \
		else "OS28_SYNC_FAILED")
	ProgressionWidgets.text(_body, key, DesignTokens.BODY, DesignTokens.TEXT_SECONDARY)
	if OnlineService.enabled("FEATURE_CLOUD_SYNC") and OnlineService.sync_status != "pending":
		ProgressionWidgets.action(_body, "OS10_CLOUD_SYNC", func() -> void:
			await OnlineService.run_cloud_sync()
			if is_instance_valid(self):
				_open(&"sync"))
	ProgressionWidgets.action(_body, "OS28_CONTINUE", SceneRouter.menu, true)


func _field(placeholder_key: String, max_length: int) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = placeholder_key
	field.max_length = max_length
	field.custom_minimum_size.y = DesignTokens.TOUCH
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(field)
	return field


func _secret(placeholder_key: String, max_length: int) -> LineEdit:
	var field := _field(placeholder_key, max_length)
	field.secret = not _password_visible
	return field


func _toggle_password(field: LineEdit) -> void:
	_password_visible = not _password_visible
	if is_instance_valid(field):
		field.secret = not _password_visible


func _validate_passwords(password: String, confirm: String) -> String:
	if password.length() < 12:
		return "OS28_ERR_PASSWORD_SHORT"
	if password != confirm:
		return "OS28_ERR_PASSWORD_MISMATCH"
	return ""


func _client_username_ok(username: String) -> bool:
	var trimmed: String = username.strip_edges()
	if trimmed != username or trimmed.length() < 3 or trimmed.length() > 20:
		return false
	var re := RegEx.new()
	re.compile("^[A-Za-z0-9_]+$")
	return re.search(trimmed) != null


func _continue_guest() -> void:
	var generation: int = _generation
	if OnlineService.player.is_empty():
		await OnlineService.sign_in()
	if generation == _generation:
		SceneRouter.menu()


func _do_login(username: String, password: String) -> void:
	if not _client_username_ok(username) or password.length() < 12:
		_status.text = "OS28_ERR_INVALID_CREDENTIALS"
		return
	if OnlineService.is_guest_session() and OnlineService.enabled("FEATURE_USERNAME_AUTH"):
		_switch_username = username.strip_edges()
		_switch_password = password
		_open(&"switch_confirm")
		return
	await _finish_login(username.strip_edges(), password)


func _finish_switch_login() -> void:
	var username: String = _switch_username
	var password: String = _switch_password
	_switch_username = ""
	_switch_password = ""
	OnlineService.clear_local_account_cache()
	OnlineService.sign_out()
	await _finish_login(username, password)


func _finish_login(username: String, password: String) -> void:
	var generation: int = _generation
	_status.text = "OS28_AUTHENTICATING"
	var result: Dictionary = await OnlineService.login_username(username, password)
	if generation != _generation:
		return
	if not result.get("ok", false):
		_status.text = _error_key(str(result.get("code", "")))
		return
	_open(&"sync")


func _do_register(username: String, password: String, confirm: String) -> void:
	var mismatch: String = _validate_passwords(password, confirm)
	if not mismatch.is_empty():
		_status.text = mismatch
		return
	if not _client_username_ok(username):
		_status.text = "OS28_ERR_INVALID_USERNAME"
		return
	var generation: int = _generation
	_status.text = "OS28_AUTHENTICATING"
	var result: Dictionary = await OnlineService.register_username(username.strip_edges(), password)
	if generation != _generation:
		return
	if not result.get("ok", false):
		_status.text = _error_key(str(result.get("code", "")))
		return
	_pending_recovery = str(result.get("recovery_code", ""))
	_open(&"recovery_code" if not _pending_recovery.is_empty() else &"sync")


func _do_upgrade(username: String, password: String, confirm: String) -> void:
	var mismatch: String = _validate_passwords(password, confirm)
	if not mismatch.is_empty():
		_status.text = mismatch
		return
	if not _client_username_ok(username):
		_status.text = "OS28_ERR_INVALID_USERNAME"
		return
	var generation: int = _generation
	var result: Dictionary = await OnlineService.guest_upgrade(username.strip_edges(), password)
	if generation != _generation:
		return
	if not result.get("ok", false):
		_status.text = _error_key(str(result.get("code", "")))
		return
	_pending_recovery = str(result.get("recovery_code", ""))
	_open(&"recovery_code" if not _pending_recovery.is_empty() else &"settings")


func _do_reset(username: String, recovery: String, password: String) -> void:
	if password.length() < 12 or not _client_username_ok(username) or recovery.strip_edges().is_empty():
		_status.text = "OS28_ERR_INVALID_CREDENTIALS"
		return
	var generation: int = _generation
	var result: Dictionary = await OnlineService.reset_password_with_recovery(
		username.strip_edges(), recovery.strip_edges(), password)
	if generation != _generation:
		return
	if not result.get("ok", false):
		_status.text = _error_key(str(result.get("code", "")))
		return
	_pending_recovery = str(result.get("recovery_code", ""))
	_open(&"recovery_code" if not _pending_recovery.is_empty() else &"sync")


func _do_change_password(current: String, next: String, confirm: String) -> void:
	var mismatch: String = _validate_passwords(next, confirm)
	if not mismatch.is_empty():
		_status.text = mismatch
		return
	var generation: int = _generation
	var result: Dictionary = await OnlineService.change_password(current, next)
	if generation != _generation:
		return
	_status.text = "OS28_PASSWORD_CHANGED" if result.get("ok", false) else _error_key(str(result.get("code", "")))
	if result.get("ok", false):
		_open(&"settings")


func _do_regenerate(password: String) -> void:
	var generation: int = _generation
	var result: Dictionary = await OnlineService.regenerate_recovery_code(password)
	if generation != _generation:
		return
	if not result.get("ok", false):
		_status.text = _error_key(str(result.get("code", "")))
		return
	_pending_recovery = str(result.get("recovery_code", ""))
	_open(&"recovery_code")


func _do_logout_all(password: String) -> void:
	var generation: int = _generation
	var result: Dictionary = await OnlineService.logout_all_devices(password)
	if generation != _generation:
		return
	if result.get("ok", false):
		_open(&"sign_in")
	else:
		_status.text = _error_key(str(result.get("code", "")))


static func _error_key(code: String) -> String:
	match code:
		"INVALID_CREDENTIALS", "UNAUTHORIZED": return "OS28_ERR_INVALID_CREDENTIALS"
		"USERNAME_TAKEN", "USERNAME_UNAVAILABLE": return "OS28_ERR_USERNAME_TAKEN"
		"INVALID_USERNAME": return "OS28_ERR_INVALID_USERNAME"
		"INVALID_PASSWORD", "WEAK_PASSWORD": return "OS28_ERR_PASSWORD_SHORT"
		"ACCOUNT_ALREADY_LINKED": return "OS28_ERR_ALREADY_LINKED"
		"FEATURE_DISABLED": return "OS10_DISABLED"
		"OFFLINE", "NETWORK_ERROR": return "OS28_NETWORK_UNAVAILABLE"
		"SESSION_REVOKED": return "OS10_SESSION_EXPIRED"
	return "OS10_REQUEST_FAILED"
