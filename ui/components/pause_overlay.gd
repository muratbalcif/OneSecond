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


const INK: Color = Color("#0B1F1A")
const STATES: Array[String] = ["", "_hover", "_pressed", "_hover_pressed", "_focus", "_disabled"]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#1A1F38")
	style.border_color = Color(DesignTokens.PRIMARY, 0.45)
	style.set_border_width_all(3)
	style.set_corner_radius_all(48)
	style.set_content_margin_all(40)
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 40
	card.add_theme_stylebox_override("panel", style)
	card.custom_minimum_size.x = 860
	add_child(card)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 20)
	card.add_child(body)
	var title: Label = _label(body, "ROUND_PAUSED", 68)
	title.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	title.add_theme_font_override("font", _bold(title))
	_details = _label(body, "", 34)
	_details.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)

	_actions = VBoxContainer.new()
	_actions.add_theme_constant_override("separation", 16)
	body.add_child(_actions)
	resume_button = _button(_actions, "ACTION_RESUME", &"play", true)
	resume_button.pressed.connect(func() -> void: resume_requested.emit())
	restart_button = _button(_actions, "ACTION_PAUSE_RESTART", &"restart")
	restart_button.pressed.connect(_ask.bind(Action.RESTART))
	menu_button = _button(_actions, "ACTION_MENU", &"home")
	menu_button.pressed.connect(_ask.bind(Action.MENU))

	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 16)
	_actions.add_child(controls)
	_sound_button = _toggle(controls, "SETTINGS_SOUND", &"sound")
	_sound_button.toggled.connect(func(value: bool) -> void: sound_changed.emit(value))
	_haptics_button = _toggle(controls, "SETTINGS_HAPTICS", &"vibration")
	_haptics_button.toggled.connect(func(value: bool) -> void: haptics_changed.emit(value))

	_confirmation = VBoxContainer.new()
	_confirmation.add_theme_constant_override("separation", 16)
	body.add_child(_confirmation)
	_question = _label(_confirmation, "", 38)
	_question.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	_question.custom_minimum_size.y = 120
	confirm_button = _button(_confirmation, "ACTION_CONFIRM", &"check", true)
	confirm_button.pressed.connect(_commit)
	cancel_button = _button(_confirmation, "ACTION_CANCEL", &"close")
	cancel_button.pressed.connect(cancel_confirmation)
	_confirmation.hide()


## Dims the paused round behind the card.
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.07, 0.72))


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
	item.add_theme_constant_override("icon_max_width", 52 if primary else 44)
	item.add_theme_constant_override("h_separation", 18)
	item.add_theme_font_size_override("font_size", 48 if primary else 38)
	item.add_theme_font_override("font", _bold(item))
	item.custom_minimum_size.y = 168 if primary else 132
	item.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var ink: Color = INK if primary else DesignTokens.TEXT_PRIMARY
	for state: String in STATES:
		item.add_theme_color_override("font%s_color" % state, ink)
		item.add_theme_color_override("icon%s_color" % ("_normal" if state.is_empty() else state), ink)
	var fill: Color = Color("#5BEBB0") if primary else Color("#252B47")
	var edge: Color = Color("#B6FFE2") if primary else Color("#3A4366")
	item.add_theme_stylebox_override("focus", _focus_ring(84 if primary else 36))
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		var face := StyleBoxFlat.new()
		face.bg_color = fill.darkened(0.12) if state in [&"pressed", &"hover_pressed"] else fill
		face.border_color = edge
		face.set_border_width_all(3)
		face.set_corner_radius_all(84 if primary else 36)
		face.content_margin_left = 32
		face.content_margin_right = 32
		if primary:
			face.shadow_color = Color(0.36, 0.92, 0.69, 0.3)
			face.shadow_size = 24
		item.add_theme_stylebox_override(state, face)
	parent.add_child(item)
	return item


## On/off tile whose border and label colour show the current state.
func _toggle(parent: Container, key: String, glyph: StringName) -> Button:
	var item := Button.new()
	item.text = key
	item.toggle_mode = true
	item.icon = ArcadeIcons.texture(glyph)
	item.expand_icon = true
	item.add_theme_constant_override("icon_max_width", 44)
	item.add_theme_constant_override("h_separation", 14)
	item.add_theme_font_size_override("font_size", 36)
	item.add_theme_font_override("font", _bold(item))
	item.custom_minimum_size.y = 128
	item.size_flags_horizontal = SIZE_EXPAND_FILL
	item.alignment = HORIZONTAL_ALIGNMENT_CENTER
	for state: String in STATES:
		var on: bool = state.contains("pressed")
		var tone: Color = DesignTokens.PRIMARY if on else DesignTokens.TEXT_SECONDARY
		item.add_theme_color_override("font%s_color" % state, tone)
		item.add_theme_color_override("icon%s_color" % ("_normal" if state.is_empty() else state), tone)
	item.add_theme_stylebox_override("focus", _focus_ring(36))
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		var on: bool = state in [&"pressed", &"hover_pressed"]
		var face := StyleBoxFlat.new()
		face.bg_color = Color("#173B33") if on else Color("#1F2440")
		face.border_color = DesignTokens.PRIMARY if on else Color("#3A4366")
		face.set_border_width_all(3)
		face.set_corner_radius_all(36)
		item.add_theme_stylebox_override(state, face)
	parent.add_child(item)
	return item


## Godot draws the focus box over the state box, so it must stay an outline.
func _focus_ring(radius: int) -> StyleBoxFlat:
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = DesignTokens.ACCENT
	ring.set_border_width_all(4)
	ring.set_corner_radius_all(radius)
	ring.set_expand_margin_all(4)
	return ring


func _bold(host: Control) -> FontVariation:
	var bold := FontVariation.new()
	bold.base_font = host.get_theme_default_font()
	bold.variation_embolden = 0.8
	return bold
