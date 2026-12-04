class_name ArenaStatusIndicator
extends HBoxContainer

var _dot: Panel
var _label: Label


func _ready() -> void:
	add_theme_constant_override("separation", ArenaDesignTokens.SPACE_XS)
	alignment = BoxContainer.ALIGNMENT_CENTER
	_dot = Panel.new()
	_dot.custom_minimum_size = Vector2(16, 16)
	_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(_dot)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", ArenaDesignTokens.STATUS_TEXT)
	_label.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_SECONDARY)
	add_child(_label)
	refresh()


func refresh() -> void:
	var online: bool = OnlineService.state == OnlineService.State.ONLINE
	_paint_dot(ArenaDesignTokens.ONLINE if online else ArenaDesignTokens.OFFLINE)
	_label.text = "ARENA_STATUS_ONLINE" if online else "ARENA_STATUS_OFFLINE"
	_label.add_theme_color_override("font_color",
		ArenaDesignTokens.ONLINE if online else ArenaDesignTokens.TEXT_TERTIARY)


func set_message(key: String) -> void:
	if _label != null:
		_label.text = key


func _paint_dot(color: Color) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(999)
	_dot.add_theme_stylebox_override("panel", style)
