extends RefCounted


func run(_runner: Node, check: Callable, registry: MiniGameRegistry) -> void:
	for modifier: ChallengeModifierDefinition in ChallengeModifierRegistry.CATALOG:
		var definition: MiniGameDefinition = _definition(registry, modifier.game_ids[0])
		var level: int = modifier.minimum_difficulty
		var duration: int = modifier.minimum_duration_ms
		var valid: bool = true
		var enabled: int = 0
		for seed_value: int in range(1000):
			var picked: ChallengeModifierDefinition = ChallengeModifierRegistry.pick(definition, level, duration, seed_value)
			enabled += int(picked != null)
			if picked != ChallengeModifierRegistry.pick(definition, level, duration, seed_value) \
					or ChallengeModifierRegistry.pick(definition, level - 1, duration, seed_value) != null:
				valid = false
				break
			var game: BaseMiniGame = _prepare(definition, level, duration, seed_value, modifier)
			var twin: BaseMiniGame = _prepare(definition, level, duration, seed_value, modifier)
			valid = valid and _signature(game) == _signature(twin) and _valid_effect(game, modifier.kind)
			if modifier.kind == ChallengeModifierDefinition.Kind.MEMORY_PREVIEW:
				var recall: MemoryPreviewController = game.get("_recall")
				game.begin_preview()
				valid = valid and recall.reference.visible and not recall.showing_choices
				game.start()
				valid = valid and not recall.reference.visible and recall.showing_choices
			game.free()
			twin.free()
		check.call(valid and enabled > 0 and enabled < 1000,
			"modifier %s validates and reproduces its effect across 1000 seeds" % modifier.resource_path.get_file())
		check.call(not modifier.supports(definition, level, duration - 1),
			"modifier %s rejects shorter durations" % modifier.resource_path.get_file())

	var arithmetic: MiniGameDefinition = _definition(registry, &"quick_math")
	var entry_math := _prepare(arithmetic, 3, 1000, 419, null) as NumericChallenge
	var advanced_math := _prepare(arithmetic, 6, 1000, 419, null) as NumericChallenge
	check.call(entry_math.answers.max() - entry_math.answers.min() == 6
		and advanced_math.answers.max() - advanced_math.answers.min() == 3
		and ChallengeSolvabilityValidator.validate(entry_math)
		and ChallengeSolvabilityValidator.validate(advanced_math),
		"arithmetic distractors get closer as difficulty increases")
	entry_math.free()
	advanced_math.free()

	var motion: MiniGameDefinition = _definition(registry, &"moving_target")
	var ordinary := _prepare(motion, 10, 3000, 313, null) as MovingTarget
	var enhanced := _prepare(motion, 10, 3000, 313,
		ChallengeModifierRegistry.CATALOG[ChallengeModifierDefinition.Kind.MOVEMENT]) as MovingTarget
	check.call(ordinary.center_at(500000) != enhanced.center_at(500000),
		"movement modifier changes the actual trajectory at maximum difficulty")
	ordinary.free()
	enhanced.free()

	var tap: MiniGameDefinition = _definition(registry, &"tap_target")
	var spoof := ChallengeModifierDefinition.new()
	spoof.kind = ChallengeModifierDefinition.Kind.REVERSE_RULE
	spoof.game_ids = [&"tap_target"]
	var rejected := tap.scene.instantiate() as BaseMiniGame
	rejected.configure(MiniGameContext.new(tap, 1, 8, 1))
	rejected.context.modifier = spoof
	check.call(not ChallengeSolvabilityValidator.validate(rejected), "solvability rejects unsupported modifier/game pair")
	rejected.free()


func _definition(registry: MiniGameRegistry, id: StringName) -> MiniGameDefinition:
	for definition: MiniGameDefinition in registry.definitions:
		if definition.id == id:
			return definition
	return null


func _prepare(definition: MiniGameDefinition, level: int, duration: int, seed_value: int,
		modifier: ChallengeModifierDefinition) -> BaseMiniGame:
	var game := definition.scene.instantiate() as BaseMiniGame
	game.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	game.size = Vector2(936, 1200)
	game.configure(MiniGameContext.new(definition, 1, level, seed_value, duration, modifier))
	assert(game.prepare())
	return game


func _signature(game: BaseMiniGame) -> Array:
	if game is SwipeDirection:
		return [game.shown_direction, game.reverse]
	if game is MovingTarget:
		return [game.trajectory_phase, game.center_at(250000)]
	if game is NumericChallenge:
		return [game.answer, game.answers, game.correct_index]
	if game is ChoiceGrid:
		return [game.correct_index, game.cells, game.get("_choice_shapes"), game.get("_choice_colors")]
	return []


func _valid_effect(game: BaseMiniGame, kind: ChallengeModifierDefinition.Kind) -> bool:
	if not ChallengeSolvabilityValidator.validate(game):
		return false
	match kind:
		ChallengeModifierDefinition.Kind.REVERSE_RULE:
			return (game as SwipeDirection).reverse
		ChallengeModifierDefinition.Kind.ADDITIONAL_DISTRACTOR:
			return (game as NumericChallenge).answers.size() == 6
		ChallengeModifierDefinition.Kind.MIRROR_LAYOUT:
			return (game as ChoiceGrid).cells[0].get_center().x > game.size.x * 0.5
		ChallengeModifierDefinition.Kind.MOVEMENT:
			var moving := game as MovingTarget
			var safe_area: Rect2 = moving.play_area().grow(-moving.target_radius())
			for elapsed: int in [0, 125000, 500000, 1000000, 2000000]:
				if not safe_area.has_point(moving.center_at(elapsed)):
					return false
			return true
		ChallengeModifierDefinition.Kind.MEMORY_PREVIEW:
			var shapes: Array[int] = game.get("_choice_shapes")
			return shapes.size() == 4 and shapes.count(shapes[(game as ChoiceGrid).correct_index]) == 1
		ChallengeModifierDefinition.Kind.DUAL_CONDITION:
			var colors: Array[int] = game.get("_choice_colors")
			var shapes: Array[int] = game.get("_choice_shapes")
			var index: int = (game as ChoiceGrid).correct_index
			return colors.count(colors[index]) == 2 and shapes.count(shapes[index]) == 2
	return false
