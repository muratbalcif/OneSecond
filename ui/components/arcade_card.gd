class_name ArcadeCard
extends PanelContainer

@export var accent_color: Color = DesignTokens.PRIMARY
@export var accent_line: bool = true


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_contents = true
	_apply_panel_style()
	queue_redraw()


func _draw() -> void:
	if accent_line and size.x > 40.0:
		draw_line(Vector2(24.0, 3.0), Vector2(size.x - 24.0, 3.0),
			Color(accent_color, 0.82), 3.0, true)


func set_accent(color: Color) -> void:
	accent_color = color
	_apply_panel_style()
	queue_redraw()


func _apply_panel_style() -> void:
	var panel := StyleBoxFlat.new()
	panel.bg_color = DesignTokens.SURFACE
	panel.border_color = Color(accent_color, 0.72)
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(26)
	panel.set_content_margin_all(24)
	add_theme_stylebox_override("panel", panel)
