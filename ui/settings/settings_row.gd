class_name SettingsRow
extends Button

## One settings row: colored icon, localized title, optional subtitle, then a toggle, a current value
## and/or status, and a navigation chevron. The whole row is the touch target; the toggle is visual only,
## so tapping either changes the value exactly once.

signal switched(on: bool)

enum Kind { NAVIGATION, TOGGLE, ACTION }

const T = preload("res://ui/design_system/arena_premium_theme.gd")

var kind: Kind = Kind.NAVIGATION
var title_label: Label
var subtitle_label: Label
var value_label: Label
var status_pill: PanelContainer
var toggle: PremiumToggle
var chevron: TextureRect
var _icon_rect: TextureRect
var _line: HBoxContainer
var _text_column: VBoxContainer
var _title_key: String
var _loading: bool


func _init(icon_id: String = "", title_key: String = "", row_kind: Kind = Kind.NAVIGATION,
		initial_on: bool = false) -> void:
	kind = row_kind
	_title_key = title_key
	name = "Row_" + title_key.to_lower()
	focus_mode = Control.FOCUS_ALL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size.y = T.px(T.TOUCH_MIN)
	clip_contents = false
	_style()
	_line = HBoxContainer.new()
	_line.name = "Line"
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.add_theme_constant_override("separation", T.px(12))
	add_child(_line)
	_line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_line.offset_left = T.px(4)
	_line.offset_right = -T.px(2)
	# Buttons do not size to their children: grow with wrapped (e.g. long Turkish) text instead of clipping.
	_line.minimum_size_changed.connect(_fit_height)
	_icon_rect = T.icon(icon_id, 23)
	_line.add_child(_icon_rect)
	_text_column = VBoxContainer.new()
	_text_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text_column.alignment = BoxContainer.ALIGNMENT_CENTER
	_text_column.add_theme_constant_override("separation", T.px(1))
	_line.add_child(_text_column)
	title_label = T.label(self, title_key, 14.5, T.TEXT)
	title_label.name = "Title"
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_column.add_child(title_label)
	if kind == Kind.TOGGLE:
		toggle = PremiumToggle.new(initial_on)
		_line.add_child(toggle)
		pressed.connect(_flip)
	elif kind == Kind.NAVIGATION:
		chevron = T.icon("chevron", 15)
		chevron.name = "Chevron"
		_line.add_child(chevron)
		button_down.connect(_nudge_chevron.bind(true))
		button_up.connect(_nudge_chevron.bind(false))


func _ready() -> void:
	title_label.add_theme_font_override("font", T.font(self, 0.75))
	_refresh_accessibility()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_accessibility()


func with_subtitle(text: String, translate: bool = true) -> SettingsRow:
	if subtitle_label == null:
		subtitle_label = T.label(self, "", 12.5, T.TEXT_MUTED)
		subtitle_label.name = "Subtitle"
		subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_text_column.add_child(subtitle_label)
		_fit_height()
	subtitle_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_INHERIT if translate \
		else Node.AUTO_TRANSLATE_MODE_DISABLED
	subtitle_label.text = text
	_refresh_accessibility()
	return self


## Current value shown before the chevron (e.g. "English", "1s"). `translate` false for user data.
func with_value(text: String, color: Color = T.TEXT_SECONDARY, translate: bool = true) -> SettingsRow:
	if value_label == null:
		value_label = T.label(self, "", 14, color)
		value_label.name = "Value"
		value_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_line.add_child(value_label)
		_line.move_child(value_label, _text_column.get_index() + 1)
	value_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_INHERIT if translate \
		else Node.AUTO_TRANSLATE_MODE_DISABLED
	value_label.text = text
	value_label.add_theme_color_override("font_color", color)
	_refresh_accessibility()
	return self


## Small rounded status chip (Synced, Off, Not configured).
func with_status(text: String, color: Color) -> SettingsRow:
	if status_pill == null:
		status_pill = PanelContainer.new()
		status_pill.name = "Status"
		status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		status_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var label := T.label(self, "", 12.5, color)
		label.name = "Text"
		status_pill.add_child(label)
		_line.add_child(status_pill)
		_line.move_child(status_pill, _text_column.get_index() + 1)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(color, 0.12)
	box.border_color = Color(color, 0.75)
	box.set_border_width_all(2)
	box.set_corner_radius_all(T.px(10))
	box.content_margin_left = T.px(8)
	box.content_margin_right = T.px(8)
	box.content_margin_top = T.px(1.5)
	box.content_margin_bottom = T.px(1.5)
	status_pill.add_theme_stylebox_override("panel", box)
	var text_label := status_pill.get_node("Text") as Label
	text_label.text = text
	text_label.add_theme_color_override("font_color", color)
	_refresh_accessibility()
	return self


func danger() -> SettingsRow:
	title_label.add_theme_color_override("font_color", T.DANGER)
	return self


func set_on(value: bool, animate: bool = true) -> void:
	if toggle != null:
		toggle.set_on(value, animate)
		_refresh_accessibility()


func is_on() -> bool:
	return toggle != null and toggle.on


## Loading: the row stays visible but cannot be pressed again until the action finishes.
func set_loading(value: bool) -> void:
	_loading = value
	disabled = value
	if value_label != null:
		value_label.modulate.a = 0.5 if value else 1.0


func is_loading() -> bool:
	return _loading


func set_enabled(value: bool) -> void:
	disabled = not value
	modulate.a = 1.0 if value else 0.5


func _fit_height() -> void:
	var base: float = T.px(54) if subtitle_label != null else T.px(T.TOUCH_MIN)
	custom_minimum_size.y = maxf(base, _line.get_combined_minimum_size().y + T.px(8))


func _flip() -> void:
	toggle.set_on(not toggle.on)
	_refresh_accessibility()
	switched.emit(toggle.on)


func _nudge_chevron(down: bool) -> void:
	if chevron == null or T.reduced_motion():
		return
	chevron.create_tween().tween_property(chevron, "position:x",
		chevron.position.x + (T.px(3) if down else -T.px(3)), 0.12)


func _refresh_accessibility() -> void:
	var parts: PackedStringArray = [tr(_title_key)]
	if value_label != null and not value_label.text.is_empty():
		parts.append(tr(value_label.text) if value_label.auto_translate_mode != Node.AUTO_TRANSLATE_MODE_DISABLED \
			else value_label.text)
	if status_pill != null:
		parts.append(tr((status_pill.get_node("Text") as Label).text))
	if toggle != null:
		parts.append(tr("OS31_ON") if toggle.on else tr("OS31_OFF"))
	accessibility_name = ", ".join(parts)
	tooltip_text = ""


func _style() -> void:
	for state: StringName in [&"normal", &"hover", &"disabled", &"focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var press := StyleBoxFlat.new()
	press.bg_color = Color(1, 1, 1, 0.06)
	press.set_corner_radius_all(T.px(10))
	press.set_expand_margin_all(T.px(4))
	add_theme_stylebox_override(&"pressed", press)
	add_theme_stylebox_override(&"hover_pressed", press)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = T.CYAN
	focus.set_border_width_all(3)
	focus.set_corner_radius_all(T.px(10))
	focus.set_expand_margin_all(T.px(4))
	add_theme_stylebox_override(&"focus", focus)
