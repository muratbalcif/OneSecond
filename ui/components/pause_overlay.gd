class_name PauseOverlay
extends CenterContainer

signal resume_requested
signal restart_requested
signal menu_requested
signal sound_changed(enabled: bool)
signal haptics_changed(enabled: bool)

enum Action { NONE, RESTART, MENU }

var resume_button: Button
var restart_button: Button
var menu_button: Button
var confirm_button: Button
var cancel_button: Button
var _sound_button: Button
var _haptics_button: Button
var _details: Label
var _question: Label
var _actions: VBoxContainer
var _confirmation: VBoxContainer
var _pending: Action = Action.NONE


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var card := PanelContainer.new()
	card.theme_type_variation = &"OverlayCard"
	card.custom_minimum_size.x = 680
	add_child(card)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	card.add_child(body)
	var title: Label = _label(body, "ROUND_PAUSED", DesignTokens.TITLE)
	title.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	_details = _label(body, "", DesignTokens.BODY)
	_details.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)

	_actions = VBoxContainer.new()
	_actions.add_theme_constant_override("separation", 12)
	body.add_child(_actions)
	resume_button = _button(_actions, "ACTION_RESUME", &"play", true)
	resume_button.pressed.connect(func() -> void: resume_requested.emit())
	restart_button = _button(_actions, "ACTION_PAUSE_RESTART", &"restart")
	restart_button.pressed.connect(_ask.bind(Action.RESTART))
	menu_button = _button(_actions, "ACTION_MENU", &"home")
	menu_button.pressed.connect(_ask.bind(Action.MENU))

	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 12)
	_actions.add_child(controls)
	_sound_button = _button(controls, "SETTINGS_SOUND", &"sound")
	_sound_button.toggle_mode = true
	_sound_button.size_flags_horizontal = SIZE_EXPAND_FILL
	_sound_button.toggled.connect(func(value: bool) -> void: sound_changed.emit(value))
	_haptics_button = _button(controls, "SETTINGS_HAPTICS", &"vibration")
	_haptics_button.toggle_mode = true
	_haptics_button.size_flags_horizontal = SIZE_EXPAND_FILL
	_haptics_button.toggled.connect(func(value: bool) -> void: haptics_changed.emit(value))

	_confirmation = VBoxContainer.new()
	_confirmation.add_theme_constant_override("separation", 12)
	body.add_child(_confirmation)
	_question = _label(_confirmation, "", DesignTokens.BODY)
	_question.custom_minimum_size.y = 80
	confirm_button = _button(_confirmation, "ACTION_CONFIRM", &"check", true)
	confirm_button.pressed.connect(_commit)
	cancel_button = _button(_confirmation, "ACTION_CANCEL", &"close")
	cancel_button.pressed.connect(cancel_confirmation)
	_confirmation.hide()


func present(score: int, duration_ms: int, sound: bool, haptics: bool) -> void:
	_details.text = "%s  ·  %s" % [
		tr("SCORE_FORMAT") % score,
		tr("ROUND_DURATION") % tr(RoundDuration.label_key(duration_ms)),
	]
	_sound_button.set_pressed_no_signal(sound)
	_haptics_button.set_pressed_no_signal(haptics)
	if not visible:
		cancel_confirmation()
		show()
		resume_button.grab_focus()


func cancel_confirmation() -> void:
	_pending = Action.NONE
	_confirmation.hide()
	_actions.show()
	if is_visible_in_tree():
		resume_button.grab_focus()


func has_confirmation() -> bool:
	return _pending != Action.NONE


func _ask(action: Action) -> void:
	_pending = action
	_question.text = "CONFIRM_RESTART_RUN" if action == Action.RESTART else "CONFIRM_LEAVE_RUN"
	_actions.hide()
	_confirmation.show()
	cancel_button.grab_focus()


func _commit() -> void:
	var action: Action = _pending
	cancel_confirmation()
	if action == Action.RESTART:
		restart_requested.emit()
	elif action == Action.MENU:
		menu_requested.emit()


func _label(parent: Container, message: String, font_size: int) -> Label:
	var item := Label.new()
	item.text = message
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size", font_size)
	parent.add_child(item)
	return item


func _button(parent: Container, key: String, glyph: StringName, primary: bool = false) -> Button:
	var item := Button.new()
	item.text = key
	item.icon = ArcadeIcons.texture(glyph)
	item.expand_icon = true
	item.add_theme_constant_override("icon_max_width", 40)
	item.add_theme_font_size_override("font_size", DesignTokens.BODY)
	item.custom_minimum_size.y = DesignTokens.TOUCH
	if primary:
		item.theme_type_variation = &"PrimaryButton"
	parent.add_child(item)
	return item
