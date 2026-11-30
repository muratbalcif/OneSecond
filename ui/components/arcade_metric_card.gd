class_name ArcadeMetricCard
extends ArcadeCard

@export var title_key: String = ""
@export var value_text: String = "0"
@export var icon_name: StringName = &""


func _ready() -> void:
	super()
	custom_minimum_size = Vector2(0.0, 176.0)
	var body := VBoxContainer.new()
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 8)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)
	if not icon_name.is_empty():
		var icon := TextureRect.new()
		icon.texture = ArcadeIcons.texture(icon_name)
		icon.custom_minimum_size = Vector2(40.0, 40.0)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.modulate = accent_color
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(icon)
	var value := Label.new()
	value.text = value_text
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.add_theme_font_size_override("font_size", DesignTokens.METRIC)
	value.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	ArcadeTypography.use_tabular(value)
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(value)
	var title := Label.new()
	title.text = tr(title_key)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", DesignTokens.CAPTION)
	title.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(title)
