class_name AiBots
extends RefCounted

## OS-37 AI opponents. Mirrors backend/src/matchmaking/ai-bots.ts line for line; both test suites pin the
## same golden values. A bot's whole match is decided from (seed, difficulty) before round 1 and never
## reads the player's answers.

const DIFFICULTIES: Array[String] = ["easy", "normal", "hard", "expert", "legendary"]
const ROUNDS: int = 10
const XP: Dictionary = {"WIN": 30, "DRAW": 20, "LOSS": 10}
const XP_DAILY_CAP: int = 150

## skills: per-minigame [accuracy multiplier, reaction multiplier]; missing games are [1, 1].
const PROFILES: Dictionary = {
	"easy": {"bot_id": "pixel_bot", "name": "Pixel Bot", "color": "#34D399", "reaction_ms": [650, 1200],
		"accuracy": [0.55, 0.70], "style": "steady", "skills": {"tap_target": [1.08, 0.95],
		"swipe_direction": [1.05, 1.0], "quick_math": [0.85, 1.1], "missing_number": [0.88, 1.1],
		"color_conflict": [0.9, 1.05]}},
	"normal": {"bot_id": "nova_bot", "name": "Nova Bot", "color": "#22D3EE", "reaction_ms": [400, 850],
		"accuracy": [0.70, 0.82], "style": "steady", "skills": {"color_choice": [1.04, 0.95],
		"color_conflict": [0.94, 1.05], "quick_math": [0.95, 1.08]}},
	"hard": {"bot_id": "cyber_bot", "name": "Cyber Bot", "color": "#C084FC", "reaction_ms": [280, 600],
		"accuracy": [0.82, 0.90], "style": "aggressive", "skills": {"tap_target": [1.04, 0.9],
		"swipe_direction": [1.03, 0.9], "dont_tap": [0.9, 1.0], "odd_shape": [0.95, 1.05]}},
	"expert": {"bot_id": "phantom_ai", "name": "Phantom AI", "color": "#FCD34D", "reaction_ms": [190, 420],
		"accuracy": [0.90, 0.96], "style": "careful", "skills": {"missing_number": [1.03, 0.95],
		"quick_math": [1.02, 0.95], "swipe_direction": [0.97, 1.1]}},
	"legendary": {"bot_id": "omega_ai", "name": "Omega AI", "color": "#F472B6", "reaction_ms": [130, 320],
		"accuracy": [0.95, 0.99], "style": "aggressive", "skills": {"quick_math": [0.97, 1.1],
		"color_conflict": [0.98, 1.05]}},
}


static func profile(difficulty: String) -> Dictionary:
	return PROFILES.get(difficulty, PROFILES["normal"])


static func unit(seed: String, difficulty: String, round_id: int, k: int) -> float:
	return ("%s:bot:%s:%d:%d" % [seed, difficulty, round_id, k]).sha256_text().substr(0, 8).hex_to_int() / 4294967296.0


static func _shape(style: String, a: float, b: float) -> float:
	match style:
		"aggressive": return minf(a, b)
		"careful": return maxf(a, b)
	return (a + b) / 2.0


static func _js_round(value: float) -> int:
	return int(floor(value + 0.5))


## Full per-round plan for one bot match. Reactions stay above the catalog's human floor and inside
## the round's limit, so a bot can never look faster than allowed or run out of time.
## `games` / `duration_ms` apply the match setup pool and round time, exactly like the server's simulateBot.
static func simulate(seed: String, difficulty: String, rounds: int = ROUNDS, games: Array[String] = [],
		duration_ms: int = 0) -> Dictionary:
	var bot: Dictionary = profile(difficulty)
	var acc_range: Array = bot["accuracy"]
	var ms: Array = bot["reaction_ms"]
	var accuracy: float = float(acc_range[0]) + unit(seed, difficulty, 0, 0) * (float(acc_range[1]) - float(acc_range[0]))
	var order: Array[String] = []
	for id: String in RankedCatalog.round_order(seed):
		if games.is_empty() or id in games:
			order.append(id)
	var out: Array[Dictionary] = []
	var reaction_sum: int = 0
	var reaction_count: int = 0
	var correct: int = 0
	for round_id: int in range(1, rounds + 1):
		var game_id: String = order[(round_id - 1) % order.size()]
		var contract: Dictionary = RankedCatalog.contract(game_id)
		var skill: Array = (bot["skills"] as Dictionary).get(game_id, [1.0, 1.0])
		var t: float = _shape(str(bot["style"]), unit(seed, difficulty, round_id, 1), unit(seed, difficulty, round_id, 2))
		var raw: float = (float(ms[0]) + t * (float(ms[1]) - float(ms[0]))) * float(skill[1])
		var limit: int = duration_ms if duration_ms > 0 else int(contract["duration_ms"])
		var reaction: int = _js_round(minf(limit - 50, maxf(int(contract["min_human_reaction_ms"]) + 20, raw)))
		var success: bool = unit(seed, difficulty, round_id, 3) < minf(0.995, accuracy * float(skill[0]))
		var no_input: bool = str(contract["input_kind"]) == "none"
		out.append({"round_id": round_id, "microgame_id": game_id, "success": success,
			"reaction_ms": limit if no_input else reaction})
		if success:
			correct += 1
			if not no_input:
				reaction_sum += reaction
				reaction_count += 1
	var average: int = _js_round(float(reaction_sum) / reaction_count) if reaction_count > 0 else -1
	return {"difficulty": difficulty, "score": correct, "correct": correct, "incorrect": rounds - correct,
		"timeouts": 0, "average_reaction_ms": average, "rounds": out}


## Every profile must fit every catalog limit; returns problems (empty when valid).
static func validate() -> Array[String]:
	var problems: Array[String] = []
	for difficulty: String in DIFFICULTIES:
		var bot: Dictionary = PROFILES[difficulty]
		for game: Dictionary in RankedCatalog.GAMES:
			var skill: Array = (bot["skills"] as Dictionary).get(str(game["id"]), [1.0, 1.0])
			if float(bot["reaction_ms"][1]) * float(skill[1]) >= int(game["duration_ms"]) - 50:
				problems.append("%s:%s:too_slow" % [bot["bot_id"], game["id"]])
			if float(bot["accuracy"][1]) * float(skill[0]) > 1.0:
				problems.append("%s:%s:accuracy" % [bot["bot_id"], game["id"]])
	return problems


## Difficulty from level, average reaction, success rate and ranked RP, nudged by the last 3 results.
static func adaptive(level: int, average_reaction_ms: float, success_rate: float, recent: Array,
		rating_points: int = 0) -> String:
	var parts: Array[float] = []
	if level > 0:
		parts.append(minf(4.0, level / 8.0))
	if average_reaction_ms > 0.0:
		parts.append(clampf((1000.0 - average_reaction_ms) / 175.0, 0.0, 4.0))
	if success_rate >= 0.0:
		parts.append(clampf((success_rate - 0.5) * 8.0, 0.0, 4.0))
	if rating_points > 0:
		parts.append(minf(4.0, rating_points / 500.0))
	var index: int = 1
	if not parts.is_empty():
		var total: float = 0.0
		for part: float in parts:
			total += part
		index = _js_round(total / parts.size())
	var last: Array = recent.slice(-3)
	if last.size() == 3 and last.all(func(r: Variant) -> bool: return r == "WIN"):
		index += 1
	if last.size() == 3 and last.all(func(r: Variant) -> bool: return r == "LOSS"):
		index -= 1
	return DIFFICULTIES[clampi(index, 0, 4)]


## Duel tie rules: score, then correct, then fewer timeouts, then faster average reaction.
static func compare(a: Dictionary, b: Dictionary) -> int:
	for key: String in ["score", "correct"]:
		if int(a[key]) != int(b[key]):
			return 1 if int(a[key]) > int(b[key]) else -1
	if int(a["timeouts"]) != int(b["timeouts"]):
		return 1 if int(a["timeouts"]) < int(b["timeouts"]) else -1
	var ra: int = int(a.get("average_reaction_ms", -1))
	var rb: int = int(b.get("average_reaction_ms", -1))
	if ra >= 0 and rb >= 0 and ra != rb:
		return 1 if ra < rb else -1
	return 0


static func outcome(player: Dictionary, bot: Dictionary) -> String:
	var result: int = compare(player, bot)
	return "WIN" if result > 0 else "LOSS" if result < 0 else "DRAW"
