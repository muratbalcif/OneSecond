class_name StatusPill
extends PanelContainer

## Small rounded badge (LIVE, Level, Streak, connectivity) with an optional leading icon or dot.

var label: Label
var icon: TextureRect
var dot: Panel


func _init(text: String = "", fill: Color = ArenaPremiumTheme.CARD, border: Color = ArenaPremiumTheme.BORDER,
		ink: Color = ArenaPremiumTheme.TEXT, logical_font: float = 11.5, icon_id: String = "",
		dot_color: Color = Color.TRANSPARENT) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(maxi(2, ArenaPremiumTheme.px(0.9)))
	style.set_corner_radius_all(ArenaPremiumTheme.px(20))
	style.content_margin_left = ArenaPremiumTheme.px(8)
	style.content_margin_right = ArenaPremiumTheme.px(8)
	style.content_margin_top = ArenaPremiumTheme.px(2)
	style.content_margin_bottom = ArenaPremiumTheme.px(2)
	style.shadow_color = Color(border, 0.25)
	style.shadow_size = ArenaPremiumTheme.px(3)
	add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", ArenaPremiumTheme.px(4))
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(row)
	if dot_color.a > 0.0:
		dot = Panel.new()
		dot.custom_minimum_size = Vector2.ONE * ArenaPremiumTheme.px(6)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(dot)
		set_dot(dot_color)
	if not icon_id.is_empty():
		icon = ArenaPremiumTheme.icon(icon_id, logical_font + 2.0)
		row.add_child(icon)
	label = Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(logical_font))
	label.add_theme_color_override("font_color", ink)
	row.add_child(label)


func _ready() -> void:
	label.add_theme_font_override("font", ArenaPremiumTheme.font(self, 0.6))


func set_dot(color: Color) -> void:
	if dot == null:
		return
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(99)
	fill.shadow_color = Color(color, 0.7)
	fill.shadow_size = ArenaPremiumTheme.px(2.5)
	dot.add_theme_stylebox_override("panel", fill)
