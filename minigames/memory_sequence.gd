class_name MemorySequence
extends ChoiceGrid

## OS45 multi-step grid games: memory_grid (tap every lit cell), path_memory (repeat a lit path),
## reverse_memory (repeat a lit sequence backwards) and number_hunt (tap numbers in order).
## Preview and response are separate phases: cells light only before start(); the timer runs afterwards.

const Tier := MiniGameDefinition.Tier

var tier: int
var columns: int = 3
var rows: int = 3
## Cell indices in the order they must be tapped (memory_grid accepts any order).
var required: Array[int] = []
## number_hunt: the number shown in each cell, or -1 for an empty cell. reverse_memory: the symbol per cell.
var numbers: Array[int] = []
var symbols: Array[int] = []
var done: Array[int] = []
var _tracker := MultiTapTracker.new()
var _preview_started_usec: int = -1


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	_kind = context.definition.id
	tier = MiniGameDefinition.tier_for_difficulty(context.difficulty)
	var key: String
	match _kind:
		&"memory_grid":
			key = "MEMORY_GRID"
			_grid([3, 3, 4, 4][tier])
			required = SeededChoiceGenerator.order(columns * rows, rng).slice(0, [3, 4, 5, 6][tier])
		&"path_memory":
			key = "PATH_MEMORY"
			_grid([3, 3, 4, 4][tier])
			required = path(rng, columns, [3, 4, 5, 6][tier])
		&"reverse_memory":
			key = "REVERSE_MEMORY"
			_grid([2, 3, 3, 3][tier])
			required = SeededChoiceGenerator.order(columns * rows, rng).slice(0, [3, 4, 5, 6][tier])
			for index: int in columns * rows:
				symbols.append(rng.randi_range(0, 3))
		&"number_hunt":
			_grid([2, 3, 3, 3][tier])
			var count: int = [4, 5, 5, 6][tier]
			var descending: bool = tier == Tier.EXPERT
			key = "NUMBER_HUNT_DOWN" if descending else "NUMBER_HUNT_UP"
			var values: Array[int] = []
			var value: int = rng.randi_range(1, 5)
			for index: int in count:
				values.append(value)
				# Hard and Expert skip numbers, so the next target has to be searched for.
				value += 1 if tier < Tier.HARD else rng.randi_range(2, 5)
			if descending:
				values.reverse()
			var cells_order: Array[int] = SeededChoiceGenerator.order(columns * rows, rng)
			numbers.resize(columns * rows)
			numbers.fill(-1)
			for index: int in count:
				numbers[cells_order[index]] = values[index]
				required.append(cells_order[index])
		_:
			return false
	build_grid(key)
	return true


func _grid(side: int) -> void:
	columns = side
	rows = side


## A random orthogonal walk without revisits; restarts are bounded and a row snake is the fallback.
static func path(rng: RandomNumberGenerator, side: int, length: int) -> Array[int]:
	for attempt: int in 24:
		var walk: Array[int] = [rng.randi_range(0, side * side - 1)]
		while walk.size() < length:
			var here: int = walk.back()
			var options: Array[int] = []
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var cell := Vector2i(here % side, here / side) + step
				var index: int = cell.y * side + cell.x
				if cell.x >= 0 and cell.y >= 0 and cell.x < side and cell.y < side and index not in walk:
					options.append(index)
			if options.is_empty():
				break
			walk.append(options[rng.randi_range(0, options.size() - 1)])
		if walk.size() == length:
			return walk
	var snake: Array[int] = []
	for index: int in length:
		@warning_ignore("integer_division")
		var row: int = index / side
		snake.append(row * side + (index % side if row % 2 == 0 else side - 1 - index % side))
	return snake


func is_challenge_valid() -> bool:
	var cell_count: int = columns * rows
	if cells.size() != cell_count or required.is_empty() or required.size() > cell_count:
		return false
	var seen: Dictionary = {}
	for index: int in required:
		if index < 0 or index >= cell_count or seen.has(index):
			return false
		seen[index] = true
	match _kind:
		&"path_memory":
			for step: int in range(1, required.size()):
				var a := Vector2i(required[step - 1] % columns, required[step - 1] / columns)
				var b := Vector2i(required[step] % columns, required[step] / columns)
				if absi(a.x - b.x) + absi(a.y - b.y) != 1:
					return false
		&"number_hunt":
			for step: int in range(1, required.size()):
				var before: int = numbers[required[step - 1]]
				var after: int = numbers[required[step]]
				if (after <= before) if tier < Tier.EXPERT else (after >= before):
					return false
			return numbers.count(-1) == cell_count - required.size()
	return context.definition.minimum_preview_ms >= required.size() * 200 or _kind == &"number_hunt"


## Required taps, in order, for help text and tests.
func expected_taps() -> Array[int]:
	var taps: Array[int] = required.duplicate()
	if _kind == &"reverse_memory":
		taps.reverse()
	return taps


func reaction_cue_usec() -> int:
	return 0


func begin_preview() -> void:
	if _kind != &"number_hunt":
		_preview_started_usec = Time.get_ticks_usec()
		set_process(true)


func start() -> void:
	super()
	_preview_started_usec = -1
	set_process(false)
	queue_redraw()


func _process(_delta: float) -> void:
	queue_redraw()


## Which cell is lit right now during the preview (memory_grid lights all of them at once).
## shortcut: like count_flashes, the preview runs on the wall clock; a pause mid-preview does not freeze it.
func lit(index: int) -> bool:
	if _preview_started_usec < 0 or index not in required:
		return false
	if _kind == &"memory_grid":
		return true
	@warning_ignore("integer_division")
	var elapsed_ms: int = (Time.get_ticks_usec() - _preview_started_usec) / 1000
	var period: int = maxi(200, context.definition.minimum_preview_ms / required.size())
	var slot: int = elapsed_ms / period
	return slot < required.size() and required[slot] == index and elapsed_ms % period < period * 3 / 4


func _layout() -> void:
	layout_choices(columns, rows, 0.2 if rows >= 4 else 0.25)


func draw_choice(index: int, cell: Rect2) -> void:
	var cleared: bool = index in done
	draw_card(cell, COLORS[1] if cleared else ArenaPremiumTheme.BORDER)
	var center: Vector2 = cell.get_center()
	var radius: float = cell.size.x * 0.28
	if lit(index):
		draw_circle(center, radius, COLORS[2], true, -1.0, true)
	if _kind == &"reverse_memory":
		ProceduralShapeRenderer.draw_mark(self, symbols[index], center, radius * 0.7,
			Color.WHITE if lit(index) else COLORS[symbols[index]])
	elif _kind == &"number_hunt" and numbers[index] >= 0:
		draw_label(str(numbers[index]), center, roundi(cell.size.x * 0.36))
	if cleared:
		draw_circle(center, radius * 0.4, COLORS[1], true, -1.0, true)


func submit_input(input: InputEvent) -> void:
	var index: int = choice_index(_tracker.press(self, input))
	if index < 0 or index in done or (_kind == &"number_hunt" and numbers[index] < 0):
		return
	var taps: Array[int] = expected_taps()
	var accepted: bool = index in required if _kind == &"memory_grid" else index == taps[done.size()]
	if not accepted:
		fail(&"ROUND_WRONG_CELL" if _kind == &"memory_grid" else &"ROUND_WRONG_SEQUENCE")
		return
	note_reaction(context.active_elapsed_usec())
	done.append(index)
	queue_redraw()
	if done.size() == required.size():
		finish()
	else:
		report_progress()


func set_suspended(suspended: bool) -> void:
	super(suspended)
	_tracker.reset()


func cancel() -> void:
	super()
	_tracker.reset()
