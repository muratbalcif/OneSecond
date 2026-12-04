class_name ThemePreviewRenderer
extends Control

var theme_def: ThemeDefinition
var _phase: float = 0.0
var _success: bool = true


func configure(definition: ThemeDefinition) -> void:
	theme_def = definition
	custom_minimum_size = Vector2(0, 320)
	set_process(true)
	queue_redraw()


func toggle_outcome() -> void:
	_success = not _success
	queue_redraw()


func cleanup() -> void:
	set_process(false)


func _process(delta: float) -> void:
	_phase = fmod(_phase + delta, 2.4)
	queue_redraw()


func _draw() -> void:
	if theme_def == null or size.x < 8.0:
		return
	var pad := 12.0
	var panel := Rect2(Vector2(pad, pad), size - Vector2(pad * 2.0, pad * 2.0))
	draw_rect(panel, theme_def.background, true)
	var surface := Rect2(panel.position + Vector2(16, 18), panel.size - Vector2(32, 36))
	draw_rect(surface, theme_def.surface, true)
	draw_rect(surface, theme_def.border, false, 2.0)
	var timer := Rect2(surface.position + Vector2(18, 18), Vector2(surface.size.x - 36.0, 18.0))
	draw_rect(timer, theme_def.timer_track, true)
	var fill: float = 0.25 + 0.55 * (0.5 + 0.5 * sin(_phase * TAU / 2.4))
	draw_rect(Rect2(timer.position, Vector2(timer.size.x * fill, timer.size.y)), theme_def.timer_foreground, true)
	var score_pos := surface.position + Vector2(22, 56)
	draw_circle(score_pos + Vector2(10, 10), 8.0, theme_def.reward)
	draw_string(ThemeDB.fallback_font, score_pos + Vector2(28, 16), "1280", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, theme_def.text_primary)
	var row_y: float = surface.position.y + surface.size.y * 0.42
	for i: int in 3:
		var cx: float = surface.position.x + surface.size.x * (0.22 + 0.28 * float(i))
		var accent: Color = theme_def.primary_accent if i != 1 else theme_def.secondary_accent
		if i == 1:
			draw_circle(Vector2(cx, row_y), 28.0, accent)
			draw_circle(Vector2(cx, row_y), 18.0, theme_def.elevated_surface)
		else:
			draw_rect(Rect2(Vector2(cx - 26, row_y - 26), Vector2(52, 52)), accent, true)
	var status: Color = theme_def.success if _success else theme_def.error
	var banner := Rect2(surface.position + Vector2(24, surface.size.y - 70), Vector2(surface.size.x - 48, 42))
	draw_rect(banner, status, true)
	var label: String = "OK" if _success else "MISS"
	draw_string(ThemeDB.fallback_font, banner.position + Vector2(banner.size.x * 0.5 - 16, 28), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, theme_def.text_primary)
