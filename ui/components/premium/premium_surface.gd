class_name PremiumSurface
extends Control

## Decorative neon surface (gradient fill, border, inner/outer glow) drawn by one cheap shader.
## Never takes input. Logical sizes for radius/border_width/glow_size are scaled to the canvas.

const SHADER: Shader = preload("res://ui/components/premium/premium_card.gdshader")
const LOGICAL: Array[String] = ["radius", "border_width", "glow_size"]

var _glow: float = 0.0


func _init(params: Dictionary = {}) -> void:
	name = "Surface"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader_material := ShaderMaterial.new()
	shader_material.shader = SHADER
	material = shader_material
	apply(params)


func apply(params: Dictionary) -> void:
	var shader_material := material as ShaderMaterial
	for key: String in params:
		var value: Variant = params[key]
		if key in LOGICAL:
			value = float(ArenaPremiumTheme.px(float(value)))
		shader_material.set_shader_parameter(key, value)
		if key == "glow_size":
			_glow = float(value)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		(material as ShaderMaterial).set_shader_parameter("rect_size", size)
		queue_redraw()


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	draw_rect(Rect2(-Vector2.ONE * _glow, size + Vector2.ONE * _glow * 2.0), Color.WHITE)
