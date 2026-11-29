class_name GameModeCard
extends VBoxContainer

signal chosen(mode: StringName)

var definition: GameModeDefinition
var best: String


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	var select := Button.new()
	select.text = String(definition.name_key)
	select.custom_minimum_size.y = DesignTokens.TOUCH
	select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	select.pressed.connect(_chosen)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 18)
	add_child(row)
	var glyph := ModeGlyph.new()
	glyph.mode = definition.id
	row.add_child(glyph)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(details)
	details.add_child(select)
	_text(details, String(definition.description_key), DesignTokens.BODY, DesignTokens.TEXT_PRIMARY)
	_text(details, _duration_text(), DesignTokens.CAPTION, ModePresentation.color_for(definition.id))
	if not best.is_empty():
		_text(details, best, DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var separator := HSeparator.new()
	separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(separator)


func _chosen() -> void:
	chosen.emit(definition.id)


func _duration_text() -> String:
	if definition.id == &"zen":
		return tr("UNLIMITED_TIME")
	var first: String = tr(RoundDuration.label_key(definition.supported_durations[0]))
	if definition.supported_durations.size() == 1:
		return first
	var last: String = tr(RoundDuration.label_key(definition.supported_durations.back()))
	return tr("MODE_DURATION_RANGE") % [first, last]


func _text(parent: Container, message: String, font_size: int, ink: Color) -> void:
	var item := Label.new()
	item.text = message
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", ink)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(item)
