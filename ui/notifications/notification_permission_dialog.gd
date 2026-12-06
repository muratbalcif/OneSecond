extends Control

## In-app explainer shown before the OS permission dialog ("Stay in the Game"). Maybe Later never triggers the OS.

signal accepted
signal declined

const T = preload("res://ui/design_system/arena_premium_theme.gd")


func _init() -> void:
	name = "NotificationPermissionDialog"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.name = "Card"
	card.custom_minimum_size.x = minf(T.px(340), get_viewport_rect().size.x - T.px(40))
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#1B1430")
	style.border_color = Color("#7B5CFF")
	style.set_border_width_all(T.px(1))
	style.set_corner_radius_all(T.px(20))
	style.set_content_margin_all(T.px(22))
	card.add_theme_stylebox_override("panel", style)
	center.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", T.px(14))
	card.add_child(column)
	var bell := TextureRect.new()
	bell.texture = load("res://assets/settings/bell.svg") as Texture2D
	bell.custom_minimum_size = Vector2.ONE * T.px(48)
	bell.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bell.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bell.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(bell)
	column.add_child(_label("NOTIF_PERMISSION_TITLE", 22, Color.WHITE))
	column.add_child(_label("NOTIF_PERMISSION_BODY", 15, Color("#C9C2E8")))
	var enable := Button.new()
	enable.name = "Enable"
	enable.text = "NOTIF_PERMISSION_ENABLE"
	enable.custom_minimum_size.y = T.px(50)
	enable.pressed.connect(_close.bind(true))
	column.add_child(enable)
	var later := Button.new()
	later.name = "Later"
	later.text = "NOTIF_PERMISSION_LATER"
	later.flat = true
	later.custom_minimum_size.y = T.px(44)
	later.pressed.connect(_close.bind(false))
	column.add_child(later)
	enable.grab_focus.call_deferred()


func _label(key: String, size: float, color: Color) -> Label:
	var label := Label.new()
	label.text = key
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", T.px(size))
	label.add_theme_color_override("font_color", color)
	return label


func _close(enable: bool) -> void:
	if enable:
		accepted.emit()
	else:
		declined.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close(false)
