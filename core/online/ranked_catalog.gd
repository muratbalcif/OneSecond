class_name RankedCatalog
extends RefCounted

const VERSION: int = 2
const ROUND_COUNT: int = 10
const SESSION_DURATION_MS: int = 3000
const ABANDON_PENALTY_RP: int = 15

const GAMES: Array[Dictionary] = [
	{"id": "tap_target", "input_kind": "tap", "duration_ms": 2000, "min_human_reaction_ms": 80, "prompt_key": "TARGET_TAP"},
	{"id": "color_choice", "input_kind": "choice", "duration_ms": 2500, "min_human_reaction_ms": 120, "prompt_key": "CHOOSE_COLOR"},
	{"id": "odd_shape", "input_kind": "choice", "duration_ms": 2500, "min_human_reaction_ms": 140, "prompt_key": "CHOOSE_ODD"},
	{"id": "largest_shape", "input_kind": "choice", "duration_ms": 2500, "min_human_reaction_ms": 140, "prompt_key": "CHOOSE_LARGEST"},
	{"id": "smallest_shape", "input_kind": "choice", "duration_ms": 2500, "min_human_reaction_ms": 140, "prompt_key": "CHOOSE_SMALLEST"},
	{"id": "missing_number", "input_kind": "choice", "duration_ms": 3000, "min_human_reaction_ms": 160, "prompt_key": "FIND_MISSING_NUMBER"},
	{"id": "swipe_direction", "input_kind": "swipe", "duration_ms": 2000, "min_human_reaction_ms": 100, "prompt_key": "SWIPE_DIRECTION"},
	{"id": "quick_math", "input_kind": "choice", "duration_ms": 3000, "min_human_reaction_ms": 180, "prompt_key": "QUICK_MATH"},
	{"id": "color_conflict", "input_kind": "choice", "duration_ms": 2500, "min_human_reaction_ms": 160, "prompt_key": "CHOOSE_TEXT_COLOR"},
	{"id": "dont_tap", "input_kind": "none", "duration_ms": 2000, "min_human_reaction_ms": 0, "prompt_key": "DONT_TAP"},
]

## Competitive compatibility: which Classic scene renders each catalog game, the shortest round it is
## solvable in, and a kill switch. A disabled or too-short game is never shown; its round is voided.
## Minimums: 1 s simple reflex, 2 s shape/colour/direction, 3 s arithmetic and sequences.
const COMPATIBILITY: Dictionary[String, Dictionary] = {
	"tap_target": {"enabled": true, "minimum_duration_ms": 1000},
	"dont_tap": {"enabled": true, "minimum_duration_ms": 1000},
	"swipe_direction": {"enabled": true, "minimum_duration_ms": 2000},
	"color_choice": {"enabled": true, "minimum_duration_ms": 2000},
	"odd_shape": {"enabled": true, "minimum_duration_ms": 2000},
	"largest_shape": {"enabled": true, "minimum_duration_ms": 2000},
	"smallest_shape": {"enabled": true, "minimum_duration_ms": 2000},
	"color_conflict": {"enabled": true, "minimum_duration_ms": 2000},
	"missing_number": {"enabled": true, "minimum_duration_ms": 3000},
	"quick_math": {"enabled": true, "minimum_duration_ms": 3000},
}
## Full catalog (`catalog: 3` in a run): every registered game that two players can be compared in. Mirrors
## FULL_ROWS in backend competitive-runs/catalog.ts; the position is part of the round order, so append only.
## Rows: id, shortest round, shortest round at Hard/Expert, human reaction floor.
const FULL_VERSION: int = 3
const FULL_ROWS: Array[Array] = [
	["reverse_swipe", 1000, 1000, 140], ["moving_target", 1000, 1000, 140], ["perfect_timing", 1000, 1000, 140],
	["color_memory", 1000, 1000, 140], ["number_memory", 1000, 1000, 140], ["double_tap", 1000, 1000, 140],
	["count_objects", 1000, 1000, 140], ["find_pair", 1000, 1000, 140], ["arrow_hunt", 1000, 1000, 140],
	["escape_gap", 1000, 1000, 140], ["hold_release", 1000, 1000, 140], ["drag_to_target", 1000, 1000, 140],
	["dodge_obstacle", 1000, 1000, 140], ["sequence_tap", 1000, 1000, 140], ["mirror_match", 1000, 1000, 140],
	["missing_piece", 1000, 1000, 140], ["gravity_switch", 1000, 1000, 140], ["flash_target", 1000, 1000, 140],
	["rule_switch", 1000, 1000, 140], ["biggest_number", 1000, 1000, 140], ["even_odd", 1000, 1000, 140],
	["true_false", 1000, 1000, 140], ["shadow_match", 1000, 1000, 140], ["which_changed", 1000, 1000, 140],
	["count_flashes", 1000, 1000, 140], ["follow_the_eyes", 1000, 1000, 140], ["sort_left_right", 1000, 1000, 140],
	["opposite_color_side", 1000, 1000, 140], ["stop_the_bar", 1000, 1000, 140], ["catch_falling", 1000, 1000, 140],
	["word_color_match", 1000, 1000, 140], ["math_chain", 3000, 3000, 140], ["symbol_decoder", 3000, 3000, 140],
	["missing_pattern", 2000, 2000, 140], ["double_rule", 2000, 2000, 140], ["logic_grid", 3000, 3000, 140],
	["visual_trap", 1000, 1000, 140], ["memory_grid", 2000, 2000, 480], ["path_memory", 3000, 3000, 480],
	["reverse_memory", 3000, 3000, 480], ["number_hunt", 3000, 3000, 480], ["rotating_shapes", 2000, 2000, 140],
	["fake_target", 1000, 1000, 140], ["target_sequence", 2000, 2000, 320], ["dual_focus", 3000, 3000, 160],
	["precision_stop", 2000, 2000, 140], ["more_dots", 1000, 1000, 140], ["spot_difference", 1000, 2000, 140],
	["hidden_objects", 2000, 3000, 400], ["tangled_lines", 1000, 2000, 140], ["multi_tracker", 3000, 3000, 160],
	["pop_all", 1000, 2000, 400], ["alternating_targets", 1000, 3000, 640], ["rhythm_tap", 3000, 3000, 480],
	["swipe_combo", 2000, 3000, 400], ["trace_path", 2000, 3000, 480], ["dice_total", 1000, 2000, 140],
	["closest_number", 1000, 1000, 140], ["make_sum", 2000, 3000, 160], ["balance_scale", 1000, 3000, 140],
	["gear_train", 1000, 2000, 140], ["turn_compass", 1000, 2000, 140], ["map_route", 1000, 3000, 140],
	["block_count", 1000, 2000, 140], ["missing_object", 1000, 1000, 140], ["linked_memory", 1000, 1000, 140],
]
## The only games left out of Ranked, Duels, Quick Match, AI Battle and the online Daily, and why.
const INCOMPATIBLE: Dictionary[StringName, String] = {
	&"multi_touch": "Needs two fingers; every online run is played under the one-handed rules.",
	&"color_conflict_pro": "Answer depends on colour alone; players opt in to such games in their own settings.",
	&"missing_letter": "Words follow the app language, so the two players would get different questions.",
	&"real_word": "Words follow the app language, so the two players would get different questions.",
	&"odd_word": "Words follow the app language, so the two players would get different questions.",
	&"word_opposites": "Words follow the app language, so the two players would get different questions.",
	&"word_scramble": "Words follow the app language, so the two players would get different questions.",
}
const DIRECTION_LABELS: Array[String] = ["UP", "DOWN", "LEFT", "RIGHT"]


static func _full_row(id: String) -> Array:
	for row: Array in FULL_ROWS:
		if row[0] == id:
			return row
	return []


## True for games drawn by their ordinary local scene from the round's digest instead of a catalog payload.
static func seeded(id: String) -> bool:
	return not _full_row(id).is_empty()


## Same number on every device for the same server round; `attempt` moves on if a question cannot be built.
static func round_seed(round_challenge: Dictionary, attempt: int = 0) -> int:
	return str(round_challenge.get("challenge_digest", "")).substr(0, 15).hex_to_int() + attempt * 104729


## The answer code the server grades: the expected code for a win, any other code for a miss.
static func answer_code(round_challenge: Dictionary, success: bool) -> int:
	var expected: int = int(round_challenge.get("expected", 0))
	return expected if success else (expected + 1) % 4


static func full_ids() -> Array[String]:
	var ids: Array[String] = _legacy_ids()
	for row: Array in FULL_ROWS:
		ids.append(str(row[0]))
	return ids


static func _legacy_ids() -> Array[String]:
	var ids: Array[String] = []
	for game: Dictionary in GAMES:
		ids.append(str(game["id"]))
	return ids


static func minimum_duration(id: String, hard: bool = false) -> int:
	var row: Array = _full_row(id)
	if not row.is_empty():
		return int(row[2 if hard else 1])
	return int(COMPATIBILITY.get(id, {}).get("minimum_duration_ms", 1 << 30))


static func supports(id: String, duration_ms: int) -> bool:
	if seeded(id):
		return duration_ms >= minimum_duration(id)
	var entry: Dictionary = COMPATIBILITY.get(id, {})
	return bool(entry.get("enabled", false)) and duration_ms >= int(entry.get("minimum_duration_ms", 1 << 30))


static func contract(id: String) -> Dictionary:
	for game: Dictionary in GAMES:
		if str(game["id"]) == id:
			return game
	var row: Array = _full_row(id)
	return {} if row.is_empty() else {"id": id, "input_kind": "choice", "duration_ms": SESSION_DURATION_MS,
		"min_human_reaction_ms": int(row[3]), "prompt_key": "GAME_" + id.to_upper()}


static func _hex(digest: String, start: int, length: int) -> int:
	return digest.substr(start, length).hex_to_int()


## The given games (default: the original ten), shuffled by the seed, each once.
static func round_order(seed: String, games: Array[String] = []) -> Array[String]:
	var all: Array[String] = full_ids()
	var wanted: Array[String] = games if not games.is_empty() else _legacy_ids()
	var items: Array[Dictionary] = []
	for index: int in all.size():
		if all[index] not in wanted:
			continue
		items.append({"id": all[index], "key": ("%s:order:%d" % [seed, index]).sha256_text()})
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["key"]) < str(b["key"]) if str(a["key"]) != str(b["key"]) else str(a["id"]) < str(b["id"]))
	var ids: Array[String] = []
	for item: Dictionary in items:
		ids.append(str(item["id"]))
	return ids


## `games` narrows the seeded order and `duration_ms` fixes the round time (match setup); both match the server.
static func challenge(seed: String, round_id: int, games: Array[String] = [], duration_ms: int = 0) -> Dictionary:
	var order: Array[String] = round_order(seed, games)
	var microgame_id: String = order[(round_id - 1) % order.size()]
	var game: Dictionary = contract(microgame_id)
	if duration_ms > 0:
		game = game.duplicate()
		game["duration_ms"] = duration_ms
	var digest: String = ("%s:%d:%s" % [seed, round_id, microgame_id]).sha256_text()
	match microgame_id:
		"tap_target":
			var x: int = 200 + _hex(digest, 0, 4) % 601
			var y: int = 200 + _hex(digest, 4, 4) % 601
			var radius: int = 120
			return {
				"round_id": round_id, "microgame_id": microgame_id, "duration_ms": int(game["duration_ms"]),
				"input_kind": "tap", "prompt_key": str(game["prompt_key"]), "expected": -1,
				"x": x, "y": y, "radius": radius,
				"challenge_digest": ("%s:%d:%s:%d:%d:%d" % [seed, round_id, microgame_id, x, y, radius]).sha256_text(),
			}
		"dont_tap":
			return {
				"round_id": round_id, "microgame_id": microgame_id, "duration_ms": int(game["duration_ms"]),
				"input_kind": "none", "prompt_key": str(game["prompt_key"]), "expected": -1,
				"challenge_digest": ("%s:%d:%s:hold" % [seed, round_id, microgame_id]).sha256_text(),
			}
		"swipe_direction":
			var expected: int = _hex(digest, 0, 2) % 4
			return {
				"round_id": round_id, "microgame_id": microgame_id, "duration_ms": int(game["duration_ms"]),
				"input_kind": "swipe", "prompt_key": str(game["prompt_key"]), "expected": expected,
				"labels": [["UP", "DOWN", "LEFT", "RIGHT"][expected]],
				"challenge_digest": ("%s:%d:%s:%d" % [seed, round_id, microgame_id, expected]).sha256_text(),
			}
		"quick_math":
			return _math_challenge(seed, round_id, microgame_id, game, digest)
		"missing_number":
			var step: int = 1 + _hex(digest, 0, 2) % 3
			var first: int = 1 + _hex(digest, 2, 2) % 6
			var missing: int = 1 + _hex(digest, 4, 2) % 2
			var answer: int = first + missing * step
			var expected: int = _hex(digest, 6, 2) % 4
			var labels: PackedStringArray = _choice_labels(answer, expected, digest)
			return {
				"round_id": round_id, "microgame_id": microgame_id, "duration_ms": int(game["duration_ms"]),
				"input_kind": "choice", "prompt_key": str(game["prompt_key"]), "expected": expected,
				"labels": labels,
				"challenge_digest": ("%s:%d:%s:%d:%d:%s" % [seed, round_id, microgame_id, expected, answer, ",".join(labels)]).sha256_text(),
			}
		_:
			var expected_choice: int = _hex(digest, 0, 2) % 4
			return {
				"round_id": round_id, "microgame_id": microgame_id, "duration_ms": int(game["duration_ms"]),
				"input_kind": "choice", "prompt_key": str(game["prompt_key"]), "expected": expected_choice,
				"labels": PackedStringArray(["A", "B", "C", "D"]),
				"challenge_digest": ("%s:%d:%s:%d" % [seed, round_id, microgame_id, expected_choice]).sha256_text(),
			}


static func _math_challenge(seed: String, round_id: int, microgame_id: String, game: Dictionary, digest: String) -> Dictionary:
	var op: int = _hex(digest, 0, 2) % 3
	var a: int = 2 + _hex(digest, 2, 2) % 8
	var b: int = 1 + _hex(digest, 4, 2) % 6
	var answer: int = a + b
	var symbol: String = "+"
	if op == 1:
		if a < b:
			var swap: int = a
			a = b
			b = swap
		answer = a - b
		symbol = "−"
	elif op == 2:
		a = 2 + _hex(digest, 2, 2) % 4
		b = 2 + _hex(digest, 4, 2) % 4
		answer = a * b
		symbol = "×"
	var expected: int = _hex(digest, 6, 2) % 4
	var labels: PackedStringArray = _choice_labels(answer, expected, digest)
	return {
		"round_id": round_id, "microgame_id": microgame_id, "duration_ms": int(game["duration_ms"]),
		"input_kind": "choice", "prompt_key": str(game["prompt_key"]), "expected": expected,
		"labels": labels, "expression": "%d %s %d" % [a, symbol, b],
		"challenge_digest": ("%s:%d:%s:%d:%d:%s" % [seed, round_id, microgame_id, expected, answer, ",".join(labels)]).sha256_text(),
	}


static func _choice_labels(answer: int, expected: int, digest: String) -> PackedStringArray:
	var gap: int = 1 + _hex(digest, 8, 2) % 2
	var labels := PackedStringArray()
	for index: int in range(4):
		labels.append(str(answer + (index - expected) * gap))
	var unique: Dictionary = {}
	for label: String in labels:
		unique[label] = true
	if unique.size() != 4:
		labels = PackedStringArray()
		for index: int in range(4):
			labels.append(str(answer + index - expected))
	return labels


## Display payload for a catalog round (server-issued or local). Adds only fields the server never hashes, so
## digests and verification are unchanged: the visible question is rebuilt from the same seed derivation.
static func present(seed: String, round_challenge: Dictionary) -> Dictionary:
	var shown: Dictionary = round_challenge.duplicate(true)
	var microgame_id: String = str(shown.get("microgame_id", ""))
	var digest: String = ("%s:%d:%s" % [seed, int(shown.get("round_id", 0)), microgame_id]).sha256_text()
	var tail: String = str(shown.get("challenge_digest", ""))
	var expected: int = int(shown.get("expected", -1))
	match microgame_id:
		"missing_number":
			var step: int = 1 + _hex(digest, 0, 2) % 3
			var first: int = 1 + _hex(digest, 2, 2) % 6
			var sequence: Array[int] = []
			for index: int in range(4):
				sequence.append(first + index * step)
			shown["sequence"] = sequence
			shown["missing_index"] = 1 + _hex(digest, 4, 2) % 2
			shown["answer"] = sequence[int(shown["missing_index"])]
		"quick_math":
			var parts: PackedStringArray = str(shown.get("expression", "")).split(" ")
			if parts.size() == 3 and parts[0].is_valid_int() and parts[2].is_valid_int():
				var a: int = int(parts[0])
				var b: int = int(parts[2])
				shown["operands"] = [a, b]
				shown["symbol"] = parts[1]
				match parts[1]:
					"+":
						shown["answer"] = a + b
					"−":
						shown["answer"] = a - b
					"×":
						shown["answer"] = a * b
		"color_conflict":
			if expected >= 0 and tail.length() >= 2:
				shown["word_index"] = (expected + 1 + _hex(tail, 0, 2) % 3) % 4
		"color_choice", "odd_shape", "largest_shape", "smallest_shape":
			if tail.length() >= 4:
				shown["tint"] = _hex(tail, 2, 2) % 4
	return shown


## Empty when the presented round is fair: content present, exactly one correct answer among unique options,
## a duration the game supports, and the payload the server will grade against. Otherwise the failure name.
static func validate(shown: Dictionary) -> String:
	var microgame_id: String = str(shown.get("microgame_id", ""))
	var game: Dictionary = contract(microgame_id)
	if game.is_empty():
		return "unknown_game"
	var duration: int = int(shown.get("duration_ms", 0))
	# Match setup rounds may run 1-5 s; anything else must be the catalog time.
	if (duration != int(game["duration_ms"]) and duration not in MatchRules.DURATIONS_MS) or not supports(microgame_id, duration):
		return "unsupported_duration"
	if str(shown.get("prompt_key", "")).is_empty() or str(shown.get("challenge_digest", "")).length() != 64:
		return "missing_content"
	if str(shown.get("input_kind", "")) != str(game["input_kind"]):
		return "input_mismatch"
	var expected: int = int(shown.get("expected", -2))
	if seeded(microgame_id):
		return "" if expected in range(4) else "missing_correct_answer"
	match microgame_id:
		"tap_target":
			var radius: int = int(shown.get("radius", 0))
			for axis: String in ["x", "y"]:
				var value: int = int(shown.get(axis, -1))
				if radius <= 0 or value - radius < 0 or value + radius > 1000:
					return "invalid_visual"
			return ""
		"dont_tap":
			return "" if expected == -1 else "invalid_answer"
		"swipe_direction":
			var labels: Array = Array(shown.get("labels", []))
			if expected < 0 or expected > 3 or labels.size() != 1 or str(labels[0]) != DIRECTION_LABELS[expected]:
				return "invalid_answer"
			return ""
	var options: Array = Array(shown.get("labels", []))
	if options.size() != 4:
		return "invalid_answers"
	if expected < 0 or expected > 3:
		return "missing_correct_answer"
	var seen: Dictionary = {}
	for option: Variant in options:
		if str(option).is_empty() or seen.has(str(option)):
			return "duplicate_answers"
		seen[str(option)] = true
	match microgame_id:
		"missing_number", "quick_math":
			if not shown.has("answer"):
				return "missing_content"
			var answer: String = str(shown["answer"])
			if options.count(answer) != 1:
				return "multiple_correct_answers" if options.count(answer) > 1 else "missing_correct_answer"
			if str(options[expected]) != answer:
				return "missing_correct_answer"
			if microgame_id == "missing_number":
				var sequence: Array = shown.get("sequence", [])
				var missing: int = int(shown.get("missing_index", -1))
				if sequence.size() != 4 or missing < 1 or missing > 2:
					return "missing_content"
				var step: int = int(sequence[1]) - int(sequence[0])
				for index: int in range(1, 4):
					if int(sequence[index]) - int(sequence[index - 1]) != step:
						return "ambiguous_sequence"
				if step == 0:
					return "ambiguous_sequence"
		"color_conflict":
			var word: int = int(shown.get("word_index", -1))
			if word < 0 or word > 3 or word == expected:
				return "invalid_visual"
		_:
			if int(shown.get("tint", -1)) < 0:
				return "invalid_visual"
	return ""
