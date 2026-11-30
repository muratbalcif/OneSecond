class_name GameModeCard
extends PanelContainer

signal chosen(mode: StringName)

var definition: GameModeDefinition
var best: String


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size.y = 230
	var id: String = String(definition.id)
	var panel := StyleBoxTexture.new()
	panel.texture = load("res://assets/modes/card_%s.svg" % id) as Texture2D
	panel.set_texture_margin_all(40)
	panel.content_margin_left = 28
	panel.content_margin_right = 28
	panel.content_margin_top = 22
	panel.content_margin_bottom = 22
	add_theme_stylebox_override("panel", panel)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 28)
	add_child(row)
	row.add_child(_art("res://assets/modes/icon_%s.svg" % id, 150))
	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 6)
	row.add_child(body)
	var title: Label = _text(body, String(definition.name_key), DesignTokens.HEADING + 6)
	var bold := FontVariation.new()
	bold.base_font = title.get_theme_default_font()
	bold.variation_embolden = 0.8
	title.add_theme_font_override("font", bold)
	_text(body, String(definition.description_key), DesignTokens.CAPTION + 4).add_theme_color_override(
		"font_color", Color(1, 1, 1, 0.86))
	var footer := HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_theme_constant_override("separation", 12)
	body.add_child(footer)
	if definition.id == &"zen":
		footer.add_child(_art("res://assets/modes/practice.svg", 36))
		_text(footer, "MODE_PRACTICE_TAG", DesignTokens.CAPTION + 4)
	elif not best.is_empty():
		footer.add_child(_art("res://assets/modes/crown.svg", 36))
		_text(footer, best, DesignTokens.CAPTION + 4)
	# Transparent full-card button: whole card is the touch target, text keeps the mode name for lookup and a11y.
	var select := Button.new()
	select.text = String(definition.name_key)
	select.clip_text = true
	select.accessibility_name = tr(definition.name_key)
	for state: String in ["", "_hover", "_pressed", "_focus", "_hover_pressed"]:
		select.add_theme_color_override("font%s_color" % state, Color.TRANSPARENT)
	select.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	var glow := StyleBoxFlat.new()
	glow.bg_color = Color(1, 1, 1, 0.08)
	glow.set_corner_radius_all(30)
	select.add_theme_stylebox_override("hover", glow)
	select.add_theme_stylebox_override("pressed", glow)
	select.add_theme_stylebox_override("hover_pressed", glow)
	var focus := glow.duplicate() as StyleBoxFlat
	focus.draw_center = false
	focus.border_color = Color.WHITE
	focus.set_border_width_all(3)
	select.add_theme_stylebox_override("focus", focus)
	select.pressed.connect(_chosen)
	add_child(select)


func _chosen() -> void:
	chosen.emit(definition.id)


func _art(path: String, edge: int) -> TextureRect:
	var art := TextureRect.new()
	art.texture = load(path) as Texture2D
	art.custom_minimum_size = Vector2(edge, edge)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return art


func _text(parent: Container, message: String, font_size: int) -> Label:
	var item := Label.new()
	item.text = message
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(item)
	return item
