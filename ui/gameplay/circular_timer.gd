class_name CircularTimer
extends Control

enum Band { NORMAL, WARNING, CRITICAL, PAUSED, COMPLETED }

const CYAN := Color("#36DDE8")
const AMBER := Color("#FBBF24")
const RED := Color("#FB5B79")
const GREEN := Color("#34D399")
const TRACK := Color("#171B30")
const PURPLE := Color("#A855F7")
## Ring positions per full turn; fine enough that a 5 s round moves every frame or two.
const STEPS: int = 360

var max_value: int = 1
var value: int
var band: Band = Band.NORMAL
var pulsing: bool
var _label: Label
var _unit: Label
var _tenths: int = -1
var _paint_step: int = -1
var _color: Color = CYAN
var _glow: float = 0.10


func _ready() -> void:
	name = "RoundTimer"
	size_flags_horizontal = SIZE_SHRINK_CENTER
	custom_minimum_size = Vector2.ONE * ArenaPremiumTheme.px(104)
	mouse_filter = MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(26))
	ArcadeTypography.use_tabular(_label)
	var center := CenterContainer.new()
	center.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var time_text := HBoxContainer.new()
	time_text.mouse_filter = MOUSE_FILTER_IGNORE
	time_text.add_theme_constant_override("separation", ArenaPremiumTheme.px(3))
	center.add_child(time_text)
	time_text.add_child(_label)
	_unit = Label.new()
	_unit.mouse_filter = MOUSE_FILTER_IGNORE
	_unit.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_unit.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(15))
	time_text.add_child(_unit)
	set_process(false)
	display(max_value, value, GameState.Phase.COUNTDOWN)


func display(total_ms: int, remaining_ms: int, phase: GameState.Phase, animate: bool = false) -> void:
	max_value = maxi(total_ms, 1)
	value = clampi(remaining_ms, 0, max_value)
	var next: Band = Band.NORMAL
	var color: Color = CYAN
	if value * 5 < max_value:
		next = Band.CRITICAL
		color = RED
	elif value * 2 <= max_value:
		next = Band.WARNING
		color = AMBER
	if phase == GameState.Phase.PAUSED:
		next = Band.PAUSED
	elif phase == GameState.Phase.ROUND_SUCCESS:
		next = Band.COMPLETED
		color = GREEN
	var pulse: bool = animate and phase == GameState.Phase.PLAYING and next == Band.CRITICAL and value > 0
	if pulsing != pulse:
		pulsing = pulse
		set_process(pulsing)
		_glow = 0.10
		queue_redraw()
	var step: int = roundi(float(STEPS) * value / max_value)
	if step != _paint_step or color != _color or next != band:
		band = next
		_color = color
		_paint_step = step
		queue_redraw()
	var tenths: int = ceili(value / 100.0)
	if _label != null and tenths != _tenths:
		_tenths = tenths
		@warning_ignore("integer_division")
		var formatted: String = tr("REMAINING_TIME") % [tenths / 10, tenths % 10]
		var split: int = formatted.rfind(" ")
		_label.text = formatted.left(split) if split >= 0 else formatted
		_unit.text = formatted.substr(split + 1) if split >= 0 else ""
		accessibility_name = formatted


func _process(_delta: float) -> void:
	_glow = 0.13 + 0.08 * sin(Time.get_ticks_msec() * 0.013)
	queue_redraw()


func _draw() -> void:
	var center: Vector2 = size * 0.5
	var radius: float = minf(center.x, center.y) * 0.82
	if radius <= 0:
		return
	var stroke: float = radius * 0.13
	var start: float = -PI * 0.5
	draw_circle(center, radius + stroke * 0.5, TRACK, true, -1.0, true)
	draw_arc(center, radius, start, start + TAU, 48, TRACK.lightened(0.13), stroke, true)
	if value > 0:
		var sweep: float = TAU * maxf(0.005, float(_paint_step) / STEPS)
		var tail: Color = PURPLE if _color == CYAN else _color.darkened(0.25)
		var count: int = maxi(3, ceili(64.0 * sweep / TAU))
		var points := PackedVector2Array()
		var neon := PackedColorArray()
		var halo := PackedColorArray()
		for index: int in count:
			var along: float = float(index) / (count - 1)
			points.append(center + Vector2.from_angle(start + sweep * along) * radius)
			neon.append(tail.lerp(_color, along))
			halo.append(Color(neon[index], _glow))
		draw_polyline_colors(points, halo, stroke * 2.4, true)
		draw_polyline_colors(points, neon, stroke, true)
		draw_circle(points[0], stroke * 0.5, tail, true, -1.0, true)
		draw_circle(points[count - 1], stroke * 0.5, _color, true, -1.0, true)
