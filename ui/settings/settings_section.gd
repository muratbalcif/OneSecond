class_name SettingsSection
extends VBoxContainer

## Colored section icon + bold title above one rounded neon panel of rows, separated by thin dividers
## (none after the last row).

const T = preload("res://ui/design_system/arena_premium_theme.gd")

var rows: VBoxContainer
var card: GradientCard
var title: Label


func _init(icon_id: String = "", title_key: String = "", title_color: Color = T.TEXT) -> void:
	name = "Section_" + title_key.to_lower()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", T.px(6))
	var heading := HBoxContainer.new()
	heading.name = "Heading"
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", T.px(10))
	add_child(heading)
	var spacer := Control.new()
	spacer.custom_minimum_size.x = T.px(4)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(spacer)
	heading.add_child(T.icon(icon_id, 27))
	title = T.label(self, title_key, 18.5, title_color)
	title.name = "Title"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_child(title)
	card = GradientCard.new(T.settings_section(), Vector4(10, 2, 10, 2))
	card.name = "Panel"
	add_child(card)
	rows = VBoxContainer.new()
	rows.name = "Rows"
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 0)
	card.content.add_child(rows)


func _ready() -> void:
	title.add_theme_font_override("font", T.font(self, 1.0))


func add_row(row: Control) -> Control:
	if rows.get_child_count() > 0:
		var divider := ColorRect.new()
		divider.name = "Divider"
		divider.color = T.DIVIDER
		divider.custom_minimum_size.y = T.px(1)
		divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rows.add_child(divider)
	rows.add_child(row)
	return row


func row_count() -> int:
	var count: int = 0
	for child: Node in rows.get_children():
		if child.name != "Divider":
			count += 1
	return count
