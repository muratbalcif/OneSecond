class_name ArenaHeader
extends HBoxContainer

signal status_changed

var _title: Label
var _status: ArenaStatusIndicator


func _ready() -> void:
	add_theme_constant_override("separation", ArenaDesignTokens.HEADER_SPACING)
	custom_minimum_size.y = 96
	_title = Label.new()
	_title.text = "ARENA_TITLE"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_override("font", ArenaDesignTokens.bold(_title))
	_title.add_theme_font_size_override("font_size", ArenaDesignTokens.SCREEN_TITLE)
	_title.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_PRIMARY)
	add_child(_title)
	_status = ArenaStatusIndicator.new()
	add_child(_status)
	if not OnlineService.changed.is_connected(_on_online_changed):
		OnlineService.changed.connect(_on_online_changed)


func _on_online_changed() -> void:
	if _status != null:
		_status.refresh()
	status_changed.emit()


func set_status_message(key: String) -> void:
	if _status != null:
		_status.set_message(key)
