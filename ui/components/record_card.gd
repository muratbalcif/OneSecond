class_name RecordCard
extends PanelContainer

var _value: Label
var _detail: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme_type_variation = &"StatCard"
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 24)
	add_child(row)
	var icon := TextureRect.new()
	icon.texture = ArcadeIcons.texture(&"trophy")
	icon.custom_minimum_size = Vector2(DesignTokens.ICON, DesignTokens.ICON)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.modulate = DesignTokens.REWARD
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 4)
	row.add_child(lines)
	_value = Label.new()
	_value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_value.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	_value.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	ArcadeTypography.use_tabular(_value)
	lines.add_child(_value)
	_detail = Label.new()
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_theme_font_size_override("font_size", DesignTokens.BODY)
	_detail.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	ArcadeTypography.use_tabular(_detail)
	lines.add_child(_detail)


func configure(value: String, detail: String = "") -> void:
	_value.text = value
	_detail.text = detail
	_detail.visible = not detail.is_empty()
