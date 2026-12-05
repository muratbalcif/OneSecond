class_name PremiumToggleRow
extends Button

## OS-39 settings row inside the pause modal: icon, label and a mint switch. The whole row is the touch target.

const T = preload("res://ui/design_system/arena_premium_theme.gd")

var toggle: PremiumToggle


func _init(key: String, glyph: StringName) -> void:
	name = "ToggleRow"
	toggle_mode = true
	focus_mode = Control.FOCUS_ALL
	tooltip_text = key
	custom_minimum_size.y = T.px(50)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = T.GM_CYAN
	focus.set_border_width_all(3)
	focus.set_corner_radius_all(T.px(12))
	add_theme_stylebox_override(&"focus", focus)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(12))
	add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = T.px(4)
	row.offset_right = -T.px(4)
	row.add_child(T.icon(String(glyph), 20, T.GM_TEXT_SECONDARY))
	(row.get_child(0) as TextureRect).texture = ArcadeIcons.texture(glyph)
	var title: Label = GameModesKit.text(row, key, "secondary_button", T.GM_TEXT, 0.6)
	title.name = "Label"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(title)
	toggle = PremiumToggle.new(false)
	toggle.on_color = T.GM_MINT
	row.add_child(toggle)
	toggled.connect(func(value: bool) -> void: toggle.set_on(value))


func _ready() -> void:
	accessibility_name = tr(tooltip_text)


## Reflects a stored value without emitting `toggled`.
func set_value(value: bool) -> void:
	set_pressed_no_signal(value)
	toggle.set_on(value, false)
