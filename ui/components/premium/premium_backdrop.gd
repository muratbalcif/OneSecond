class_name PremiumBackdrop
extends ColorRect

## Full-screen stadium-light background for Arena (`arena`) and Player Progression (`progression`).

const SHADER: Shader = preload("res://ui/components/premium/premium_backdrop.gdshader")


func _init(variant: StringName = &"arena") -> void:
	name = "PremiumBackdrop"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = ArenaPremiumTheme.BG
	var shader_material := ShaderMaterial.new()
	shader_material.shader = SHADER
	material = shader_material
	if variant == &"settings":
		# OS-31: beams gather around the header, content area stays dark, purple haze at the bottom.
		shader_material.set_shader_parameter("top_color", Color("#1A1442"))
		shader_material.set_shader_parameter("mid_color", Color("#0B0D22"))
		shader_material.set_shader_parameter("bottom_color", Color("#1A1240"))
		shader_material.set_shader_parameter("ray_strength", 0.75)
		shader_material.set_shader_parameter("ray_reach", 0.16)
		shader_material.set_shader_parameter("particles", 0.35)
	elif variant == &"season":
		shader_material.set_shader_parameter("top_color", Color("#191239"))
		shader_material.set_shader_parameter("mid_color", Color("#0D1025"))
		shader_material.set_shader_parameter("bottom_color", Color("#160F35"))
		shader_material.set_shader_parameter("ray_strength", 0.36)
		shader_material.set_shader_parameter("ray_reach", 0.24)
		shader_material.set_shader_parameter("particles", 0.30)
	elif variant == &"home":
		# OS-35: strongest beams and haze up top around the logo, darker centre for the cards.
		shader_material.set_shader_parameter("top_color", Color("#21124A"))
		shader_material.set_shader_parameter("mid_color", Color("#0C0E25"))
		shader_material.set_shader_parameter("bottom_color", Color("#120E2E"))
		shader_material.set_shader_parameter("ray_strength", 0.9)
		shader_material.set_shader_parameter("ray_reach", 0.3)
		shader_material.set_shader_parameter("particles", 0.5)
	elif variant == &"progression":
		shader_material.set_shader_parameter("top_color", Color("#1A1338"))
		shader_material.set_shader_parameter("mid_color", Color("#0E1029"))
		shader_material.set_shader_parameter("bottom_color", Color("#080A18"))
		shader_material.set_shader_parameter("ray_strength", 0.16)
		shader_material.set_shader_parameter("ray_reach", 0.35)
		shader_material.set_shader_parameter("particles", 0.6)
	else:
		shader_material.set_shader_parameter("top_color", Color("#1B1240"))
		shader_material.set_shader_parameter("mid_color", Color("#0C0F24"))
		shader_material.set_shader_parameter("bottom_color", Color("#080A17"))
		shader_material.set_shader_parameter("ray_strength", 0.32)
	sync_motion()


func sync_motion() -> void:
	(material as ShaderMaterial).set_shader_parameter("motion", 0.0 if ArenaPremiumTheme.reduced_motion() else 1.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		(material as ShaderMaterial).set_shader_parameter("rect_size", size)
