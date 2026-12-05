class_name ArenaHeader
extends Control

## Centered "ARENA" wordmark between cyan laurels, subtitle, and a live connectivity pill top-right.

signal status_changed

var _title: Label
var _subtitle: Label
var _status: ArenaStatusIndicator


func _ready() -> void:
	name = "ArenaHeader"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.y = ArenaPremiumTheme.px(76)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", ArenaPremiumTheme.px(1))
	add_child(stack)
	stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", ArenaPremiumTheme.px(6))
	stack.add_child(row)
	var left: TextureRect = ArenaPremiumTheme.icon("laurel", 46)
	left.custom_minimum_size = Vector2(ArenaPremiumTheme.px(29), ArenaPremiumTheme.px(46))
	row.add_child(left)
	_title = Label.new()
	_title.name = "ArenaTitle"
	_title.text = "OS30_ARENA_TITLE"
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_font_override("font", ArenaPremiumTheme.font(self, 1.1, true))
	_title.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(ArenaPremiumTheme.FONT_ARENA_TITLE))
	_title.add_theme_color_override("font_color", Color("#EEE4FF"))
	_title.add_theme_color_override("font_shadow_color", Color(ArenaPremiumTheme.PURPLE, 0.85))
	_title.add_theme_constant_override("shadow_outline_size", ArenaPremiumTheme.px(5))
	_title.add_theme_constant_override("shadow_offset_x", 0)
	_title.add_theme_constant_override("shadow_offset_y", 0)
	_title.add_theme_color_override("font_outline_color", Color("#B88CFF"))
	_title.add_theme_constant_override("outline_size", 2)
	row.add_child(_title)
	var right: TextureRect = ArenaPremiumTheme.icon("laurel", 46)
	right.custom_minimum_size = left.custom_minimum_size
	right.flip_h = true
	row.add_child(right)
	_subtitle = ArenaPremiumTheme.label(self, "OS30_ARENA_SUBTITLE", 14.0, Color("#B9F4FF"), 0.35)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(_subtitle)
	_status = ArenaStatusIndicator.new()
	add_child(_status)
	_status.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE)
	_status.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_status.offset_top = ArenaPremiumTheme.px(4)
	if not OnlineService.changed.is_connected(_on_online_changed):
		OnlineService.changed.connect(_on_online_changed)


func _exit_tree() -> void:
	if OnlineService.changed.is_connected(_on_online_changed):
		OnlineService.changed.disconnect(_on_online_changed)


func _on_online_changed() -> void:
	if _status != null:
		_status.refresh()
	status_changed.emit()


func set_status_message(key: String) -> void:
	if _status != null:
		_status.set_message(key)


func status() -> ArenaStatusIndicator:
	return _status
