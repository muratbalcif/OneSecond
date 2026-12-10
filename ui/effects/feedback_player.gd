class_name FeedbackPlayer
extends Control

const MAX_EFFECTS: int = 3
const MAX_PARTICLES: int = 64
const MAX_SLOT_PARTICLES: int = 48

class Slot extends RefCounted:
	var active: bool
	var event: StringName
	var tone: Color
	var origin: Vector2
	var duration: float
	var elapsed: float
	var reduced: bool
	var count: int
	var strength: int
	var sequence: int
	var style: int = -1
	var velocities: PackedVector2Array = PackedVector2Array()


@export var visual: FeedbackVisualConfig = FeedbackVisualConfig.new()

## When set, preview uses this pack instead of the equipped loadout (shop isolation).
var preview_pack: EffectPackDefinition = null

var _slots: Array[Slot] = []
var _sequence: int


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	for index: int in range(MAX_EFFECTS):
		var slot := Slot.new()
		slot.velocities.resize(MAX_SLOT_PARTICLES)
		_slots.append(slot)
	set_process(false)


func display(event: StringName, point: Vector2 = Vector2.INF, reduced: bool = false, strength: int = 0, intensity: int = 1) -> void:
	if _slots.is_empty() or not is_visible_in_tree():
		return
	var count: int = 0
	var tone: Color = DesignTokens.ACCENT
	var duration: float = visual.partial_seconds
	match event:
		&"target_hit", &"round_success":
			count = visual.hit_particles
			tone = DesignTokens.PRIMARY
			duration = visual.hit_seconds
		&"partial_success":
			count = visual.partial_particles
			tone = DesignTokens.PRIMARY
		&"round_failure", &"round_timeout", &"game_over":
			tone = DesignTokens.ERROR
			duration = visual.failure_seconds
		&"combo_milestone", &"level_up":
			count = visual.combo_particles + clampi(strength, 0, 5)
			tone = DesignTokens.REWARD if event == &"combo_milestone" else DesignTokens.ACCENT
			duration = visual.combo_seconds
		&"new_record":
			count = visual.record_particles
			tone = DesignTokens.REWARD
			duration = visual.record_seconds
		&"round_ready", &"round_start":
			tone = DesignTokens.PRIMARY if event == &"round_start" else DesignTokens.ACCENT
		_:
			return
	var pack: EffectPackDefinition = preview_pack
	if pack == null:
		var cosmetics: Node = ShopServices.cosmetics()
		if cosmetics != null:
			pack = cosmetics.effect_configuration()
	if pack != null:
		if not pack.supported_events.has(String(event)):
			return
		duration = pack.duration_seconds
		# Autoloads by path so the shop preview compiles under `godot --script` tests.
		var settings: Node = get_node_or_null("/root/SettingsService")
		var save: Node = get_node_or_null("/root/SaveService")
		var low_motion: bool = (settings != null and bool(settings.get("reduced_motion"))) \
			or (save != null and (save.get("store") as SaveStore).effect_intensity == SaveStore.EffectIntensity.MINIMAL)
		count = mini(count, pack.particle_count(low_motion, OS.has_feature("low_processor")))
		tone = _tone_for_pack(pack, event, tone)

	var slot: Slot = _available_slot()
	slot.active = false
	var remaining_particles: int = MAX_PARTICLES - particle_count()
	slot.active = true
	slot.event = event
	slot.tone = tone
	slot.style = pack.renderer_style if pack != null else -1
	slot.origin = (size * 0.5) if not point.is_finite() else point.clamp(Vector2.ZERO, size)
	slot.duration = maxf(duration, 0.001)
	slot.elapsed = 0.0
	slot.reduced = reduced or intensity <= 0
	if intensity >= 2:
		count = roundi(count * 1.35)
	slot.count = 0 if slot.reduced else clampi(count, 0, mini(MAX_SLOT_PARTICLES, remaining_particles))
	slot.strength = strength
	_sequence += 1
	slot.sequence = _sequence
	for index: int in range(slot.count):
		# The angle and spread are deterministic and independent from gameplay seeds.
		var angle: float = TAU * float(index) / float(slot.count) + float(_sequence % 7) * 0.19
		var reach: float = float(85 + ((index * 53 + _sequence * 17) % 114))
		slot.velocities[index] = Vector2.from_angle(angle) * reach
	set_process(true)
	queue_redraw()


func _available_slot() -> Slot:
	var oldest: Slot = _slots[0]
	for slot: Slot in _slots:
		if not slot.active:
			return slot
		if slot.sequence < oldest.sequence:
			oldest = slot
	return oldest


func effect_count() -> int:
	var total: int = 0
	for slot: Slot in _slots:
		total += int(slot.active)
	return total


func particle_count() -> int:
	var total: int = 0
	for slot: Slot in _slots:
		if slot.active:
			total += slot.count
	return total


func cancel() -> void:
	for slot: Slot in _slots:
		slot.active = false
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	advance_visual(delta)


func advance_visual(delta: float) -> void:
	var any: bool = false
	for slot: Slot in _slots:
		if not slot.active:
			continue
		slot.elapsed += maxf(0.0, delta)
		slot.active = slot.elapsed < slot.duration
		any = any or slot.active
	set_process(any)
	queue_redraw()


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	for slot: Slot in _slots:
		if slot.active:
			_draw_slot(slot)


func _draw_slot(slot: Slot) -> void:
	var fraction: float = clampf(slot.elapsed / slot.duration, 0.0, 1.0)
	var travel: float = 1.0 - pow(1.0 - fraction, 2.0)
	var ink := Color(slot.tone, 0.88 if slot.reduced else (1.0 - fraction) * 0.9)
	if slot.event in [&"round_failure", &"round_timeout", &"game_over"]:
		_draw_failure(slot, ink)
		return
	if slot.event in [&"round_ready", &"round_start"]:
		draw_rect(Rect2(Vector2(9, 9), size - Vector2(18, 18)), Color(ink, ink.a * 0.48), false, 4.0)
		return
	var radius: float = 28.0 if slot.reduced else lerpf(24.0, 100.0, travel)
	if slot.event == &"partial_success":
		radius *= 0.66
	var origin: Vector2 = _in_bounds(slot.origin, 9.0)
	if slot.style == 9: # SOFT: three calm ripples instead of a hard ring
		for ring: int in range(3):
			var wave: float = clampf(travel - ring * 0.18, 0.0, 1.0)
			draw_circle(origin, lerpf(16.0, radius, wave), Color(ink, ink.a * (1.0 - ring * 0.3)), false, 3.0, true)
	else:
		draw_circle(origin, radius, ink, false, 5.0 if slot.style != 2 else 3.0, true)
	if slot.event != &"partial_success":
		draw_line(origin + Vector2(-10, 0), origin + Vector2(-2, 8), ink, 5.0, true)
		draw_line(origin + Vector2(-2, 8), origin + Vector2(13, -10), ink, 5.0, true)
	for index: int in range(slot.count):
		var point: Vector2 = origin + slot.velocities[index] * travel
		if Rect2(Vector2.ZERO, size).has_point(point):
			_draw_particle(slot, index, origin, point, fraction, ink)


const CONFETTI_COLORS: Array[Color] = [Color("#FF8BA0"), Color("#FFD34D"), Color("#36DDE8"), Color("#B879FF"), Color("#36F59B")]


## Each effect pack has its own particle silhouette, matching its shop artwork.
func _draw_particle(slot: Slot, index: int, origin: Vector2, point: Vector2, fraction: float, ink: Color) -> void:
	var fade: float = 1.0 - fraction * 0.45
	var heading: Vector2 = (point - origin).normalized() if point != origin else Vector2.RIGHT
	var spin: float = fraction * 7.0 + index
	match slot.style:
		1: # STAR
			_star(point, (6.0 + index % 3 * 2.0) * fade, spin * 0.3, ink)
		2: # ELECTRIC: jagged bolt pointing outward
			var side: Vector2 = heading.orthogonal() * 5.0
			var tail: Vector2 = point - heading * 22.0
			draw_polyline(PackedVector2Array([tail, tail.lerp(point, 0.4) + side, tail.lerp(point, 0.6) - side, point]),
				Color(ink, ink.a), 3.0, true)
		3: # CONFETTI: tumbling multi-colour strips
			var colour: Color = Color(CONFETTI_COLORS[index % CONFETTI_COLORS.size()], ink.a)
			draw_set_transform(point, spin, Vector2(1.0, absf(cos(spin))))
			draw_rect(Rect2(Vector2(-5, -2.5), Vector2(10, 5)), colour)
			draw_set_transform(Vector2.ZERO)
		4: # DUST: tiny drifting motes with a faint halo
			draw_circle(point + heading.orthogonal() * sin(spin) * 6.0, 1.6 + index % 3, ink, true, -1.0, true)
			draw_circle(point, 5.0 * fade, Color(ink, ink.a * 0.25), true, -1.0, true)
		5: # PIXEL: hard-edged squares snapped to a 4 px grid
			var snapped: Vector2 = (point / 4.0).floor() * 4.0
			draw_rect(Rect2(snapped, Vector2.ONE * (4.0 + index % 2 * 4.0)), ink)
		6: # FIREWORK: streaks trailing back to the burst
			draw_line(point - heading * 18.0 * fade, point, ink, 3.0, true)
			draw_circle(point, 2.5, Color(1, 1, 1, ink.a), true, -1.0, true)
		7: # ICE: sharp shards pointing outward
			var side: Vector2 = heading.orthogonal() * 3.5
			draw_colored_polygon(PackedVector2Array([point + heading * 9.0, point + side, point - heading * 7.0, point - side]),
				ink)
		8: # SPARK: four-point glints
			var arm: float = (5.0 + index % 3 * 2.0) * fade
			draw_line(point + Vector2(-arm, 0), point + Vector2(arm, 0), ink, 2.0, true)
			draw_line(point + Vector2(0, -arm), point + Vector2(0, arm), ink, 2.0, true)
		9: # SOFT: rounded bubbles
			draw_circle(point, (4.0 + index % 3) * fade, Color(ink, ink.a * 0.7), false, 1.5, true)
		_:
			draw_circle(point, (3.0 + float(index % 4)) * fade, ink, true, -1.0, true)


func _star(center: Vector2, radius: float, turn: float, ink: Color) -> void:
	var points := PackedVector2Array()
	for corner: int in range(10):
		var reach: float = radius if corner % 2 == 0 else radius * 0.45
		points.append(center + Vector2.from_angle(turn + corner * TAU / 10.0 - PI / 2.0) * reach)
	draw_colored_polygon(points, ink)


func _draw_failure(slot: Slot, ink: Color) -> void:
	var border := Rect2(Vector2(15, 15), size - Vector2(30, 30))
	draw_rect(border, Color(ink, ink.a * 0.8), false, 5.0)
	var origin: Vector2 = _in_bounds(slot.origin, 26.0)
	if slot.event == &"round_timeout" or slot.strength == 4:
		draw_circle(origin, 18.0, ink, false, 5.0, true)
		draw_line(origin, origin + Vector2(0, -10), ink, 4.0, true)
		draw_line(origin, origin + Vector2(8, 4), ink, 4.0, true)
	elif slot.strength == 2:
		draw_line(origin + Vector2(-14, 9), origin + Vector2(2, -9), ink, 5.0, true)
		draw_line(origin + Vector2(2, -9), origin + Vector2(14, -9), ink, 5.0, true)
		draw_line(origin + Vector2(14, -9), origin + Vector2(14, 3), ink, 5.0, true)
	elif slot.strength == 3:
		draw_circle(origin, 17.0, ink, false, 4.0, true)
		draw_line(origin + Vector2(-8, 8), origin + Vector2(8, -8), ink, 5.0, true)
	elif slot.strength == 5:
		draw_line(origin + Vector2(0, -14), origin + Vector2(0, 3), ink, 6.0, true)
		draw_circle(origin + Vector2(0, 12), 3.0, ink, true, -1.0, true)
	elif slot.strength == 6:
		draw_circle(origin, 18.0, ink, false, 5.0, true)
		draw_line(origin + Vector2(-12, -12), origin + Vector2(12, 12), ink, 5.0, true)
	else:
		draw_line(origin + Vector2(-12, -12), origin + Vector2(12, 12), ink, 6.0, true)
		draw_line(origin + Vector2(12, -12), origin + Vector2(-12, 12), ink, 6.0, true)


func _in_bounds(point: Vector2, margin: float) -> Vector2:
	var inset: Vector2 = Vector2.ONE * margin
	return point.clamp(inset.min(size * 0.5), (size - inset).max(size * 0.5))


func _tone_for_pack(pack: EffectPackDefinition, event: StringName, fallback: Color) -> Color:
	if pack == null:
		return fallback
	match pack.renderer_style:
		1: return DesignTokens.REWARD # STAR
		2: return ShopDesign.CYAN # ELECTRIC
		3: return Color("#FF8BA0") # CONFETTI
		4: return ShopDesign.PURPLE # DUST
		5: return DesignTokens.PRIMARY # PIXEL
		6: return Color("#FFAA70") # FIREWORK
		7: return Color("#9AE5FF") # ICE
		8: return ShopDesign.GOLD # SPARK
		9: return Color("#A3E6C7") # SOFT
		_: return fallback
