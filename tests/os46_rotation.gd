extends RefCounted

## OS46 rotation: at least 1000 selections per mode, duration and level in short sessions that share one saved history,
## plus persistence, small pools, fairness, favourites of the profile and end-to-end play through GameController.

const PICKS: int = 1000
const SESSION: int = 8


func run(runner: Node, check: Callable, directory: String) -> void:
	var rules := load("res://data/game_rules.tres") as GameRules
	var registry: MiniGameRegistry = rules.registry
	var mechanics: Dictionary = {}
	for game: MiniGameDefinition in registry.definitions:
		mechanics[game.mechanic_id()] = true
		check.call(game.family_id() in GameCatalog.FAMILIES and not game.mechanic.is_empty(), "%s has a category and a mechanic" % game.id)
	check.call(registry.definitions.size() == 83 and mechanics.size() >= 60,
		"83 games, %d mechanics" % mechanics.size())
	var bad: Array = []
	var summary: Array = []
	for duration: int in [1000, 2000, 3000, 4000, 5000]:
		for level: int in [1, 2, 3, 5, 10]:
			var result: Dictionary = _simulate(registry.eligible(level, false, duration, false), level * 100 + duration)
			summary.append(result)
			if not _clean(result):
				bad.append([duration, level, result])
			if not registry.eligible(level, false, duration, false).all(func(d: MiniGameDefinition) -> bool:
					return d.enabled and d.minimum_difficulty <= level and duration >= d.minimum_duration_at(level)):
				bad.append([duration, level, "ineligible game in pool"])
	check.call(bad.is_empty(), "casual: 25 level and duration pairs x %d picks keep every rotation rule %s" % [PICKS, bad.slice(0, 2)])
	print("OS46_SIM casual ", summary.map(func(r: Dictionary) -> String: return "%d/%d" % [r["pool"], r["unique"]]))
	_modes(check, rules)
	_small_pools(check, registry)
	_fairness(check, registry)
	_persistence(check, registry, directory)
	await _controller(runner, check, rules)


## Short sessions: a fresh selector each time, the history passed through its saved form in between.
func _simulate(pool: Array[MiniGameDefinition], seed_value: int, preferred: Array[StringName] = []) -> Dictionary:
	var payload: Dictionary = {}
	var ids: Array = []
	var families: Array = []
	var mechanics: Array = []
	var out: Dictionary = {"pool": pool.size(), "repeat10": 0, "mechanic": 0, "family3": 0, "relaxed": {}, "outside": 0, "counts": {}}
	for pick: int in PICKS:
		var selector: MiniGameSelector
		if pick % SESSION == 0:
			out["selector"] = MiniGameSelector.new(seed_value + pick, {}, RotationHistory.new(JSON.parse_string(JSON.stringify(payload)) if not payload.is_empty() else {}))
		selector = out["selector"]
		selector.preferred = preferred
		var game: MiniGameDefinition = selector.pick_candidates(pool)
		out["outside"] += int(game not in pool)
		out["repeat10"] += int(game.id in ids.slice(-10))
		out["mechanic"] += int(not mechanics.is_empty() and mechanics[-1] == game.mechanic_id())
		out["family3"] += int(families.size() > 1 and families[-1] == game.family_id() and families[-2] == game.family_id())
		out["relaxed"][selector.relaxed] = out["relaxed"].get(selector.relaxed, 0) + 1
		out["counts"][game.id] = out["counts"].get(game.id, 0) + 1
		ids.append(game.id)
		families.append(game.family_id())
		mechanics.append(game.mechanic_id())
		payload = selector.history.export_data()
	out.erase("selector")
	out["unique"] = out["counts"].size()
	return out


func _clean(result: Dictionary) -> bool:
	return result["repeat10"] == 0 and result["mechanic"] == 0 and result["family3"] == 0 and result["outside"] == 0 \
		and result["unique"] == result["pool"]


func _modes(check: Callable, rules: GameRules) -> void:
	for mode: StringName in [&"classic", &"survival", &"marathon", &"zen", &"extreme"]:
		var problems: Array = []
		var pools: Array = []
		for duration: int in [1000, 3000, 5000]:
			for level: int in [1, 5, 10]:
				var pool: Array[MiniGameDefinition] = ModePolicy.eligible_for(rules.registry, _run(mode, duration, level), level)
				pools.append(pool.size())
				if pool.is_empty():
					problems.append([duration, level, "empty"])
					continue
				var result: Dictionary = _simulate(pool, 17 + duration + level)
				var small: bool = pool.size() <= 10
				if result["outside"] != 0 or result["unique"] != pool.size() or (not small and not _clean(result)):
					problems.append([duration, level, result["pool"], result["repeat10"], result["mechanic"], result["family3"]])
		check.call(problems.is_empty(), "%s: every compatible pool %s rotates cleanly %s" % [mode, pools, problems.slice(0, 3)])
	var local := rules.registry.definitions[0].duplicate() as MiniGameDefinition
	local.modes = [&"classic"]
	var only := MiniGameRegistry.new()
	only.definitions.append(local)
	check.call(ModePolicy.eligible_for(only, _run(&"survival", 5000, 5), 10).is_empty()
		and not ModePolicy.eligible_for(only, _run(&"classic", 5000, 5), 10).is_empty(), "a game limited to one mode stays out of the others")


func _run(mode: StringName, duration: int, level: int) -> RunConfigurationSnapshot:
	return ModePresentation.configured_run(mode, duration, &"", level if mode == &"zen" else 0).snapshot()


func _small_pools(check: Callable, registry: MiniGameRegistry) -> void:
	var problems: Array = []
	for count: int in range(1, 14):
		var pool: Array[MiniGameDefinition] = []
		pool.assign(registry.definitions.slice(0, count))
		var result: Dictionary = _simulate(pool, count)
		if result["unique"] != count or result["outside"] != 0:
			problems.append([count, result["unique"]])
		if count > 1 and count <= 10 and not result["relaxed"].has(MiniGameSelector.SMALL_POOL):
			problems.append([count, "reason missing"])
	for family: StringName in GameCatalog.FAMILIES:
		var pool: Array[MiniGameDefinition] = registry.eligible(10, true, 5000, true).filter(
			func(d: MiniGameDefinition) -> bool: return d.family_id() == family)
		var result: Dictionary = _simulate(pool, 5)
		if result["unique"] != pool.size() or (pool.size() > 10 and result["repeat10"] > 0):
			problems.append([family, pool.size(), result["repeat10"]])
	check.call(problems.is_empty(), "pools of 1-13 games and single categories never loop, and report why a rule gave way %s" % [problems])
	check.call(MiniGameSelector.new(1).pick_candidates([] as Array[MiniGameDefinition]) == null, "an empty pool returns null at once")


func _fairness(check: Callable, registry: MiniGameRegistry) -> void:
	var pool: Array[MiniGameDefinition] = registry.eligible(10, false, 5000, false)
	var counts: Dictionary = _simulate(pool, 99)["counts"]
	var mean: float = PICKS / float(pool.size())
	check.call(counts.values().min() >= mean * 0.4 and counts.values().max() <= mean * 2.0,
		"1000 picks over %d games: least %d, most %d, average %.1f" % [pool.size(), counts.values().min(), counts.values().max(), mean])
	var families: Dictionary = {}
	for game: MiniGameDefinition in pool:
		families[game.family_id()] = families.get(game.family_id(), 0) + counts[game.id]
	check.call(families.size() == 8 and families.values().min() >= PICKS / 16, "all eight categories appear %s" % [families])
	print("OS46_SIM fairness ", counts.values().min(), " ", counts.values().max(), " ", families)
	check.call(PlayLevel.recommended(registry, &"medium").is_empty(), "medium keeps the even mix")
	for id: StringName in [&"easy", &"hard", &"expert"]:
		var duration_ms: int = PlayLevel.DURATIONS[PlayLevel.IDS.find(id)]
		var playable: Array[MiniGameDefinition] = registry.eligible(6, false, duration_ms, false)
		var preferred: Array[StringName] = PlayLevel.recommended(registry, id)
		var base: Dictionary = _simulate(playable, 99)["counts"]
		var result: Dictionary = _simulate(playable, 99, preferred)
		var plain: int = 0
		var liked: int = 0
		for game: StringName in preferred:
			plain += base.get(game, 0)
			liked += result["counts"].get(game, 0)
		print("OS46_SIM level %s: %d games suit it, %d of %d playable, %d -> %d of 1000" % [id, preferred.size(),
			playable.filter(func(game: MiniGameDefinition) -> bool: return game.id in preferred).size(), playable.size(), plain, liked])
		check.call(preferred.size() >= 12 and liked > plain and _clean(result) and result["unique"] == playable.size(),
			"%s: suited games %d -> %d of 1000, nothing is hidden" % [id, plain, liked])


func _persistence(check: Callable, registry: MiniGameRegistry, directory: String) -> void:
	var path: String = directory.path_join("os46-rotation.json")
	var store := SaveStore.new(path)
	var history := RotationHistory.new()
	var selector := MiniGameSelector.new(3, {}, history)
	for index: int in 10:
		selector.pick(registry, 5, false, 3000)
		history.remember_fingerprint(1000 + index)
	store.set_rotation_payload(history.export_data())
	store.set_favorite_game(&"odd_word", true)
	store.set_favorite_game(&"rhythm_tap", true)
	store.set_favorite_game(&"odd_word", false)
	store.set_game_text_size(9)
	check.call(store.persist() == OK, "the profile with rotation data is saved")
	var loaded := SaveStore.new(path)
	loaded.load_data()
	var restored := RotationHistory.new(loaded.rotation_payload())
	check.call(restored.ids == history.ids and restored.mechanics == history.mechanics and restored.total == 10
		and restored.fingerprints == history.fingerprints, "recent games, mechanics and questions survive a restart")
	check.call(loaded.favorite_games() == [&"rhythm_tap"] and loaded.game_text_size() == 2,
		"favourites and text size survive a restart")
	var newer: Dictionary = {"schema_version": 99, "secret": [1, 2]}
	var kept := RotationHistory.new(newer)
	kept.remember(registry.definitions[0], "2026-12-20")
	check.call(kept.export_data() == newer, "data from a newer app version is handed back unchanged")
	var broken: bool = true
	for payload: Dictionary in [{"schema_version": "x"}, {"ids": 5, "families": [1, null]}, {"total": -4, "last_seen": {"a": 9}}, {"days": {"bad": 1}}]:
		broken = broken and RotationHistory.new(payload).ids.is_empty()
	check.call(broken, "damaged rotation data is ignored")


## Real controller sessions: rounds mounted on a host, each session starting from the saved history.
func _controller(runner: Node, check: Callable, rules: GameRules) -> void:
	var host := Control.new()
	host.size = Vector2(936, 1200)
	runner.add_child(host)
	var payload: Dictionary = {}
	var ids: Array = []
	var prints: Array = []
	var repeated: int = 0
	var missing: int = 0
	for session: int in 40:
		var controller := GameController.new()
		runner.add_child(controller)
		controller.set_process(false)
		controller.exposure = RotationHistory.new(payload)
		controller.begin(rules, host, 7000 + session, false, ModePresentation.configured_run(&"zen", 5000, &"", 5))
		for index: int in 5:
			if controller.selection.is_empty():
				missing += 1
				break
			repeated += int(controller.round.mini_game.context.definition.id in ids.slice(-10))
			ids.append(controller.round.mini_game.context.definition.id)
			prints.append(controller.selection["fingerprint"])
			if index == 4:
				break
			controller.session.phase = GameState.Phase.ROUND_SUCCESS
			controller.call("_prepare_round")
		payload = controller.exposure.export_data()
		controller.queue_free()
		await runner.get_tree().process_frame
	var distinct: Dictionary = {}
	var again: Dictionary = {}
	for index: int in prints.size():
		if distinct.has(prints[index]):
			again[ids[index]] = again.get(ids[index], 0) + 1
		distinct[prints[index]] = true
	# One fixed question by design: the first four test the reaction itself. Count Flashes has only a handful of
	# different counts, so a later repeat there is expected too.
	for id: StringName in [&"tap_target", &"double_tap", &"dont_tap", &"multi_touch", &"count_flashes"]:
		again.erase(id)
	check.call(missing == 0 and repeated == 0 and again.is_empty(),
		"40 sessions played through the controller: %d repeats within ten rounds, %d of %d questions different %s" % [repeated, distinct.size(), prints.size(), again])
	host.queue_free()
