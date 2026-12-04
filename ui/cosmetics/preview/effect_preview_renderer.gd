class_name EffectPreviewRenderer
extends Control

var pack: EffectPackDefinition
var _hint: Label
var _elapsed: float = 0.0
var _active: bool = false
var _origin: Vector2 = Vector2.ZERO
var _velocities: PackedVector2Array = PackedVector2Array()
var _count: int = 0
var _tone: Color = ShopDesign.CYAN


func configure(definition: EffectPackDefinition) -> void:
	pack = definition
	custom_minimum_size = Vector2(0, 300)
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_hint = Label.new()
	_hint.text = tr("SHOP_TAP_TO_PREVIEW")
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -48
	_hint.add_theme_font_size_override("font_size", DesignTokens.CAPTION)
	_hint.add_theme_color_override("font_color", ShopDesign.TEXT_SECONDARY)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_tone = _tone_for_pack(pack)
	call_deferred("replay")


func replay() -> void:
	if pack == null:
		return
	_origin = size * 0.5 if size.x > 1.0 else Vector2(160, 140)
	_count = clampi(pack.maximum_particles, 4, 18)
	_velocities.resize(_count)
	for index: int in range(_count):
		var angle: float = TAU * float(index) / float(_count)
		_velocities[index] = Vector2.from_angle(angle) * float(70 + (index * 17) % 90)
	_elapsed = 0.0
	_active = true
	set_process(true)
	queue_redraw()


func cleanup() -> void:
	_active = false
	set_process(false)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		replay()
		accept_event()


func _process(delta: float) -> void:
	if not _active or pack == null:
		set_process(false)
		return
	_elapsed += delta
	if _elapsed >= maxf(0.05, pack.duration_seconds):
		_active = false
		set_process(false)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), ShopDesign.BACKGROUND, true)
	draw_rect(Rect2(Vector2(8, 8), size - Vector2(16, 16)), ShopDesign.SURFACE, false, 2.0)
	if not _active or pack == null or _count <= 0:
		return
	var duration: float = maxf(0.05, pack.duration_seconds)
	var fraction: float = clampf(_elapsed / duration, 0.0, 1.0)
	var travel: float = 1.0 - pow(1.0 - fraction, 2.0)
	var ink := Color(_tone, 1.0 - fraction * 0.85)
	draw_circle(_origin, lerpf(18.0, 72.0, travel), Color(ink, ink.a * 0.35), false, 4.0, true)
	for index: int in range(_count):
		var point: Vector2 = _origin + _velocities[index] * travel
		if Rect2(Vector2.ZERO, size).has_point(point):
			draw_circle(point, 3.0 + float(index % 4), ink, true)


func _tone_for_pack(definition: EffectPackDefinition) -> Color:
	if definition == null:
		return ShopDesign.CYAN
	match definition.renderer_style:
		1: return DesignTokens.REWARD
		2: return ShopDesign.CYAN
		3: return Color("#FF8BA0")
		4: return ShopDesign.PURPLE
		5: return DesignTokens.PRIMARY
		6: return Color("#FFAA70")
		7: return Color("#9AE5FF")
		8: return ShopDesign.GOLD
		9: return Color("#A3E6C7")
		_: return ShopDesign.PRIMARY
