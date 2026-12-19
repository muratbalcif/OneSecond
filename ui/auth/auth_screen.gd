extends SafeScreen

## Username authentication flow (OS-28). Visual language matches Reflex Rush auth mockup.

@export var page: StringName = &"sign_in"

var _body: VBoxContainer
var _status: Label
var _generation: int
var _pending_recovery: String = ""
var _switch_username: String = ""
var _switch_password: String = ""
var _progress: AuthProgressDialog
var _dialog: SettingsDialog


func _ready() -> void:
	super()
	GameModesKit.neon_background(self)
	content.add_theme_constant_override("separation", ArenaPremiumTheme.px(10))
	AuthWidgets.header_bar(content, handle_back, SceneRouter.menu)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	content.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", ArenaPremiumTheme.px(12))
	scroll.add_child(_body)
	_progress = AuthProgressDialog.new()
	add_child(_progress)
	OnlineService.changed.connect(_on_online_changed)
	_open(page)


func handle_back() -> void:
	# Keep the request's screen while it is in flight.
	if _progress != null and _progress.visible:
		return
	if is_instance_valid(_dialog):
		_dialog.close()
		return
	# Register / recovery pages step back to Sign In before leaving the screen.
	if page in [&"register", &"reset"]:
		_open(&"sign_in")
		return
	super()


func _apply_safe_rect(safe: Rect2, bounds: Rect2) -> void:
	super(safe, bounds)
	var side: int = ArenaPremiumTheme.px(16)
	_margin.add_theme_constant_override("margin_left", side + ceili(maxf(0, safe.position.x)))
	_margin.add_theme_constant_override("margin_right", side + ceili(maxf(0, bounds.end.x - safe.end.x)))
	_margin.add_theme_constant_override("margin_top", ArenaPremiumTheme.px(8) + ceili(maxf(0, safe.position.y)))


## Status line under the title: hidden for the neutral connection states, shown for progress and connection problems.
func _say(key: String) -> void:
	_status.text = key
	_status.visible = not key.is_empty() and key not in ["OS28_SIGNED_OUT", "OS10_ONLINE", "OS28_AUTHENTICATED",
		"OS28_GUEST"]


## Result of the player's own action, as a popup with one button.
func _warn(key: String, reason: String = "") -> void:
	_say(OnlineService.status_key())
	if key == "OS28_ERR_USERNAME_TAKEN":
		# The check mark only means the format is valid; it must not contradict the popup.
		for mark: Node in _body.find_children("Valid", "", true, false):
			mark.queue_free()
	# Closes the phone keyboard so it cannot cover the popup.
	get_viewport().gui_release_focus()
	if is_instance_valid(_dialog):
		_dialog.close()
	_dialog = SettingsDialog.new(key)
	if not reason.is_empty():
		_dialog.message(reason)
	_dialog.button("OS45_GOT_IT", true, _dialog.close)
	add_child(_dialog)


func _active_destination() -> int:
	return 3


func _on_online_changed() -> void:
	if _status != null:
		_say(OnlineService.status_key())


func _open(section: StringName) -> void:
	_generation += 1
	page = section
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	# Without the brand the longer forms stay above the phone keyboard.
	if section not in [&"register", &"upgrade", &"reset"]:
		AuthWidgets.brand(_body)
	_status = AuthWidgets.status_label(_body)
	_say(OnlineService.status_key())
	match section:
		&"register": _register()
		&"upgrade": _upgrade()
		&"recovery_code": _recovery_code()
		&"reset": _reset()
		&"settings": _settings()
		&"change_password": _change_password()
		&"switch_confirm": _switch_confirm()
		&"sync": _sync_progress()
		_: _sign_in()
	# The status line sits right under the hint.
	_body.move_child(_status, _body.get_node("Hint").get_index())


func _sign_in() -> void:
	AuthWidgets.title_block(_body, "OS28_SIGN_IN_TITLE", "OS28_SIGN_IN_HINT")
	var user := AuthWidgets.labeled_field(_body, "OS28_USERNAME", "OS28_USERNAME", 20, &"profile")
	var password_field := AuthWidgets.labeled_field(_body, "OS28_PASSWORD", "OS28_PASSWORD", 128, &"settings", true)
	AuthWidgets.attach_toggle(password_field["trailing"], password_field["field"])
	if OnlineService.enabled("FEATURE_ACCOUNT_RECOVERY"):
		AuthWidgets.link(_body, "OS28_FORGOT_PASSWORD", _open.bind(&"reset"))
	AuthWidgets.primary_button(_body, "OS28_SIGN_IN", &"play", func() -> void:
		await _do_login(user["field"].text, password_field["field"].text))
	AuthWidgets.or_divider(_body)
	if OnlineService.enabled("FEATURE_USERNAME_AUTH"):
		AuthWidgets.outline_button(_body, "OS28_CREATE_ACCOUNT", &"profile", _open.bind(&"register"))
	AuthWidgets.outline_button(_body, "OS28_CONTINUE_GUEST", &"challenges", _continue_guest)


func _register() -> void:
	AuthWidgets.title_block(_body, "OS28_CREATE_ACCOUNT", "OS28_REGISTER_HINT")
	var user := AuthWidgets.labeled_field(_body, "OS28_USERNAME", "OS28_USERNAME", 20, &"profile")
	var email: LineEdit = _email_field()
	var password_field := AuthWidgets.labeled_field(_body, "OS28_PASSWORD", "OS28_PASSWORD", 128, &"settings", true)
	AuthWidgets.attach_toggle(password_field["trailing"], password_field["field"])
	var confirm := AuthWidgets.labeled_field(_body, "OS28_CONFIRM_PASSWORD", "OS28_CONFIRM_PASSWORD", 128, &"settings", true)
	AuthWidgets.attach_toggle(confirm["trailing"], confirm["field"])
	var meter: Dictionary = AuthWidgets.strength_meter(_body)
	password_field["field"].text_changed.connect(func(value: String) -> void:
		AuthWidgets.update_strength(meter, value)
		_sync_username_mark(user))
	user["field"].text_changed.connect(func(_value: String) -> void:
		_sync_username_mark(user))
	AuthWidgets.tip_card(_body, "OS28_RECOVERY_TIP")
	AuthWidgets.primary_button(_body, "OS28_CREATE_ACCOUNT", &"profile", func() -> void:
		await _do_register(user["field"].text, password_field["field"].text, confirm["field"].text, _text_of(email)))
	AuthWidgets.or_divider(_body)
	AuthWidgets.outline_button(_body, "OS28_SIGN_IN", &"play", _open.bind(&"sign_in"))
	AuthWidgets.outline_button(_body, "OS28_CONTINUE_GUEST", &"challenges", _continue_guest)


## Optional recovery address while creating an account; null while the feature is off.
func _email_field() -> LineEdit:
	if not OnlineService.recovery_email_enabled():
		return null
	var field: LineEdit = AuthWidgets.labeled_field(_body, "OS52_EMAIL_OPTIONAL", "OS52_EMAIL_OPTIONAL", 254, &"envelope")["field"]
	field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	return field


func _text_of(field: LineEdit) -> String:
	return field.text.strip_edges() if field != null else ""


func _upgrade() -> void:
	AuthWidgets.title_block(_body, "OS28_UPGRADE_TITLE", "OS28_UPGRADE_HINT")
	var user := AuthWidgets.labeled_field(_body, "OS28_USERNAME", "OS28_USERNAME", 20, &"profile")
	var email: LineEdit = _email_field()
	var password_field := AuthWidgets.labeled_field(_body, "OS28_PASSWORD", "OS28_PASSWORD", 128, &"settings", true)
	AuthWidgets.attach_toggle(password_field["trailing"], password_field["field"])
	var confirm := AuthWidgets.labeled_field(_body, "OS28_CONFIRM_PASSWORD", "OS28_CONFIRM_PASSWORD", 128, &"settings", true)
	AuthWidgets.attach_toggle(confirm["trailing"], confirm["field"])
	var meter: Dictionary = AuthWidgets.strength_meter(_body)
	password_field["field"].text_changed.connect(func(value: String) -> void:
		AuthWidgets.update_strength(meter, value))
	AuthWidgets.tip_card(_body, "OS28_RECOVERY_TIP")
	AuthWidgets.primary_button(_body, "OS28_UPGRADE", &"profile", func() -> void:
		await _do_upgrade(user["field"].text, password_field["field"].text, confirm["field"].text, _text_of(email)))
	AuthWidgets.outline_button(_body, "ACTION_BACK", &"back", _open.bind(&"settings"))


func _reset() -> void:
	AuthWidgets.title_block(_body, "OS28_RESET_TITLE", "OS28_RESET_HINT")
	var user := AuthWidgets.labeled_field(_body, "OS28_USERNAME", "OS28_USERNAME", 20, &"profile")
	var recovery := AuthWidgets.labeled_field(_body, "OS28_RECOVERY_CODE", "OS28_RECOVERY_CODE", 32, &"warning")
	if OnlineService.recovery_email_enabled():
		AuthWidgets.link(_body, "OS52_EMAIL_ME_LINK", func() -> void: await _do_request_reset(user["field"].text))
	var password_field := AuthWidgets.labeled_field(_body, "OS28_NEW_PASSWORD", "OS28_NEW_PASSWORD", 128, &"settings", true)
	AuthWidgets.attach_toggle(password_field["trailing"], password_field["field"])
	var meter: Dictionary = AuthWidgets.strength_meter(_body)
	password_field["field"].text_changed.connect(func(value: String) -> void:
		AuthWidgets.update_strength(meter, value))
	AuthWidgets.tip_card(_body, "OS28_RECOVERY_WARN")
	AuthWidgets.primary_button(_body, "OS28_RESET_PASSWORD", &"restart", func() -> void:
		await _do_reset(user["field"].text, recovery["field"].text, password_field["field"].text))
	AuthWidgets.or_divider(_body)
	AuthWidgets.outline_button(_body, "OS28_SIGN_IN", &"play", _open.bind(&"sign_in"))


func _recovery_code() -> void:
	AuthWidgets.title_block(_body, "OS28_RECOVERY_TITLE", "OS28_RECOVERY_WARN")
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", AuthWidgets.panel(AuthWidgets.SURFACE, AuthWidgets.MINT,
		ArenaPremiumTheme.px(16), ArenaPremiumTheme.px(16)))
	_body.add_child(card)
	var code := Label.new()
	code.text = _pending_recovery
	code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code.autowrap_mode = TextServer.AUTOWRAP_OFF
	code.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(26))
	code.add_theme_color_override("font_color", AuthWidgets.MINT)
	card.add_child(code)
	AuthWidgets.primary_button(_body, "OS28_COPY_RECOVERY", &"check", func() -> void:
		DisplayServer.clipboard_set(_pending_recovery)
		_warn("OS28_RECOVERY_COPIED"))
	AuthWidgets.outline_button(_body, "OS28_RECOVERY_SAVED", &"play", func() -> void:
		_pending_recovery = ""
		_open(&"sync"))


func _settings() -> void:
	AuthWidgets.title_block(_body, "OS28_ACCOUNT_SETTINGS", "OS28_SIGN_IN_HINT")
	if OnlineService.player.is_empty():
		AuthWidgets.primary_button(_body, "OS28_SIGN_IN", &"play", _open.bind(&"sign_in"))
		return
	var username: String = OnlineService.account_name()
	if username.is_empty():
		ProgressionWidgets.text(_body, "OS28_GUEST", DesignTokens.BODY, AuthWidgets.TEXT_DIM)
		if OnlineService.enabled("FEATURE_GUEST_ACCOUNT_UPGRADE"):
			AuthWidgets.primary_button(_body, "OS28_UPGRADE", &"profile", _open.bind(&"upgrade"))
	else:
		ProgressionWidgets.text(_body, tr("OS28_USERNAME_VALUE") % username, DesignTokens.BODY, AuthWidgets.MINT)
		AuthWidgets.outline_button(_body, "OS28_CHANGE_PASSWORD", &"settings", _open.bind(&"change_password"))
		if OnlineService.enabled("FEATURE_ACCOUNT_RECOVERY"):
			var password := AuthWidgets.labeled_field(_body, "OS28_PASSWORD", "OS28_PASSWORD", 128, &"settings", true)
			AuthWidgets.attach_toggle(password["trailing"], password["field"])
			AuthWidgets.outline_button(_body, "OS28_REGENERATE_RECOVERY", &"restart", func() -> void:
				await _do_regenerate(password["field"].text))
		var logout := AuthWidgets.labeled_field(_body, "OS28_PASSWORD", "OS28_PASSWORD", 128, &"settings", true)
		AuthWidgets.attach_toggle(logout["trailing"], logout["field"])
		AuthWidgets.outline_button(_body, "OS28_LOGOUT_ALL", &"close", func() -> void:
			await _do_logout_all(logout["field"].text))
	AuthWidgets.outline_button(_body, "OS10_SIGN_OUT", &"close", func() -> void:
		OnlineService.sign_out()
		_open(&"sign_in"))
	AuthWidgets.outline_button(_body, "OS10_CLOUD_SYNC", &"restart", _open.bind(&"sync"))


func _change_password() -> void:
	AuthWidgets.title_block(_body, "OS28_CHANGE_PASSWORD", "OS28_RESET_HINT")
	var current := AuthWidgets.labeled_field(_body, "OS28_CURRENT_PASSWORD", "OS28_CURRENT_PASSWORD", 128, &"settings", true)
	AuthWidgets.attach_toggle(current["trailing"], current["field"])
	var next := AuthWidgets.labeled_field(_body, "OS28_NEW_PASSWORD", "OS28_NEW_PASSWORD", 128, &"settings", true)
	AuthWidgets.attach_toggle(next["trailing"], next["field"])
	var confirm := AuthWidgets.labeled_field(_body, "OS28_CONFIRM_PASSWORD", "OS28_CONFIRM_PASSWORD", 128, &"settings", true)
	AuthWidgets.attach_toggle(confirm["trailing"], confirm["field"])
	var meter: Dictionary = AuthWidgets.strength_meter(_body)
	next["field"].text_changed.connect(func(value: String) -> void:
		AuthWidgets.update_strength(meter, value))
	AuthWidgets.primary_button(_body, "OS28_CHANGE_PASSWORD", &"check", func() -> void:
		await _do_change_password(current["field"].text, next["field"].text, confirm["field"].text))
	AuthWidgets.outline_button(_body, "ACTION_BACK", &"back", _open.bind(&"settings"))


func _switch_confirm() -> void:
	AuthWidgets.title_block(_body, "OS28_SWITCH_TITLE", "OS28_SWITCH_HINT")
	AuthWidgets.tip_card(_body, "OS28_SWITCH_HINT")
	AuthWidgets.primary_button(_body, "OS28_SWITCH_CONFIRM", &"play", func() -> void:
		await _finish_switch_login())
	AuthWidgets.outline_button(_body, "OS28_SWITCH_CANCEL", &"back", func() -> void:
		_switch_username = ""
		_switch_password = ""
		_open(&"sign_in"))


func _sync_progress() -> void:
	AuthWidgets.title_block(_body, "OS28_SYNC_TITLE", "OS28_SYNC_PENDING")
	var key: String = "OS28_SYNC_PENDING" if OnlineService.sync_status == "pending" \
		else ("OS28_SYNC_DONE" if OnlineService.sync_status == "completed" or OnlineService.sync_status.is_empty() \
		else "OS28_SYNC_FAILED")
	ProgressionWidgets.text(_body, key, DesignTokens.BODY, AuthWidgets.TEXT_DIM)
	if OnlineService.enabled("FEATURE_CLOUD_SYNC") and OnlineService.sync_status != "pending":
		AuthWidgets.outline_button(_body, "OS10_CLOUD_SYNC", &"restart", func() -> void:
			await OnlineService.run_cloud_sync()
			if is_instance_valid(self):
				_open(&"sync"))
	AuthWidgets.primary_button(_body, "OS28_CONTINUE", &"home", SceneRouter.menu)


func _sync_username_mark(user: Dictionary) -> void:
	var field: LineEdit = user["field"]
	var trailing: Control = user["trailing"]
	if _client_username_ok(field.text):
		AuthWidgets.attach_valid_mark(trailing)
	else:
		for child: Node in trailing.get_children():
			child.queue_free()


func _validate_passwords(password: String, confirm: String) -> String:
	if password.length() < 6:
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
	if not _client_username_ok(username) or password.length() < 6:
		_warn("OS28_ERR_INVALID_CREDENTIALS")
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
	_say("OS28_AUTHENTICATING")
	_progress.show_progress("OS28_PROGRESS_SIGN_IN")
	var result: Dictionary = await OnlineService.login_username(username, password)
	_progress.hide_progress()
	if generation != _generation:
		return
	if not result.get("ok", false):
		_warn(_error_key(str(result.get("code", ""))))
		return
	_open(&"sync")


func _do_register(username: String, password: String, confirm: String, email: String = "") -> void:
	var mismatch: String = _validate_passwords(password, confirm)
	if not mismatch.is_empty():
		_warn(mismatch)
		return
	if not _client_username_ok(username):
		_warn("OS28_ERR_INVALID_USERNAME")
		return
	if not email.is_empty() and not AuthWidgets.email_ok(email):
		_warn("OS52_ERR_EMAIL")
		return
	var generation: int = _generation
	_say("OS28_AUTHENTICATING")
	_progress.show_progress("OS28_PROGRESS_REGISTER")
	var result: Dictionary = await OnlineService.register_username(username.strip_edges(), password)
	_progress.hide_progress()
	if generation != _generation:
		return
	if not result.get("ok", false):
		_warn(_error_key(str(result.get("code", ""))))
		return
	_pending_recovery = str(result.get("recovery_code", ""))
	_open(&"recovery_code" if not _pending_recovery.is_empty() else &"sync")
	await _add_email(email, password)


func _do_upgrade(username: String, password: String, confirm: String, email: String = "") -> void:
	var mismatch: String = _validate_passwords(password, confirm)
	if not mismatch.is_empty():
		_warn(mismatch)
		return
	if not _client_username_ok(username):
		_warn("OS28_ERR_INVALID_USERNAME")
		return
	if not email.is_empty() and not AuthWidgets.email_ok(email):
		_warn("OS52_ERR_EMAIL")
		return
	var generation: int = _generation
	_progress.show_progress("OS28_PROGRESS_REGISTER")
	var result: Dictionary = await OnlineService.guest_upgrade(username.strip_edges(), password)
	_progress.hide_progress()
	if generation != _generation:
		return
	if not result.get("ok", false):
		_warn(_error_key(str(result.get("code", ""))))
		return
	_pending_recovery = str(result.get("recovery_code", ""))
	_open(&"recovery_code" if not _pending_recovery.is_empty() else &"settings")
	await _add_email(email, password)


## The account already exists here, so a failed email never blocks it; it can be added later in Settings.
func _add_email(email: String, password: String) -> void:
	if email.is_empty():
		return
	var generation: int = _generation
	_progress.show_progress("OS52_SENDING")
	var code: String = await OnlineService.add_recovery_email(email, password)
	_progress.hide_progress()
	if generation != _generation:
		return
	if code.is_empty():
		_warn("OS52_SIGNUP_LINK_SENT")
	else:
		_warn("OS52_SIGNUP_EMAIL_FAILED", "OS52_ERR_EMAIL" if code == "INVALID_REQUEST" else _error_key(code))


func _do_request_reset(username: String) -> void:
	if not _client_username_ok(username):
		_warn("OS28_ERR_INVALID_USERNAME")
		return
	var generation: int = _generation
	_progress.show_progress("OS52_SENDING")
	var code: String = await OnlineService.request_password_reset(username)
	_progress.hide_progress()
	if generation != _generation:
		return
	if code.is_empty():
		# The new password is chosen on the linked page; the player then signs in with it.
		_open(&"sign_in")
	_warn("OS52_RESET_SENT" if code.is_empty() else _error_key(code))


func _do_reset(username: String, recovery: String, password: String) -> void:
	if password.length() < 6 or not _client_username_ok(username) or recovery.strip_edges().is_empty():
		_warn("OS28_ERR_INVALID_CREDENTIALS")
		return
	var generation: int = _generation
	var result: Dictionary = await OnlineService.reset_password_with_recovery(
		username.strip_edges(), recovery.strip_edges(), password)
	if generation != _generation:
		return
	if not result.get("ok", false):
		_warn(_error_key(str(result.get("code", ""))))
		return
	_pending_recovery = str(result.get("recovery_code", ""))
	_open(&"recovery_code" if not _pending_recovery.is_empty() else &"sync")


func _do_change_password(current: String, next: String, confirm: String) -> void:
	var mismatch: String = _validate_passwords(next, confirm)
	if not mismatch.is_empty():
		_warn(mismatch)
		return
	var generation: int = _generation
	var result: Dictionary = await OnlineService.change_password(current, next)
	if generation != _generation:
		return
	_warn("OS28_PASSWORD_CHANGED" if result.get("ok", false) else _error_key(str(result.get("code", ""))))
	if result.get("ok", false):
		_open(&"settings")


func _do_regenerate(password: String) -> void:
	var generation: int = _generation
	var result: Dictionary = await OnlineService.regenerate_recovery_code(password)
	if generation != _generation:
		return
	if not result.get("ok", false):
		_warn(_error_key(str(result.get("code", ""))))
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
		_warn(_error_key(str(result.get("code", ""))))


static func _error_key(code: String) -> String:
	match code:
		"INVALID_CREDENTIALS", "UNAUTHORIZED": return "OS28_ERR_INVALID_CREDENTIALS"
		"USERNAME_TAKEN", "USERNAME_UNAVAILABLE": return "OS28_ERR_USERNAME_TAKEN"
		"INVALID_USERNAME": return "OS28_ERR_INVALID_USERNAME"
		"INVALID_PASSWORD", "WEAK_PASSWORD": return "OS28_ERR_PASSWORD_SHORT"
		"INVALID_REQUEST": return "OS28_ERR_INVALID_REQUEST"
		"ACCOUNT_ALREADY_LINKED": return "OS28_ERR_ALREADY_LINKED"
		"FEATURE_DISABLED": return "OS10_DISABLED"
		"OFFLINE", "NETWORK_ERROR": return "OS28_NETWORK_UNAVAILABLE"
		"SESSION_REVOKED": return "OS10_SESSION_EXPIRED"
		"PLAYER_SUSPENDED": return "OS43_ERR_ACCOUNT_SUSPENDED"
		"AUTH_FAILED", "INVALID_TOKEN", "AUTH_CONFIG_MISSING": return "OS28_ERR_AUTH_FAILED"
		"EMAIL_IN_USE": return "OS52_ERR_IN_USE"
		"EMAIL_UNAVAILABLE": return "OS52_ERR_SEND"
		"RATE_LIMITED": return "OS52_ERR_RATE_LIMITED"
		"BUSY": return "OS28_AUTHENTICATING"
	return "OS10_REQUEST_FAILED"
