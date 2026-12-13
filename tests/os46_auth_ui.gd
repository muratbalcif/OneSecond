extends RefCounted

## Auth design parity: Sign In, Create Account, Account Recovery and Reset share the reference look — Main Menu
## pill bar, brand, neon pill fields, mint primary, outlined secondaries. Eye toggle, back to Sign In from the
## sub-pages, neutral status hidden, Profile tab selected, EN/TR, 360x640..tablet without horizontal spill.

const AUTH: String = "res://scenes/auth.tscn"
const PAGES: Dictionary = {&"sign_in": 2, &"register": 3, &"reset": 3}
const SIZES: Array[Vector2i] = [Vector2i(360, 640), Vector2i(390, 844), Vector2i(768, 1024)]
const FLAGS: Array[String] = ["FEATURE_ONLINE_AUTH", "FEATURE_USERNAME_AUTH", "FEATURE_ACCOUNT_RECOVERY"]

var _check: Callable
var _runner: Node
var _view: SubViewport


func run(runner: Node, check: Callable, _directory: String) -> void:
	_runner = runner
	_check = check
	var saved_features: Dictionary = OnlineService.features.duplicate()
	var saved_base: String = OnlineService.get("_base")
	var saved_locale: String = TranslationServer.get_locale()
	OnlineService.set("_base", "http://127.0.0.1:9")
	for flag: String in FLAGS:
		OnlineService.features[flag] = true
	TranslationServer.set_locale("en")
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2337)
	runner.add_child(_view)
	await _parity()
	await _behaviour()
	await _layouts()
	_view.queue_free()
	TranslationServer.set_locale(saved_locale)
	OnlineService.set("_base", saved_base)
	OnlineService.features = saved_features


func _parity() -> void:
	var problems: Array[String] = []
	for page: StringName in PAGES:
		var screen: Control = await _mount(page)
		for node_name: String in ["HeaderBar", "Brand", "Title", "Hint"]:
			if node_name == "Brand" and page != &"sign_in":
				continue
			if screen.find_child(node_name, true, false) == null:
				problems.append("%s: no %s" % [page, node_name])
		var fields: Array = screen.find_children("Field_*", "", true, false)
		if fields.size() != PAGES[page]:
			problems.append("%s: %d fields" % [page, fields.size()])
		if screen.find_children("Primary_*", "NeonButton", true, false).size() != 1:
			problems.append(page + ": primary")
		if screen.find_children("Outline_*", "NeonButton", true, false).is_empty():
			problems.append(page + ": outline buttons")
		if screen.find_child("Or", true, false) == null:
			problems.append(page + ": or divider")
		screen.queue_free()
		await _runner.get_tree().process_frame
	_check.call(problems.is_empty(), "sign in, register, recovery and reset share the same components %s" % [problems])


func _behaviour() -> void:
	var screen: Control = await _mount(&"register")
	var password := screen.find_child("Field_OS28_PASSWORD", true, false)
	var input := password.find_child("Input", true, false) as LineEdit
	(password.find_child("ShowPassword", true, false) as Button).pressed.emit()
	_check.call(not input.secret, "eye toggle reveals the password")
	var status := screen.find_child("Status", true, false) as Label
	screen.call("_say", "OS28_SIGNED_OUT")
	var neutral_hidden: bool = not status.visible
	_check.call(neutral_hidden, "neutral signed-out status hidden")
	var user := screen.find_child("Field_OS28_USERNAME", true, false).find_child("Input", true, false) as LineEdit
	user.text = "Mehmet"
	user.text_changed.emit(user.text)
	(screen.find_child("Primary_OS28_CREATE_ACCOUNT", true, false) as Button).pressed.emit()
	var popup := screen.find_child("SettingsDialog", true, false) as SettingsDialog
	_check.call(popup != null and (popup.body.get_node("Title") as Label).text == "OS28_ERR_PASSWORD_SHORT",
		"a form warning opens as a popup")
	screen.call("handle_back")
	await _runner.get_tree().process_frame
	_check.call(not is_instance_valid(popup) and screen.get("page") == &"register" and user.text == "Mehmet",
		"back closes the popup and keeps the form")
	screen.call("_warn", "OS28_ERR_USERNAME_TAKEN")
	screen.call("_warn", "OS28_ERR_USERNAME_TAKEN")
	await _runner.get_tree().process_frame
	_check.call(screen.find_children("*", "SettingsDialog", true, false).size() == 1
		and screen.find_child("Valid", true, false) == null, "one popup at a time; a taken username loses its check mark")
	screen.call("handle_back")
	await _runner.get_tree().process_frame
	var nav := screen.find_child("BottomNavigation", true, false) as ArcadeBottomNavigation
	_check.call(nav != null and nav.active_destination == 3, "auth keeps Profile selected")
	screen.call("handle_back")
	await _runner.get_tree().process_frame
	_check.call(screen.get("page") == &"sign_in" and screen.find_child("Link_OS28_FORGOT_PASSWORD", true, false) != null,
		"back from Create Account returns to Sign In with Forgot password")
	(screen.find_child("Link_OS28_FORGOT_PASSWORD", true, false) as Button).pressed.emit()
	for frame: int in range(4):
		await _runner.get_tree().process_frame
	var dead: Array[String] = []
	var fields: Array[Node] = screen.find_children("Field_*", "", true, false)
	for field: Node in fields:
		var edit := field.find_child("Input", true, false) as LineEdit
		var glyph := field.find_child("Glyph", true, false) as Control
		for target: Control in [edit, glyph]:
			edit.unedit()
			_tap(target.get_global_rect().get_center())
			if not edit.is_editing():
				dead.append("%s/%s" % [field.name, target.name])
	OnlineService.features["FEATURE_RECOVERY_EMAIL"] = false
	screen.call("_open", &"reset")
	var hidden: bool = screen.find_child("Link_OS52_EMAIL_ME_LINK", true, false) == null
	OnlineService.features["FEATURE_RECOVERY_EMAIL"] = true
	screen.call("_open", &"reset")
	screen.call("_open", &"register")
	var email := (screen.find_child("Field_OS52_EMAIL_OPTIONAL", true, false) as Node).find_child("Input", true, false) as LineEdit
	for entry: Array in [["OS28_USERNAME", "Mehmet"], ["OS28_PASSWORD", "secret1"], ["OS28_CONFIRM_PASSWORD", "secret1"]]:
		(screen.find_child("Field_" + entry[0], true, false).find_child("Input", true, false) as LineEdit).text = entry[1]
	email.text = "not an email"
	(screen.find_child("Primary_OS28_CREATE_ACCOUNT", true, false) as Button).pressed.emit()
	var refused := screen.find_child("SettingsDialog", true, false) as SettingsDialog
	_check.call(refused != null and (refused.body.get_node("Title") as Label).text == "OS52_ERR_EMAIL",
		"a mistyped sign-up email is caught before the account is created")
	screen.call("handle_back")
	await _runner.get_tree().process_frame
	await screen.call("_add_email", "ace@example.test", "secret1")
	var failed := screen.find_child("SettingsDialog", true, false) as SettingsDialog
	_check.call(failed != null and (failed.body.get_node("Title") as Label).text == "OS52_SIGNUP_EMAIL_FAILED",
		"a failed sign-up email says the account is ready and keeps going")
	screen.call("handle_back")
	await _runner.get_tree().process_frame
	screen.call("_open", &"reset")
	var email_link := screen.find_child("Link_OS52_EMAIL_ME_LINK", true, false) as Button
	if email_link != null:
		email_link.pressed.emit()
	var ask := screen.find_child("SettingsDialog", true, false) as SettingsDialog
	_check.call(hidden and ask != null and (ask.body.get_node("Title") as Label).text == "OS28_ERR_INVALID_USERNAME",
		"the emailed reset link is offered only when enabled and needs a username")
	_check.call(fields.size() == 3 and dead.is_empty(),
		"Forgot password opens the form and a tap anywhere in a field starts typing %s" % [dead])
	screen.queue_free()
	await _runner.get_tree().process_frame


func _tap(point: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = pressed
		_view.push_input(event, true)


func _layouts() -> void:
	var problems: Array[String] = []
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for logical: Vector2i in SIZES:
			_view.size = Vector2i(1080, roundi(1080.0 * logical.y / logical.x))
			for page: StringName in PAGES:
				var screen: Control = await _mount(page)
				var spill: Array[String] = []
				_overflow(screen, float(_view.size.x), spill)
				if not spill.is_empty():
					problems.append("%s %s %s %s" % [language, logical, page, spill])
				screen.queue_free()
				await _runner.get_tree().process_frame
	TranslationServer.set_locale("en")
	_check.call(problems.is_empty(), "auth pages fit EN/TR from 360x640 to tablet %s" % [problems])


func _mount(page: StringName) -> Control:
	var screen := (load(AUTH) as PackedScene).instantiate() as Control
	screen.set("page", page)
	_view.add_child(screen)
	for frame: int in range(4):
		await _runner.get_tree().process_frame
	return screen


func _overflow(node: Node, width: float, spill: Array[String]) -> void:
	if node is Control and (node as Control).is_visible_in_tree():
		var rect: Rect2 = (node as Control).get_global_rect()
		if rect.size.x > 0.0 and (rect.position.x < -1.0 or rect.end.x > width + 1.0):
			spill.append(String(node.name))
	for child: Node in node.get_children():
		_overflow(child, width, spill)
