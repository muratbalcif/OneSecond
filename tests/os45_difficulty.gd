extends RefCounted

## OS45 Phase A: difficulty metadata defaults, level -> tier mapping and bounded, diverse selection.

const T := MiniGameDefinition.Tier


func run(_runner: Node, check: Callable, _directory: String) -> void:
	var rules := load("res://data/game_rules.tres") as GameRules
	var registry: MiniGameRegistry = rules.registry
	var invalid: Array[String] = []
	for definition: MiniGameDefinition in registry.definitions:
		if not definition.is_valid() or not definition.supports(T.NORMAL, definition.minimum_duration_ms):
			invalid.append(String(definition.id))
	check.call(invalid.is_empty(), "every existing game is valid with OS45 defaults %s" % [invalid])
	check.call(MiniGameDefinition.tier_for_level(1) == T.NORMAL and MiniGameDefinition.tier_for_level(1, T.EASY) == T.EASY
		and MiniGameDefinition.tier_for_level(6, T.EASY) == T.NORMAL and MiniGameDefinition.tier_for_level(21, T.EASY) == T.HARD
		and MiniGameDefinition.tier_for_level(31, T.EASY) == T.EXPERT and MiniGameDefinition.tier_for_level(40, T.EXPERT) == T.EXPERT,
		"level thresholds 6/21/31 raise the tier and never drop below the chosen baseline")
	var advanced: Array[StringName] = preload("res://tests/os45_games.gd").IDS
	var early: Array = registry.eligible(2, true, 5000, true).filter(func(d: MiniGameDefinition) -> bool: return d.id in advanced)
	var late: Array = registry.eligible(5, true, 5000, true).filter(func(d: MiniGameDefinition) -> bool: return d.id in advanced)
	check.call(early.is_empty() and late.size() == advanced.size(),
		"advanced games unlock gradually: none at level 2, all by level 5")
	var openings: Dictionary = {}
	for run_seed: int in 40:
		var opener := MiniGameSelector.new(run_seed * 7919 + 13)
		var ids: Array[StringName] = []
		for index: int in 3:
			ids.append(opener.pick(registry, 1, false, 1000).id)
		openings[ids] = true
	check.call(registry.eligible(1, false, 1000, false).size() >= 8 and openings.size() >= 20,
		"runs open with varied games: a wide level-1 pool and %d different openings in 40 runs" % openings.size())
	var off := registry.definitions[0].duplicate() as MiniGameDefinition
	off.enabled = false
	var only_off := MiniGameRegistry.new()
	only_off.definitions.append(off)
	check.call(only_off.eligible(10, true, 5000, true).is_empty() and MiniGameSelector.new(1).pick(only_off, 10) == null,
		"disabled games are never eligible and an empty pool returns null")
	var selector := MiniGameSelector.new(4545)
	var repeats: int = 0
	var category_runs: int = 0
	var history: Array[MiniGameDefinition] = []
	for index: int in 2000:
		var game: MiniGameDefinition = selector.pick(registry, 10, false, 3000)
		var last_five: Array = history.slice(maxi(0, history.size() - 5)).map(func(item: MiniGameDefinition) -> StringName: return item.id)
		if game.id in last_five:
			repeats += 1
		if history.size() >= 2 and history[-1].family_id() == game.family_id() and history[-2].family_id() == game.family_id():
			category_runs += 1
		history.append(game)
	check.call(repeats == 0 and category_runs == 0, "2000 picks: no game repeats within five, no category three in a row (%d, %d)" % [repeats, category_runs])
	var tiny := MiniGameRegistry.new()
	tiny.definitions.append(registry.definitions[0])
	var small := MiniGameSelector.new(7)
	var same: bool = true
	for index: int in 20:
		same = same and small.pick(tiny, 10, true, 5000, true) == registry.definitions[0]
	check.call(same, "a one-game pool still returns that game every round without looping")
