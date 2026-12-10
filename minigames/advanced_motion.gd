class_name AdvancedMotion
extends BaseMiniGame

## OS45 moving games: fake_target (tap the real target among moving decoys), target_sequence (tap numbered
## moving targets in order), dual_focus (tap each of two moving balls once it lights up) and precision_stop
## (stop a variable-speed needle inside a shrinking arc). Every object owns a horizontal lane, so touch targets
## never overlap, and every position is a pure function of active time, so movement is frame-rate independent.

const Tier := MiniGameDefinition.Tier
const SURFACE: Color = Color("#171B30")
const INK: Color = Color("#F5F7FF")
const CYAN: Color = Color("#36DDE8")
const PURPLE: Color = Color("#AE83FF")
const MUTED: Color = Color("#5D6788")

enum Role { REAL, DECOY, NUMBERED, LIGHT }

var tier: int
var roles: Array[int] = []
## fake_target decoy look (1 ring without dot, 2 dot without ring); target_sequence number; dual_focus light time.
var styles: Array[int] = []
var numbers: Array[int] = []
var light_at_ms: Array[int] = []
var phases: Array[float] = []
var speeds: Array[float] = []
var cleared: Array[int] = []
## precision_stop
var zone_center: float
var zone_half: float
var spin: float
var wobble: float
var start_angle: float
var _shown_usec: int
var _next_number: int = 1


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	_kind_setup(rng)
	ChallengePrompt.mount(self, prompt_key())
	resized.connect(queue_redraw)
	set_process(false)
	return true


func prompt_key() -> String:
	match context.definition.id:
		&"fake_target": return "FAKE_TARGET"
		&"target_sequence": return "TARGET_SEQUENCE"
		&"dual_focus": return "DUAL_FOCUS"
	return "PRECISION_STOP"


func _kind_setup(rng: RandomNumberGenerator) -> void:
	tier = MiniGameDefinition.tier_for_difficulty(context.difficulty)
	var speed: float = [0.22, 0.3, 0.38, 0.48][tier]
	match context.definition.id:
		&"fake_target":
			var count: int = [3, 4, 5, 6][tier]
			var real: int = rng.randi_range(0, count - 1)
			for index: int in count:
				roles.append(Role.REAL if index == real else Role.DECOY)
				# Easy decoys are solid; Normal lack the dot; Hard and Expert mix both near-misses.
				styles.append(0 if index == real else [0, 1, rng.randi_range(1, 2), rng.randi_range(1, 2)][tier])
		&"target_sequence":
			var count: int = [2, 3, 3, 4][tier]
			var decoys: int = [0, 0, 1, 2][tier]
			var lanes: Array[int] = SeededChoiceGenerator.order(count + decoys, rng)
			roles.resize(count + decoys)
			numbers.resize(count + decoys)
			for index: int in count + decoys:
				roles[lanes[index]] = Role.NUMBERED if index < count else Role.DECOY
				numbers[lanes[index]] = index + 1 if index < count else 0
		&"dual_focus":
			var decoys: int = [0, 0, 1, 2][tier]
			var lanes: Array[int] = SeededChoiceGenerator.order(2 + decoys, rng)
			roles.resize(2 + decoys)
			light_at_ms.resize(2 + decoys)
			light_at_ms.fill(-1)
			var first: int = roundi(context.duration_ms * rng.randf_range(0.12, 0.28))
			var gap: int = roundi(context.duration_ms * [rng.randf_range(0.15, 0.25), rng.randf_range(0.1, 0.2),
				rng.randf_range(0.06, 0.15), rng.randf_range(0.03, 0.1)][tier])
			for index: int in 2 + decoys:
				roles[lanes[index]] = Role.LIGHT if index < 2 else Role.DECOY
				if index < 2:
					light_at_ms[lanes[index]] = first + gap * index
		&"precision_stop":
			spin = [2.4, 2.8, 3.2, 3.6][tier]
			wobble = [0.0, 0.3, 0.5, 0.6][tier]
			zone_half = [0.48, 0.4, 0.34, 0.3][tier]
			start_angle = rng.randf_range(0.0, TAU)
			# The zone sits where the needle is part-way through the round, so it is always reachable in time.
			zone_center = wrapf(needle_angle(roundi(context.duration_ms * rng.randf_range(0.3, 0.55)) * 1000), 0.0, TAU)
	for index: int in roles.size():
		phases.append(rng.randf_range(0.0, 1.0))
		speeds.append(speed * rng.randf_range(0.85, 1.15) * (1.0 if rng.randi_range(0, 1) == 0 else -1.0))


func is_challenge_valid() -> bool:
	match context.definition.id:
		&"fake_target":
			return roles.count(Role.REAL) == 1 and styles[roles.find(Role.REAL)] == 0
		&"target_sequence":
			for number: int in range(1, roles.count(Role.NUMBERED) + 1):
				if numbers.count(number) != 1:
					return false
			return roles.count(Role.NUMBERED) >= 2
		&"dual_focus":
			var lights: Array[int] = light_at_ms.filter(func(at: int) -> bool: return at >= 0)
			# Both lights come on early enough to leave at least 40% of the round for the taps.
			return lights.size() == 2 and lights.max() <= context.duration_ms * 0.6
		&"precision_stop":
			var inside_ms: int = 0
			for ms: int in range(0, context.duration_ms, 5):
				if in_zone(ms * 1000):
					inside_ms += 5
			return inside_ms >= 150 and spin > wobble * 2.0
	return false


func reaction_cue_usec() -> int:
	if context.definition.id == &"dual_focus":
		return light_at_ms.filter(func(at: int) -> bool: return at >= 0).min() * 1000
	return -1 if context.definition.id == &"precision_stop" else 0


func start() -> void:
	super()
	set_process(true)


func _process(_delta: float) -> void:
	_shown_usec = context.active_elapsed_usec()
	queue_redraw()


func set_suspended(suspended: bool) -> void:
	super(suspended)
	if suspended and _active:
		_shown_usec = context.active_elapsed_usec()
		queue_redraw()


func cancel() -> void:
	super()
	set_process(false)


func play_area() -> Rect2:
	return Rect2(Vector2(12.0, size.y * 0.25), Vector2(maxf(0.0, size.x - 24.0), maxf(0.0, size.y * 0.75 - 12.0)))


func lane(index: int) -> Rect2:
	var area: Rect2 = play_area()
	var height: float = area.size.y / maxi(1, roles.size())
	return Rect2(area.position + Vector2(0.0, height * index), Vector2(area.size.x, height))


func radius() -> float:
	var area: Rect2 = play_area()
	return minf(minf(90.0, area.size.x * 0.12), area.size.y / maxi(1, roles.size()) * 0.4)


## Triangle-wave sweep across the lane: a pure function of time, so a slow frame never skips a position.
func center_at(index: int, elapsed_usec: int) -> Vector2:
	var row: Rect2 = lane(index)
	var r: float = radius()
	var u: float = fposmod(phases[index] + speeds[index] * elapsed_usec * 0.000001, 1.0)
	var sweep: float = 1.0 - absf(u * 2.0 - 1.0)
	return Vector2(row.position.x + r + (row.size.x - r * 2.0) * sweep, row.get_center().y)


func needle_angle(elapsed_usec: int) -> float:
	var seconds: float = elapsed_usec * 0.000001
	return start_angle + spin * seconds + wobble * sin(seconds * 2.0)


func in_zone(elapsed_usec: int) -> bool:
	return absf(angle_difference(needle_angle(elapsed_usec), zone_center)) <= zone_half


func lit(index: int, elapsed_usec: int) -> bool:
	return light_at_ms[index] >= 0 and elapsed_usec >= light_at_ms[index] * 1000


func submit_input(input: InputEvent) -> void:
	var point: Vector2 = TouchTarget.press(self, input)
	if not play_area().has_point(point):
		return
	var now: int = context.active_elapsed_usec()
	_shown_usec = now
	queue_redraw()
	if context.definition.id == &"precision_stop":
		if in_zone(now):
			finish()
		else:
			fail(&"ROUND_BAD_TIMING")
		return
	var hit: int = -1
	for index: int in roles.size():
		if index not in cleared and point.distance_to(center_at(index, now)) <= radius() * 1.15:
			hit = index
	if hit < 0:
		return
	match roles[hit]:
		Role.REAL:
			finish()
		Role.DECOY:
			fail(&"ROUND_DECOY")
		Role.NUMBERED:
			if numbers[hit] != _next_number:
				fail(&"ROUND_WRONG_SEQUENCE")
				return
			_advance(hit, now)
		Role.LIGHT:
			if not lit(hit, now):
				fail(&"ROUND_TOO_EARLY")
				return
			_advance(hit, now)


func _advance(index: int, now: int) -> void:
	note_reaction(now)
	cleared.append(index)
	_next_number += 1
	var goal: int = roles.count(Role.NUMBERED) + roles.count(Role.LIGHT)
	if cleared.size() == goal:
		finish()
	else:
		report_progress()


## Correct taps as [active usec, local point], used by tests and never shown to the player.
func solution() -> Array:
	match context.definition.id:
		&"fake_target":
			return [[0, center_at(roles.find(Role.REAL), 0)]]
		&"target_sequence":
			var steps: Array = []
			for number: int in range(1, roles.count(Role.NUMBERED) + 1):
				var at: int = (number - 1) * 50000
				steps.append([at, center_at(numbers.find(number), at)])
			return steps
		&"dual_focus":
			var steps: Array = []
			for index: int in roles.size():
				if roles[index] == Role.LIGHT:
					var at: int = light_at_ms[index] * 1000 + 1000
					steps.append([at, center_at(index, at)])
			steps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			return steps
	for ms: int in range(0, context.duration_ms, 5):
		if in_zone(ms * 1000) and in_zone(ms * 1000 + 20000):
			return [[ms * 1000 + 10000, play_area().get_center()]]
	return []


## One wrong tap as [active usec, local point, failure reason].
func mistake() -> Array:
	match context.definition.id:
		&"fake_target":
			return [0, center_at(roles.find(Role.DECOY), 0), &"ROUND_DECOY"]
		&"target_sequence":
			return [0, center_at(numbers.find(2), 0), &"ROUND_WRONG_SEQUENCE"]
		&"dual_focus":
			return [0, center_at(roles.find(Role.LIGHT), 0), &"ROUND_TOO_EARLY"]
	for ms: int in range(0, context.duration_ms, 5):
		if not in_zone(ms * 1000) and not in_zone(ms * 1000 + 20000) and not in_zone(maxi(0, ms - 20) * 1000):
			return [ms * 1000, play_area().get_center(), &"ROUND_BAD_TIMING"]
	return []


func _draw() -> void:
	var area: Rect2 = play_area()
	if not area.has_area():
		return
	draw_rect(area, SURFACE)
	if context.definition.id == &"precision_stop":
		_draw_dial(area)
		return
	var r: float = radius()
	for index: int in roles.size():
		if index in cleared:
			continue
		var center: Vector2 = center_at(index, _shown_usec)
		match roles[index]:
			Role.REAL:
				_draw_target(center, r, 0)
			Role.DECOY:
				_draw_target(center, r, styles[index] if not styles.is_empty() else 0) if context.definition.id == &"fake_target" \
					else draw_circle(center, r, MUTED, true, -1.0, true)
			Role.NUMBERED:
				draw_circle(center, r, PURPLE, true, -1.0, true)
				_label(str(numbers[index]), center, roundi(r))
			Role.LIGHT:
				draw_circle(center, r, CYAN if lit(index, _shown_usec) else MUTED, true, -1.0, true)


## Real target: ring with a centre dot. Decoy 0: solid disc, 1: ring only, 2: dot only.
func _draw_target(center: Vector2, r: float, style: int) -> void:
	if style == 0 and roles.has(Role.REAL) and center == center_at(roles.find(Role.REAL), _shown_usec):
		draw_arc(center, r * 0.8, 0.0, TAU, 40, CYAN, r * 0.28, true)
		draw_circle(center, r * 0.22, CYAN, true, -1.0, true)
	elif style == 1:
		draw_arc(center, r * 0.8, 0.0, TAU, 40, CYAN, r * 0.28, true)
	elif style == 2:
		draw_circle(center, r * 0.22, CYAN, true, -1.0, true)
		draw_arc(center, r * 0.8, 0.0, TAU, 40, MUTED, r * 0.1, true)
	else:
		draw_circle(center, r * 0.9, MUTED, true, -1.0, true)


func _draw_dial(area: Rect2) -> void:
	var center: Vector2 = area.get_center()
	var r: float = minf(area.size.x, area.size.y) * 0.38
	draw_arc(center, r, 0.0, TAU, 64, MUTED, r * 0.12, true)
	draw_arc(center, r, zone_center - zone_half, zone_center + zone_half, 24, Color("#34D399"), r * 0.16, true)
	var angle: float = needle_angle(_shown_usec)
	draw_line(center, center + Vector2.from_angle(angle) * r * 1.05, INK, r * 0.05, true)
	draw_circle(center, r * 0.08, INK, true, -1.0, true)


func _label(text: String, center: Vector2, font_size: int) -> void:
	var font: Font = get_theme_default_font()
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(center.x - width * 0.5, center.y + font_size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)
