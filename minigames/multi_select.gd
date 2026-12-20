class_name MultiSelect
extends ChoiceGrid

## OS46 several-tap games: hidden_objects, make_sum, pop_all, word_scramble and alternating_targets.
## `required` lists the cells to tap; only word_scramble and alternating_targets care about the order.

const Tier := MiniGameDefinition.Tier

var tier: int
var data: Dictionary = {}
var required: Array[int] = []
var done: Array[int] = []
var columns: int = 3
var rows: int = 3
var labels: Array[String] = []


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	_kind = context.definition.id
	tier = MiniGameDefinition.tier_for_difficulty(context.difficulty)
	match _kind:
		&"hidden_objects":
			columns = [3, 4, 4, 5][tier]
			rows = [3, 4, 5, 5][tier]
			var marks: Array[int] = SeededChoiceGenerator.order(ProceduralShapeRenderer.MARKS, rng)
			var board: Array[int] = []
			for index: int in columns * rows:
				board.append(marks[rng.randi_range(1, marks.size() - 1)])
			required = SeededChoiceGenerator.order(board.size(), rng).slice(0, [2, 3, 4, 5][tier])
			for index: int in required:
				board[index] = marks[0]
			data = {"target": marks[0], "board": board}
		&"make_sum": _sum(rng)
		&"pop_all":
			var bubbles: int = [2, 3, 4, 5][tier]
			var spikes: int = [0, 0, 1, 2][tier]
			var slots: Array[int] = SeededChoiceGenerator.order(9, rng).slice(0, bubbles + spikes)
			required = slots.slice(0, bubbles)
			var shift: Array[Vector2] = []
			for index: int in 9:
				shift.append(Vector2(rng.randf_range(-0.09, 0.09), rng.randf_range(-0.09, 0.09)))
			data = {"spikes": slots.slice(bubbles), "shift": shift}
		&"word_scramble":
			var locale: String = WordBank.language()
			var words: Array = WordBank.list("scramble4" if tier < Tier.HARD else "scramble5", locale)
			var word: String = words[rng.randi_range(0, words.size() - 1)]
			columns = word.length()
			rows = 1
			var order: Array[int] = SeededChoiceGenerator.order(word.length(), rng)
			labels.resize(word.length())
			for index: int in word.length():
				labels[order[index]] = word[index]
			if "".join(labels) == word:
				labels.reverse()
			# Easy shows the word, Normal its first two letters, Hard the first one, Expert none.
			data = {"word": word, "hint": [word.length(), 2, 1, 0][tier]}
			required = _spelling(word)
		&"alternating_targets":
			columns = 2
			rows = 1
			var first: int = rng.randi_range(0, 1)
			for index: int in [3, 4, 6, 8][tier] + rng.randi_range(0, 1):
				required.append((first + index) % 2)
			# Each side sits at its own height, so the two thumbs never learn one fixed spot.
			data = {"guided": tier < Tier.HARD, "lift": [rng.randi_range(0, 5), rng.randi_range(0, 5)]}
		_:
			return false
	build_grid(String(_kind).to_upper())
	return true


## Tiles in spelling order; repeated letters are interchangeable when tapped.
func _spelling(word: String) -> Array[int]:
	var order: Array[int] = []
	for letter: String in word:
		for index: int in labels.size():
			if labels[index] == letter and index not in order:
				order.append(index)
				break
	return order


func _sum(rng: RandomNumberGenerator) -> void:
	columns = [2, 3, 3, 3][tier]
	rows = [2, 2, 2, 3][tier]
	var highest: int = [9, 9, 15, 20][tier]
	var first: int = rng.randi_range(1, highest - 1)
	var second: int = rng.randi_range(first + 1, highest)
	var target: int = first + second
	var numbers: Array[int] = [first, second]
	# Walk a shuffled list once: keep a number only if it makes the target with none of those already chosen.
	for offset: int in SeededChoiceGenerator.order(highest + columns * rows, rng):
		var number: int = offset + 1
		if numbers.size() < columns * rows and number not in numbers and target - number not in numbers and number * 2 != target:
			numbers.append(number)
	var places: Array[int] = SeededChoiceGenerator.order(numbers.size(), rng)
	labels.resize(numbers.size())
	for index: int in numbers.size():
		labels[places[index]] = str(numbers[index])
	required.assign([places[0], places[1]])
	data = {"target": target}


func is_challenge_valid() -> bool:
	if required.is_empty() or (cells.size() != 2 if _kind == &"alternating_targets" else cells.size() != columns * rows):
		return false
	match _kind:
		&"hidden_objects":
			var board: Array = data["board"]
			return board.count(data["target"]) == required.size() \
				and required.all(func(index: int) -> bool: return board[index] == data["target"])
		&"make_sum":
			var pairs: int = 0
			for left: int in labels.size():
				for right: int in range(left + 1, labels.size()):
					pairs += int(int(labels[left]) + int(labels[right]) == data["target"])
			return pairs == 1 and labels.size() == columns * rows \
				and int(labels[required[0]]) + int(labels[required[1]]) == data["target"]
		&"pop_all":
			return required.all(func(index: int) -> bool: return index not in data["spikes"])
		&"word_scramble":
			var spelled: String = ""
			for index: int in required:
				spelled += labels[index]
			return spelled == data["word"] and "".join(labels) != data["word"]
	for step: int in range(1, required.size()):
		if required[step] == required[step - 1]:
			return false
	return true


func _refresh_prompt() -> void:
	if _kind == &"make_sum":
		_prompt.show_instruction(tr("MAKE_SUM") % data["target"], false)


func _layout() -> void:
	var strip: bool = _kind in [&"hidden_objects", &"word_scramble"]
	var top: float = 0.34 if strip else 0.24 if _kind == &"pop_all" else 0.2
	if _kind == &"alternating_targets":
		cells.clear()
		var gap: float = ArenaPremiumTheme.px(ArenaPremiumTheme.ANSWER_GAP)
		var width: float = (size.x - gap) * 0.5
		var side: float = minf(size.y * 0.46, width)
		for index: int in 2:
			var top_y: float = lerpf(size.y * 0.34, size.y - side, data["lift"][index] / 5.0)
			cells.append(Rect2(Vector2(index * (width + gap), top_y), Vector2(width, side)))
		queue_redraw()
	else:
		layout_choices(columns, rows, top)
		if _kind == &"pop_all":
			for index: int in cells.size():
				cells[index] = Rect2(cells[index].position + data["shift"][index] * cells[index].size, cells[index].size).grow(-cells[index].size.x * 0.1)


func _draw() -> void:
	super()
	var strip := Rect2(Vector2(0.0, size.y * 0.22), Vector2(size.x, size.y * 0.11))
	if _kind == &"hidden_objects":
		ProceduralShapeRenderer.draw_mark(self, data["target"], strip.get_center(), strip.size.y * 0.42, COLORS[3])
	elif _kind == &"word_scramble":
		var word: String = data["word"]
		var shown: int = maxi(data["hint"], done.size())
		for index: int in word.length():
			var center := Vector2(size.x * 0.5 + (index - (word.length() - 1) * 0.5) * strip.size.y * 0.9, strip.get_center().y)
			draw_label(word[index] if index < shown else "_", center, roundi(strip.size.y * 0.62))


func draw_choice(index: int, cell: Rect2) -> void:
	var center: Vector2 = cell.get_center()
	var cleared: bool = index in done and _kind != &"alternating_targets"
	match _kind:
		&"pop_all":
			if index in data["spikes"]:
				for spike: int in 8:
					draw_line(center, center + Vector2.from_angle(TAU * spike / 8.0) * cell.size.x * 0.46, COLORS[0], cell.size.x * 0.09, true)
				draw_circle(center, cell.size.x * 0.3, COLORS[0], true, -1.0, true)
			elif index in required and not cleared:
				draw_circle(center, cell.size.x * 0.46, COLORS[2], true, -1.0, true)
				draw_circle(center - Vector2.ONE * cell.size.x * 0.15, cell.size.x * 0.08, Color.WHITE, true, -1.0, true)
		&"alternating_targets":
			var next: bool = done.size() < required.size() and required[done.size()] == index
			var lit: bool = next and (data["guided"] or done.is_empty())
			draw_card(cell, COLORS[2] if lit else ArenaPremiumTheme.BORDER)
			draw_circle(center, minf(cell.size.x, cell.size.y) * 0.34, COLORS[2] if lit else SURFACE.lightened(0.15), true, -1.0, true)
			if index == 0:
				draw_label("%d/%d" % [done.size(), required.size()], Vector2(size.x * 0.5, size.y * 0.28),
					mini(ArenaPremiumTheme.game_font("answer"), roundi(size.y * 0.09)))
		_:
			draw_card(cell, COLORS[1] if cleared else ArenaPremiumTheme.BORDER)
			if _kind == &"hidden_objects":
				ProceduralShapeRenderer.draw_mark(self, data["board"][index], center, cell.size.x * 0.3, COLORS[1] if cleared else COLORS[2])
			else:
				draw_label(labels[index], center, roundi(cell.size.x * 0.4))


func submit_input(input: InputEvent) -> void:
	# Any finger counts: two thumbs may overlap in the tapping games.
	var index: int = choice_index(TouchTarget.press(self, input))
	if index < 0 or (index in done and _kind != &"alternating_targets"):
		return
	match _kind:
		&"alternating_targets":
			if index != required[done.size()]:
				fail(&"ROUND_WRONG_SEQUENCE")
				return
		&"word_scramble":
			if labels[index] != data["word"][done.size()]:
				fail(&"ROUND_WRONG_SEQUENCE")
				return
		&"pop_all":
			if index in data["spikes"]:
				fail(&"ROUND_DECOY")
				return
			if index not in required:
				return
		_:
			if index not in required:
				mark_choice(index, false)
				fail(&"ROUND_WRONG_CHOICE")
				return
	note_reaction(context.active_elapsed_usec())
	done.append(index)
	queue_redraw()
	if done.size() == required.size():
		finish()
	else:
		report_progress()


## Correct taps and one wrong tap as [active usec, local point], for tests; never shown to the player.
func solution() -> Array:
	return required.map(func(index: int) -> Array: return [0, cells[index].get_center()])


func mistake() -> Array:
	match _kind:
		&"alternating_targets":
			return [[0, cells[1 - required[0]].get_center(), &"ROUND_WRONG_SEQUENCE"]]
		&"word_scramble":
			for index: int in labels.size():
				if labels[index] != data["word"][0]:
					return [[0, cells[index].get_center(), &"ROUND_WRONG_SEQUENCE"]]
		&"pop_all":
			return [[0, cells[data["spikes"][0]].get_center(), &"ROUND_DECOY"]] if not data["spikes"].is_empty() else []
	for index: int in cells.size():
		if index not in required:
			return [[0, cells[index].get_center(), &"ROUND_WRONG_CHOICE"]]
	return []
