class_name ShapePreviewRenderer
extends Control

var skin: ShapeSkinDefinition
var _selected: int = 1
var _states: Array[StringName] = [&"normal", &"selected", &"correct", &"incorrect"]


func configure(definition: ShapeSkinDefinition) -> void:
	skin = definition
	custom_minimum_size = Vector2(0, 280)
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()


func cleanup() -> void:
	pass


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_selected = (_selected + 1) % _states.size()
		queue_redraw()
		accept_event()


func _draw() -> void:
	if skin == null or size.x < 8.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), ShopDesign.SURFACE, true)
	var labels: Array[String] = ["N", "S", "✓", "✗"]
	for i: int in 4:
		var cell := Rect2(Vector2(16 + float(i % 2) * (size.x * 0.5 - 12), 16 + float(i / 2) * (size.y * 0.5 - 12)),
			Vector2(size.x * 0.5 - 28, size.y * 0.5 - 28))
		var center := cell.get_center()
		var active: bool = i == _selected
		var fill: Color = skin.accent
		match _states[i]:
			&"selected":
				fill = skin.accent.lightened(0.2)
			&"correct":
				fill = DesignTokens.PRIMARY
			&"incorrect":
				fill = DesignTokens.ERROR
			_:
				fill = skin.accent.darkened(0.15 if not active else 0.0)
		_draw_shape(center, mini(cell.size.x, cell.size.y) * 0.32, fill, active)
		draw_string(ThemeDB.fallback_font, cell.position + Vector2(10, 22), labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ShopDesign.TEXT_SECONDARY)


func _draw_shape(center: Vector2, radius: float, fill: Color, glow: bool) -> void:
	if glow:
		draw_circle(center, radius * 1.25, Color(fill, 0.25))
	match skin.renderer_style if skin != null else 0:
		1: # NEON
			draw_circle(center, radius, Color(0, 0, 0, 0))
			draw_arc(center, radius, 0, TAU, 32, fill, 5.0, true)
			draw_circle(center, radius * 0.55, fill)
		2: # CRYSTAL
			var pts := PackedVector2Array([center + Vector2(0, -radius), center + Vector2(radius, 0),
				center + Vector2(0, radius), center + Vector2(-radius, 0)])
			draw_colored_polygon(pts, fill)
		3: # PIXEL
			var step: float = radius * 0.55
			for x: int in range(-1, 2):
				for y: int in range(-1, 2):
					draw_rect(Rect2(center + Vector2(float(x), float(y)) * step - Vector2(step, step) * 0.4, Vector2(step * 0.75, step * 0.75)), fill)
		4: # CANDY
			draw_circle(center, radius, fill)
			draw_circle(center + Vector2(-radius * 0.25, -radius * 0.25), radius * 0.25, Color(1, 1, 1, 0.55))
		5: # METAL
			draw_rect(Rect2(center - Vector2(radius, radius), Vector2(radius * 2, radius * 2)), fill)
			draw_rect(Rect2(center - Vector2(radius * 0.5, radius * 0.5), Vector2(radius, radius)), fill.lightened(0.25))
		6: # OUTLINE
			draw_arc(center, radius, 0, TAU, 28, fill, 4.0 + skin.decoration_strength * 6.0, true)
		7: # GLASS
			draw_circle(center, radius, Color(fill, 0.35))
			draw_arc(center, radius, 0, TAU, 28, fill, 3.0, true)
		8: # RETRO
			draw_rect(Rect2(center - Vector2(radius, radius * 0.7), Vector2(radius * 2, radius * 1.4)), fill)
		9: # SPACE
			draw_circle(center, radius, fill.darkened(0.2))
			draw_circle(center + Vector2(radius * 0.2, -radius * 0.15), radius * 0.35, fill.lightened(0.3))
		_:
			draw_circle(center, radius, fill)
