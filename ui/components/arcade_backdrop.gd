class_name ArcadeBackdrop
extends Control

var background_color: Color = DesignTokens.BACKGROUND
static var _glow_texture: Texture2D


func set_palette(color: Color) -> void:
	background_color = color
	queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ensure_glow()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), background_color)
	if _glow_texture != null:
		var glow_size := Vector2(size.x * 1.25, size.x * 1.25)
		draw_texture_rect(_glow_texture,
			Rect2(Vector2(-glow_size.x * 0.32, -glow_size.y * 0.40), glow_size), false,
			Color(0.20, 0.88, 0.66, 0.18))
		draw_texture_rect(_glow_texture,
			Rect2(Vector2(size.x - glow_size.x * 0.80, size.y - glow_size.y * 0.63), glow_size), false,
			Color(0.37, 0.43, 1.0, 0.17))
	for index: int in range(22):
		var x: float = fposmod(float(index * 73 + 19), 101.0) / 101.0 * size.x
		var y: float = fposmod(float(index * 47 + 31), 97.0) / 97.0 * size.y
		var alpha: float = 0.13 if index % 3 == 0 else 0.07
		draw_circle(Vector2(x, y), 2.0 if index % 4 == 0 else 1.2,
			Color(0.72, 0.86, 1.0, alpha))


func _ensure_glow() -> void:
	if _glow_texture != null:
		return
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	gradient.colors = PackedColorArray([
		Color.WHITE,
		Color(1.0, 1.0, 1.0, 0.32),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 256
	texture.height = 256
	_glow_texture = texture
