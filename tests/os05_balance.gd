extends RefCounted


func run(check: Callable, registry: MiniGameRegistry) -> void:
	_test_levels(check, registry)
	_test_selection(check, registry)
	_test_profiles(check)
	_test_adaptive(check)
	_test_combo(check)


func _test_levels(check: Callable, registry: MiniGameRegistry) -> void:
	var manager := DifficultyManager.new()
	var valid: bool = true
	for index: int in range(DifficultyManager.DEFAULT_THRESHOLDS.size()):
		var threshold: int = DifficultyManager.DEFAULT_THRESHOLDS[index]
		valid = valid and manager.level_for(threshold) == index + 1
		if index > 0:
			valid = valid and manager.level_for(threshold - 1) == index
		for duration: int in RoundDuration.VALUES:
			valid = valid and not registry.eligible(index + 1, false, duration).is_empty()
	check.call(valid and manager.level_for(999999) == 10, "all ten thresholds and duration-specific eligible pools are valid")
	manager.score_thresholds = [0, 9]
	check.call(manager.level_for(5) == 2, "malformed difficulty thresholds use the validated defaults")


func _test_selection(check: Callable, registry: MiniGameRegistry) -> void:
	var first := MiniGameSelector.new(42)
	var duplicate := MiniGameSelector.new(42)
	var visited: Dictionary[StringName, bool] = {}
	var valid: bool = true
	var previous: StringName
	var previous_category: StringName
	var category_changes: int = 0
	for iteration: int in range(450):
		var picked: MiniGameDefinition = first.pick(registry, 10, false, 4000)
		var same: MiniGameDefinition = duplicate.pick(registry, 10, false, 4000)
		valid = valid and picked == same and picked.id != previous and picked.id != &"multi_touch"
		category_changes += int(picked.category != previous_category)
		previous_category = picked.category
		previous = picked.id
		visited[picked.id] = true
	check.call(valid and visited.size() == registry.eligible(10, false, 4000).size()
		and category_changes > 350, "weighted choices are seeded, diverse and cover the eligible catalog")

	var fixture := MiniGameRegistry.new()
	var candidate := registry.definitions[0].duplicate() as MiniGameDefinition
	candidate.requires_color_discrimination = true
	candidate.minimum_duration_ms = 2000
	candidate.maximum_duration_ms = 3000
	fixture.definitions.append(candidate)
	check.call(first.pick(fixture, 1, false, 2000) == null
		and first.pick(fixture, 1, false, 1000, true) == null
		and first.pick(fixture, 1, false, 4000, true) == null
		and first.pick(fixture, 1, false, 3000, true) == candidate,
		"selector filters duration and color-only capabilities before using a sole eligible fallback")


func _test_profiles(check: Callable) -> void:
	var analyzer := PerformanceAnalyzer.new()
	for index: int in range(28):
		var round_sample: RoundPerformance = _sample(1000, true, 250000, 500000)
		round_sample.difficulty = 4
		analyzer.record(round_sample)
	var wait: RoundPerformance = _sample(1000, true, -1, 0)
	wait.id = &"dont_tap"
	wait.active_usec = 1000000
	analyzer.record(wait)
	var missed: RoundPerformance = _sample(1000, false, -1, 0)
	missed.reason = &"ROUND_TIMEOUT"
	analyzer.record(missed)
	missed = _sample(3000, false, -1, 0)
	missed.reason = &"ROUND_WRONG_CHOICE"
	missed.input_count = 1
	analyzer.record(missed)
	var summary: RunPerformance = analyzer.summary()
	var short_profile: PlayerSkillProfile = analyzer.profile(1000)
	var long_profile: PlayerSkillProfile = analyzer.profile(3000)
	check.call(summary.average_reaction_ms == 250 and summary.highest_difficulty == 4
		and summary.longest_streak == 29 and summary.timeout_count == 1 and summary.incorrect_input_count == 1,
		"run summary separates streak, errors, timeouts and applicable reaction time")
	check.call(short_profile.sample_count == 20 and is_equal_approx(short_profile.average_normalized_reaction, 0.5)
		and long_profile.sample_count == 1 and long_profile.average_normalized_reaction < 0.0,
		"profiles normalize against the applicable window and retain separate bounded duration histories")
	var recovered := PerformanceAnalyzer.new()
	recovered.restore_profiles(analyzer.export_profiles())
	check.call(recovered.profile(1000).sample_count == 20 and recovered.profile(3000).sample_count == 1
		and recovered.summary().round_count == 0 and recovered.summary().average_reaction_ms == -1,
		"restored windows never leak previous run statistics into the new run")


func _test_adaptive(check: Callable) -> void:
	var adaptive := AdaptiveDifficultyController.new()
	var twin := AdaptiveDifficultyController.new()
	var profile := PlayerSkillProfile.new()
	profile.sample_count = 7
	profile.success_rate = 1.0
	profile.average_normalized_reaction = 0.2
	var valid: bool = adaptive.evaluate(5, profile) == 5 and twin.evaluate(5, profile) == 5
	profile.sample_count = 12
	var expected: Array[int] = [5, 6, 6, 6]
	for level: int in expected:
		valid = valid and adaptive.evaluate(5, profile) == level and twin.evaluate(5, profile) == level
	profile.success_rate = 0.25
	for level: int in [6, 5, 5, 4, 4]:
		valid = valid and adaptive.evaluate(5, profile) == level and twin.evaluate(5, profile) == level
	profile.success_rate = 0.52
	valid = valid and adaptive.evaluate(5, profile) == 4
	check.call(valid and adaptive.evaluate(1, profile) == 1 and profile.duration_ms == 1000,
		"adaptation waits for samples, is deterministic, applies hysteresis and stays within one level")


func _test_combo(check: Callable) -> void:
	var combo := ComboTracker.new()
	var found: Array[int] = []
	for index: int in range(102):
		combo.award()
		if not combo.key.is_empty():
			found.append(index + 1)
	combo.reset()
	check.call(found == [5, 10, 25, 50, 100] and combo.streak == 0 and combo.key.is_empty(),
		"combo milestones appear once at the five documented streaks")


func _sample(duration: int, success: bool, reaction_usec: int, window_usec: int) -> RoundPerformance:
	var sample := RoundPerformance.new()
	sample.id = &"tap_target"
	sample.category = &"reaction"
	sample.duration_ms = duration
	sample.success = success
	sample.active_usec = maxi(reaction_usec, 0)
	sample.reaction_usec = reaction_usec
	sample.reaction_window_usec = window_usec
	return sample
