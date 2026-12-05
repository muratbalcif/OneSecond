class_name SecurePasswordField
extends VBoxContainer

## Labeled password input with its own show/hide control. Text is never logged or persisted here.

const T = preload("res://ui/design_system/arena_premium_theme.gd")

var field: LineEdit
var reveal: Button


func _init(label_key: String = "OS28_PASSWORD") -> void:
	name = "Password_" + label_key.to_lower()
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", T.px(4))
	add_child(T.label(self, label_key, 13, T.TEXT_SECONDARY))
	var frame := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color("#12152E")
	box.border_color = Color("#3D4385")
	box.set_border_width_all(2)
	box.set_corner_radius_all(T.px(12))
	box.content_margin_left = T.px(12)
	box.content_margin_right = T.px(2)
	frame.add_theme_stylebox_override("panel", box)
	add_child(frame)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", T.px(8))
	frame.add_child(row)
	row.add_child(T.icon("lock", 18))
	field = LineEdit.new()
	field.name = "Field"
	field.secret = true
	field.max_length = 128
	field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
	field.placeholder_text = label_key
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.y = T.px(T.TOUCH_MIN)
	field.add_theme_font_size_override("font_size", T.px(15))
	field.add_theme_color_override("font_color", T.TEXT)
	field.add_theme_color_override("font_placeholder_color", T.TEXT_MUTED)
	field.add_theme_color_override("caret_color", T.MINT)
	for state: StringName in [&"normal", &"focus", &"read_only"]:
		field.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	field.focus_entered.connect(func() -> void: box.border_color = T.CYAN)
	field.focus_exited.connect(func() -> void: box.border_color = Color("#3D4385"))
	row.add_child(field)
	reveal = Button.new()
	reveal.name = "Reveal"
	reveal.flat = true
	reveal.focus_mode = Control.FOCUS_ALL
	reveal.custom_minimum_size = Vector2.ONE * T.px(T.TOUCH_MIN)
	reveal.expand_icon = true
	reveal.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reveal.add_theme_constant_override("icon_max_width", T.px(20))
	reveal.pressed.connect(_toggle)
	row.add_child(reveal)
	_sync()


func text() -> String:
	return field.text


func clear() -> void:
	field.text = ""


func _toggle() -> void:
	field.secret = not field.secret
	_sync()


func _sync() -> void:
	reveal.icon = T.texture("eye_off" if field.secret else "eye")
	reveal.accessibility_name = TranslationServer.translate("OS32_SHOW_PASSWORD" if field.secret else "OS32_HIDE_PASSWORD")
