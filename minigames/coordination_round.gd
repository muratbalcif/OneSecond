class_name CoordinationRound
extends BaseMiniGame

## OS46 movement games: multi_tracker, rhythm_tap, swipe_combo and trace_path. Everything that moves is a pure
## function of the active round time, so a slow frame cannot change the outcome.

const Tier := MiniGameDefinition.Tier
const SURFACE: Color = Color("#171B30")
const INK: Color = Color("#F5F7FF")
const CYAN: Color = Color("#36DDE8")
const PURPLE: Color = Color("#AE83FF")
const MUTED: Color = Color("#5D6788")
const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
## Share of the round spent shuffling in multi_tracker; the rest is for answering.
const SHUFFLE_SHARE: float = 0.5

var tier: int
var data: Dictionary = {}
var done: Array[int] = []
var _kind: StringName
var _shown_usec: int = 0
var _swipe := SwipeRecognizer.new()
var _pointer: int = MultiTapTracker.NONE
var _last_point: Vector2


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	_kind = context.definition.id
	tier = MiniGameDefinition.tier_for_difficulty(context.difficulty)
	match _kind:
		&"multi_tracker":
			var count: int = [3, 4, 5, 6][tier]
			var swaps: Array = []
			var pairs: Array = neighbours(count)
			var previous: int = -1
			for index: int in [2, 3, 4, 5][tier]:
				var pick: int = rng.randi_range(0, pairs.size() - 1)
				if pick == previous:
					pick = (pick + 1) % pairs.size() # Undoing the last swap would waste it.
				previous = pick
				swaps.append(pairs[pick])
			data = {"count": count, "swaps": swaps, "tracked": SeededChoiceGenerator.order(count, rng).slice(0, [1, 1, 2, 2][tier])}
		&"rhythm_tap":
			var count: int = [3, 4, 5, 6][tier]
			var first: int = roundi(context.duration_ms * 0.2)
			var room: float = context.duration_ms * 0.68
			var gaps: Array[float] = []
			var sum: float = 0.0
			for index: int in count - 1:
				# Hard and Expert mix long and short gaps instead of a steady beat.
				gaps.append(1.0 if tier < Tier.HARD else [1.0, 1.6][rng.randi_range(0, 1)])
				sum += gaps.back()
			var stretch: float = rng.randf_range(0.82, 1.0)
			var beats: Array[int] = [first]
			for gap: float in gaps:
				beats.append(beats.back() + roundi(room * stretch * gap / sum))
			data = {"beats": beats, "window": [150, 130, 115, 100][tier]}
		&"swipe_combo":
			var steps: Array[int] = []
			for index: int in [2, 3, 4, 5][tier]:
				steps.append(rng.randi_range(0, 3))
			data = {"steps": steps}
		&"trace_path":
			var side: int = [3, 3, 4, 4][tier]
			data = {"side": side, "path": MemorySequence.path(rng, side, [3, 4, 5, 6][tier])}
		_:
			return false
	ChallengePrompt.mount(self, String(_kind).to_upper())
	resized.connect(queue_redraw)
	set_process(false)
	return true


func is_challenge_valid() -> bool:
	match _kind:
		&"multi_tracker":
			var pace: float = context.duration_ms * SHUFFLE_SHARE / data["swaps"].size()
			return pace >= 250.0 and data["tracked"].size() < data["count"] \
				and data["swaps"].all(func(pair: Array) -> bool: return pair[0] != pair[1])
		&"rhythm_tap":
			var beats: Array = data["beats"]
			for index: int in range(1, beats.size()):
				# Windows may not touch, otherwise one tap could belong to two beats.
				if beats[index] - beats[index - 1] <= data["window"] * 2 + 20:
					return false
			return beats[0] > data["window"] and beats.back() + data["window"] < context.duration_ms
		&"swipe_combo":
			return data["steps"].size() >= 2
		&"trace_path":
			var side: int = data["side"]
			for index: int in range(1, data["path"].size()):
				var a: Vector2i = _cell(data["path"][index - 1], side)
				var b: Vector2i = _cell(data["path"][index], side)
				if absi(a.x - b.x) + absi(a.y - b.y) != 1:
					return false
			return data["path"].size() >= 3
	return false


func reaction_cue_usec() -> int:
	return -1 if _kind in [&"rhythm_tap", &"multi_tracker"] else 0


func start() -> void:
	super()
	set_process(true)
	queue_redraw()


func _process(_delta: float) -> void:
	_shown_usec = context.active_elapsed_usec()
	queue_redraw()


func set_suspended(suspended: bool) -> void:
	super(suspended)
	_swipe.reset()
	_pointer = MultiTapTracker.NONE


func cancel() -> void:
	super()
	set_process(false)


## A beat that went by without a tap ends the round as soon as its window closes.
func advance_active(elapsed_usec: int) -> void:
	if _kind != &"rhythm_tap" or done.size() >= data["beats"].size():
		return
	if elapsed_usec > (data["beats"][done.size()] + data["window"]) * 1000:
		fail(&"ROUND_MISSED_BEAT")


func submit_input(input: InputEvent) -> void:
	match _kind:
		&"multi_tracker": _tap_tracked(TouchTarget.press(self, input))
		&"rhythm_tap":
			if play_area().has_point(TouchTarget.press(self, input)):
				_tap_beat()
		&"swipe_combo":
			var direction: Vector2i = _swipe.accept(input, self, context.active_elapsed_usec())
			if direction != Vector2i.ZERO:
				if direction == DIRECTIONS[data["steps"][done.size()]]:
					_advance(done.size(), data["steps"].size())
				else:
					fail(&"ROUND_WRONG_DIRECTION")
		&"trace_path": _trace(input)


func _advance(step: int, goal: int) -> void:
	note_reaction(context.active_elapsed_usec())
	done.append(step)
	queue_redraw()
	if done.size() == goal:
		finish()
	else:
		report_progress()


func play_area() -> Rect2:
	return Rect2(Vector2(12.0, size.y * 0.25), Vector2(maxf(0.0, size.x - 24.0), maxf(0.0, size.y * 0.75 - 12.0)))


# --- multi_tracker -------------------------------------------------------------------------------------

func shuffle_ms() -> int:
	return roundi(context.duration_ms * SHUFFLE_SHARE)


static func columns_for(count: int) -> int:
	return 2 if count <= 4 else 3


## Only discs next to each other trade places, so a moving disc never crosses one that stands still.
static func neighbours(count: int) -> Array:
	var columns: int = columns_for(count)
	var pairs: Array = []
	for slot: int in count:
		if slot % columns < columns - 1 and slot + 1 < count:
			pairs.append([slot, slot + 1])
		if slot + columns < count:
			pairs.append([slot, slot + columns])
	return pairs


## Slot of every disc after the first `swaps` swaps.
func slots_after(swaps: int) -> Array[int]:
	var slots: Array[int] = []
	slots.assign(range(data["count"]))
	for index: int in swaps:
		var pair: Array = data["swaps"][index]
		var left: int = slots.find(pair[0])
		var right: int = slots.find(pair[1])
		slots[left] = pair[1]
		slots[right] = pair[0]
	return slots


func slot_center(slot: int) -> Vector2:
	var area: Rect2 = play_area()
	var columns: int = columns_for(data["count"])
	var rows: int = ceili(data["count"] / float(columns))
	@warning_ignore("integer_division")
	return area.position + Vector2((slot % columns + 0.5) / columns, (slot / columns + 0.5) / rows) * area.size


func disc_radius() -> float:
	var area: Rect2 = play_area()
	return minf(area.size.x / 3.0, area.size.y / 3.0) * 0.25


func disc_center(disc: int, elapsed_usec: int) -> Vector2:
	var count: int = data["swaps"].size()
	var progress: float = clampf(elapsed_usec / (shuffle_ms() * 1000.0), 0.0, 1.0) * count
	var finished: int = mini(floori(progress), count)
	var slot: int = slots_after(finished)[disc]
	if finished == count:
		return slot_center(slot)
	var pair: Array = data["swaps"][finished]
	if slot not in pair:
		return slot_center(slot)
	var from: Vector2 = slot_center(slot)
	var to: Vector2 = slot_center(pair[1] if slot == pair[0] else pair[0])
	# Each disc keeps to its own side of the line between them, so they pass without touching.
	var turn: float = PI * smoothstep(0.0, 1.0, progress - finished)
	var middle: Vector2 = (from + to) * 0.5
	return middle + (from - middle) * cos(turn) + (from - middle).normalized().orthogonal() * disc_radius() * 1.08 * sin(turn)


func _tap_tracked(point: Vector2) -> void:
	if not point.is_finite() or context.active_elapsed_usec() < shuffle_ms() * 1000:
		return
	for disc: int in data["count"]:
		if disc not in done and point.distance_to(disc_center(disc, shuffle_ms() * 1000)) <= disc_radius() * 1.3:
			if disc in data["tracked"]:
				_advance(disc, data["tracked"].size())
			else:
				fail(&"ROUND_WRONG_CHOICE")
			return


# --- rhythm_tap ----------------------------------------------------------------------------------------

func _tap_beat() -> void:
	@warning_ignore("integer_division")
	var now: int = context.active_elapsed_usec() / 1000
	if absi(now - data["beats"][done.size()]) <= data["window"]:
		_advance(done.size(), data["beats"].size())
	else:
		fail(&"ROUND_BAD_TIMING")


# --- trace_path ----------------------------------------------------------------------------------------

static func _cell(index: int, side: int) -> Vector2i:
	@warning_ignore("integer_division")
	return Vector2i(index % side, index / side)


func node_center(index: int) -> Vector2:
	var area: Rect2 = play_area()
	var side: int = data["side"]
	return area.position + (Vector2(_cell(index, side)) + Vector2.ONE * 0.5) * area.size / side


func corridor() -> float:
	return minf(play_area().size.x, play_area().size.y) / data["side"] * 0.4


func _trace(input: InputEvent) -> void:
	if input.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var path: Array = data["path"]
	if input is InputEventScreenTouch or (input is InputEventMouseButton and input.button_index == MOUSE_BUTTON_LEFT):
		var pointer: int = input.index if input is InputEventScreenTouch else MultiTapTracker.MOUSE
		if input.pressed and not input.canceled:
			var point: Vector2 = TouchTarget.local_point(self, input.position)
			if _pointer == MultiTapTracker.NONE and point.distance_to(node_center(path[0])) <= corridor():
				_pointer = pointer
				_last_point = point
				if done.is_empty():
					_advance(path[0], path.size())
		elif pointer == _pointer:
			_pointer = MultiTapTracker.NONE
			fail(&"ROUND_EARLY_RELEASE")
		return
	var dragging: bool = (input is InputEventScreenDrag and input.index == _pointer) \
		or (input is InputEventMouseMotion and _pointer == MultiTapTracker.MOUSE)
	if not dragging:
		return
	var target: Vector2 = TouchTarget.local_point(self, input.position)
	var from: Vector2 = _last_point
	# Check the whole movement since the last event, so a fast finger can neither skip a node nor cut a corner.
	var samples: int = maxi(1, ceili(from.distance_to(target) / maxf(1.0, corridor() * 0.25)))
	for sample: int in range(1, samples + 1):
		_last_point = from.lerp(target, sample / float(samples))
		if not _inside_path(_last_point):
			fail(&"ROUND_LEFT_PATH")
			return
		if done.size() < path.size() and _last_point.distance_to(node_center(path[done.size()])) <= corridor() * 0.8:
			_advance(path[done.size()], path.size())
			if done.size() == path.size():
				return


func _inside_path(point: Vector2) -> bool:
	for index: int in range(1, data["path"].size()):
		var a: Vector2 = node_center(data["path"][index - 1])
		var b: Vector2 = node_center(data["path"][index])
		if point.distance_to(Geometry2D.get_closest_point_to_segment(point, a, b)) <= corridor():
			return true
	return false


# --- Drawing -------------------------------------------------------------------------------------------

func _draw() -> void:
	var area: Rect2 = play_area()
	if not area.has_area():
		return
	draw_rect(area, SURFACE)
	match _kind:
		&"multi_tracker":
			for disc: int in data["count"]:
				var center: Vector2 = disc_center(disc, _shown_usec)
				var tracked: bool = disc in data["tracked"] and (not _active or disc in done)
				draw_circle(center, disc_radius(), CYAN if tracked else PURPLE, true, -1.0, true)
				if tracked:
					draw_circle(center, disc_radius() * 0.35, INK, true, -1.0, true)
		&"rhythm_tap": _draw_beats(area)
		&"swipe_combo":
			var steps: Array = data["steps"]
			var span: float = minf(area.size.x / steps.size() * 0.86, area.size.y * 0.5)
			for index: int in steps.size():
				var tone: Color = Color("#34D399") if index < done.size() else CYAN if index == done.size() else MUTED
				DirectionIndicator.draw_arrow(self, area.position + Vector2(area.size.x * (index + 0.5) / steps.size(), area.size.y * 0.5),
					DIRECTIONS[steps[index]], span, tone)
		&"trace_path":
			var path: Array = data["path"]
			for index: int in range(1, path.size()):
				var tone: Color = CYAN if index < done.size() else MUTED
				draw_line(node_center(path[index - 1]), node_center(path[index]), tone, corridor() * 1.1, true)
			for index: int in path.size():
				draw_circle(node_center(path[index]), corridor() * 0.55, CYAN if index < done.size() else MUTED, true, -1.0, true)
			draw_circle(node_center(path[0]), corridor() * 0.34, INK, true, -1.0, true)
			draw_arc(node_center(path.back()), corridor() * 0.42, 0.0, TAU, 32, INK, corridor() * 0.12, true)


func _draw_beats(area: Rect2) -> void:
	var line_y: float = area.position.y + area.size.y * 0.78
	var radius: float = minf(area.size.x * 0.11, area.size.y * 0.09)
	@warning_ignore("integer_division")
	var now: int = _shown_usec / 1000
	var speed: float = area.size.y * 0.7 / 900.0
	draw_arc(Vector2(area.get_center().x, line_y), radius * 1.25, 0.0, TAU, 40, INK, radius * 0.18, true)
	draw_line(Vector2(area.position.x, line_y), Vector2(area.end.x, line_y), MUTED, radius * 0.1, true)
	for index: int in data["beats"].size():
		var y: float = line_y - (data["beats"][index] - now) * speed
		if index >= done.size() and y > area.position.y + radius and y < area.end.y - radius:
			draw_circle(Vector2(area.get_center().x, y), radius, CYAN if index == done.size() else PURPLE, true, -1.0, true)


## Correct play as [active usec, local point, phase] with phase tap, press, drag, release or a swipe direction.
func solution() -> Array:
	match _kind:
		&"multi_tracker":
			var at: int = shuffle_ms() * 1000 + 1000
			return data["tracked"].map(func(disc: int) -> Array: return [at, disc_center(disc, at), "tap"])
		&"rhythm_tap":
			return data["beats"].map(func(beat: int) -> Array: return [beat * 1000, play_area().get_center(), "tap"])
		&"swipe_combo":
			return data["steps"].map(func(step: int) -> Array: return [0, play_area().get_center(), DIRECTIONS[step]])
	var steps: Array = []
	for index: int in data["path"].size():
		steps.append([0, node_center(data["path"][index]), "press" if index == 0 else "drag"])
	return steps


func mistake() -> Array:
	match _kind:
		&"multi_tracker":
			var at: int = shuffle_ms() * 1000 + 1000
			for disc: int in data["count"]:
				if disc not in data["tracked"]:
					return [[at, disc_center(disc, at), "tap", &"ROUND_WRONG_CHOICE"]]
		&"rhythm_tap":
			return [[0, play_area().get_center(), "tap", &"ROUND_BAD_TIMING"]]
		&"swipe_combo":
			return [[0, play_area().get_center(), -DIRECTIONS[data["steps"][0]], &"ROUND_WRONG_DIRECTION"]]
	return [[0, node_center(data["path"][0]), "press", &"ROUND_LEFT_PATH"],
		[0, play_area().position - Vector2.ONE * corridor() * 3.0, "drag", &"ROUND_LEFT_PATH"]]
