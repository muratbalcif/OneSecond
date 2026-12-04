class_name LeaderboardFilterSheet
extends Control

signal applied(mode: String, duration_ms: int)
signal closed

var _mode: String = "classic"
var _duration_ms: int = 1000
var _draft_mode: String = "classic"
var _draft_duration: int = 1000
var _mode_row: HBoxContainer
var _duration_label: Label
var _duration_row: HBoxContainer
var _card: PanelContainer
var _available_modes: Array[String] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 50
	hide()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			_close())
	add_child(dim)
	var anchor := MarginContainer.new()
	anchor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	anchor.add_theme_constant_override("margin_left", ArenaDesignTokens.SCREEN_PADDING)
	anchor.add_theme_constant_override("margin_right", ArenaDesignTokens.SCREEN_PADDING)
	anchor.add_theme_constant_override("margin_bottom", ArenaDesignTokens.SCREEN_PADDING)
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(anchor)
	var bottom := VBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.add_child(bottom)
	_card = PanelContainer.new()
	_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card.add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		ArenaDesignTokens.SURFACE_ELEVATED, ArenaDesignTokens.BORDER, ArenaDesignTokens.RADIUS_XL,
		ArenaDesignTokens.CARD_PADDING))
	bottom.add_child(_card)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_MD)
	_card.add_child(body)
	var heading := Label.new()
	heading.text = "LB_FILTERS_TITLE"
	heading.add_theme_font_override("font", ArenaDesignTokens.bold(heading))
	heading.add_theme_font_size_override("font_size", ArenaDesignTokens.SECTION_TITLE)
	heading.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_PRIMARY)
	body.add_child(heading)
	body.add_child(_section_label("LB_FILTER_MODE"))
	_mode_row = HBoxContainer.new()
	_mode_row.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_SM)
	body.add_child(_mode_row)
	_duration_label = _section_label("LB_FILTER_DURATION")
	body.add_child(_duration_label)
	_duration_row = HBoxContainer.new()
	_duration_row.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_SM)
	body.add_child(_duration_row)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_MD)
	body.add_child(actions)
	actions.add_child(_action_button("LB_RESET_FILTERS", false, _reset))
	actions.add_child(_action_button("LB_APPLY_FILTERS", true, _apply))


func open(modes: Array[String], mode: String, duration_ms: int, show_duration: bool) -> void:
	_available_modes = modes.duplicate()
	_mode = mode
	_duration_ms = duration_ms
	_draft_mode = mode
	_draft_duration = duration_ms
	_rebuild_modes()
	_rebuild_durations(show_duration and _draft_mode != "extreme" and _draft_mode != "ranked" \
		and _draft_mode != "daily")
	show()


func _rebuild_modes() -> void:
	for child: Node in _mode_row.get_children():
		child.queue_free()
	for mode: String in _available_modes:
		_mode_row.add_child(_chip("MODE_%s" % mode.to_upper(), mode == _draft_mode,
			func() -> void:
				_draft_mode = mode
				if _draft_mode == "ranked":
					_draft_duration = 2000
				elif _draft_mode == "extreme":
					_draft_duration = 1000
				_rebuild_modes()
				_rebuild_durations(_draft_mode != "extreme" and _draft_mode != "ranked" \
					and _draft_mode != "daily")))


func _rebuild_durations(show_duration: bool) -> void:
	_duration_label.visible = show_duration
	_duration_row.visible = show_duration
	for child: Node in _duration_row.get_children():
		child.queue_free()
	if not show_duration:
		return
	for duration_ms: int in RoundDuration.VALUES:
		var key: String = str(RoundDuration.label_key(duration_ms))
		_duration_row.add_child(_chip(key, duration_ms == _draft_duration,
			func() -> void:
				_draft_duration = duration_ms
				_rebuild_durations(true)))


func _chip(text_key: String, on: bool, run: Callable) -> Button:
	var button := Button.new()
	button.text = text_key
	button.toggle_mode = true
	button.set_pressed_no_signal(on)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 80
	button.clip_text = true
	button.add_theme_font_size_override("font_size", ArenaDesignTokens.CHIP_TEXT)
	button.pressed.connect(run)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
		var fill := StyleBoxFlat.new()
		fill.bg_color = ArenaDesignTokens.SELECTED_BACKGROUND if on else ArenaDesignTokens.SURFACE
		fill.border_color = ArenaDesignTokens.PRIMARY if on else ArenaDesignTokens.BORDER
		fill.set_border_width_all(ArenaDesignTokens.BORDER_WIDTH)
		fill.set_corner_radius_all(ArenaDesignTokens.CHIP_RADIUS)
		fill.set_content_margin_all(12)
		button.add_theme_stylebox_override(state, fill)
	var ink: Color = ArenaDesignTokens.SELECTED_TEXT if on else ArenaDesignTokens.TEXT_SECONDARY
	for state: String in ["", "_hover", "_pressed", "_focus", "_hover_pressed"]:
		button.add_theme_color_override("font%s_color" % state, ink)
	return button


func _action_button(key: String, primary: bool, run: Callable) -> Button:
	var button := Button.new()
	button.text = key
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = ArenaDesignTokens.BUTTON_HEIGHT
	button.add_theme_font_override("font", ArenaDesignTokens.bold(button))
	button.add_theme_font_size_override("font_size", ArenaDesignTokens.BUTTON_TEXT)
	button.pressed.connect(run)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
		var fill := StyleBoxFlat.new()
		fill.bg_color = ArenaDesignTokens.PRIMARY if primary else ArenaDesignTokens.SURFACE
		fill.border_color = ArenaDesignTokens.PRIMARY if primary else ArenaDesignTokens.BORDER
		fill.set_border_width_all(ArenaDesignTokens.BORDER_WIDTH)
		fill.set_corner_radius_all(ArenaDesignTokens.RADIUS_MD)
		fill.set_content_margin_all(16)
		button.add_theme_stylebox_override(state, fill)
	var ink: Color = ArenaDesignTokens.TEXT_ON_PRIMARY if primary else ArenaDesignTokens.TEXT_PRIMARY
	for state: String in ["", "_hover", "_pressed", "_focus", "_hover_pressed"]:
		button.add_theme_color_override("font%s_color" % state, ink)
	return button


func _section_label(key: String) -> Label:
	var label := Label.new()
	label.text = key
	label.add_theme_font_size_override("font_size", ArenaDesignTokens.STATUS_TEXT)
	label.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_TERTIARY)
	return label


func _reset() -> void:
	_draft_mode = "classic"
	_draft_duration = 1000
	applied.emit(_draft_mode, _draft_duration)
	_close()


func _apply() -> void:
	applied.emit(_draft_mode, _draft_duration)
	_close()


func _close() -> void:
	hide()
	closed.emit()
