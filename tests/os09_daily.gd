extends SceneTree

const SUNDAY: int = 1795910400 # 2026-11-29 00:00 UTC
const FIRST_CASE: int = 1767225600 # 2026-01-01 00:00 UTC
var _now_usec: int
var _utc: int = SUNDAY
var _count: int
var _failures: int
var _events: Array[ProgressionEvent] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rules: GameRules = load("res://data/game_rules.tres")
	_calendar()
	_generation(rules.registry)
	await _validate_generated_rounds(rules.registry)
	_shared_engine(rules)
	print("OS-09 daily: %d checks, %d failures" % [_count, _failures])
	quit(1 if _failures > 0 else 0)


func _calendar() -> void:
	var clock := ProgressionClock.new(func() -> int: return _utc)
	_check(clock.now() == SUNDAY and ProgressionClock.day(clock.now()) == "2026-11-29",
		"injected calendar clock returns canonical UTC")
	_check(ProgressionClock.week(SUNDAY) == "2026-W48"
		and ProgressionClock.week(SUNDAY + 86400) == "2026-W49"
		and ProgressionClock.next_week(SUNDAY) == SUNDAY + 86400,
		"ISO week starts on Monday at midnight UTC")
	var new_year: int = Time.get_unix_time_from_datetime_string("2021-01-01T00:00:00")
	_check(ProgressionClock.week(new_year) == "2020-W53"
		and ProgressionClock.week(new_year + 3 * 86400) == "2021-W01",
		"ISO week-year crosses the civil year boundary")
	var leap_day: int = Time.get_unix_time_from_datetime_string("2024-02-29T23:59:59")
	_check(ProgressionClock.day(leap_day) == "2024-02-29"
		and ProgressionClock.day(ProgressionClock.next_day(leap_day)) == "2024-03-01"
		and not DailyChallenge.is_canonical_date("2026-02-29"),
		"UTC midnight rollover respects leap years and rejects invalid dates")


func _generation(registry: MiniGameRegistry) -> void:
	var reverse_registry := MiniGameRegistry.new()
	reverse_registry.definitions = registry.definitions.duplicate()
	reverse_registry.definitions.reverse()
	var valid: bool = true
	var ids: Dictionary[String, bool] = {}
	var tested: int = 0
	for offset: int in 64:
		var date: String = ProgressionClock.day(FIRST_CASE + offset * 86400)
		for duration: int in RoundDuration.VALUES:
			for capability: int in 4:
				var daily := DailyChallenge.new(date, duration, (capability & 1) != 0, (capability & 2) != 0)
				var first: Array[DailyChallenge.RoundSpec] = daily.generate(registry)
				var second: Array[DailyChallenge.RoundSpec] = daily.generate(reverse_registry)
				if first.size() != 10 or second.size() != 10 or ids.has(daily.id):
					valid = false
					continue
				ids[daily.id] = true
				tested += 1
				var used: Dictionary[StringName, bool] = {}
				for index: int in 10:
					var game: MiniGameDefinition = first[index].definition
					valid = valid and game.id == second[index].definition.id and first[index].seed == second[index].seed \
						and (daily.allow_multitouch or game.input_type != MiniGameDefinition.InputType.MULTITOUCH) \
						and (daily.allow_color_only or not game.requires_color_discrimination) \
						and daily.duration_ms >= game.minimum_duration_ms and daily.duration_ms <= game.maximum_duration_ms \
						and not used.has(game.id)
					used[game.id] = true
	_check(valid and tested == 1280, "1,280 partition cases preserve ten reproducible rounds, durations and capabilities")
	_check(DailyChallenge.stable_seed("abc") == 4213142463398924266, "seed uses stable SHA-256 byte order")


func _validate_generated_rounds(registry: MiniGameRegistry) -> void:
	var host := Control.new()
	host.size = Vector2(936, 1200)
	root.add_child(host)
	var round := RoundController.new(RoundTimer.new(_monotonic))
	var tested: int = 0
	var valid: bool = true
	for offset: int in 8:
		var date: String = ProgressionClock.day(FIRST_CASE + offset * 86400)
		for duration: int in RoundDuration.VALUES:
			var daily := DailyChallenge.new(date, duration, offset % 2 == 0)
			for spec: DailyChallenge.RoundSpec in daily.generate(registry):
				tested += 1
				var context := MiniGameContext.new(spec.definition, tested, DailyChallenge.DIFFICULTY,
					spec.seed, duration, null)
				var ready: bool = round.prepare(context, host)
				if not ready:
					printerr("Invalid challenge task: ", daily.id, " ", spec.definition.id)
					valid = false
				round.dispose()
				if tested % 32 == 0:
					await process_frame
	_check(tested == 400 and valid, "400 generated tasks pass the production solvability gate")
	host.queue_free()
	await process_frame


func _shared_engine(source: GameRules) -> void:
	var host := Control.new()
	host.size = Vector2(1080, 1280)
	root.add_child(host)
	var rules: GameRules = source.duplicate()
	rules.registry = MiniGameRegistry.new()
	for definition: MiniGameDefinition in source.registry.definitions:
		if definition.id == &"tap_target":
			rules.registry.definitions.append(definition)
	var contract := DailyChallenge.new("2026-11-29", 3000)
	var controller := GameController.new()
	host.add_child(controller)
	controller.set_process(false)
	controller.progression_clock = ProgressionClock.new(func() -> int: return _utc)
	controller.round = RoundController.new(RoundTimer.new(_monotonic))
	controller._phase_timer = RoundTimer.new(_monotonic)
	controller.progression_event.connect(func(event: ProgressionEvent) -> void: _events.append(event))
	controller.begin(rules, host, 123, false, contract.configuration())
	for index: int in 10:
		_now_usec += rules.countdown_ms * 1000
		controller._process(0.0)
		_check(controller.session.phase == GameState.Phase.PLAYING and controller.round.timer.remaining_ms() == 3000,
			"daily round %d activates with the pinned deadline" % (index + 1))
		if index == 0:
			controller.set_foreground(false)
			_now_usec += 10000000
			controller._process(0.0)
			_check(controller.session.phase == GameState.Phase.PAUSED
				and controller.round.timer.remaining_ms() == 3000, "background time is excluded from the deadline")
			controller.set_foreground(true)
			controller.resume_round()
		if index == 5:
			_utc = SUNDAY + 86400
		if index % 2 == 0:
			controller.round.mini_game.completed.emit({})
			controller.round.mini_game.completed.emit({})
		else:
			_now_usec += 3000000
			controller._process(0.0)
		_now_usec += rules.feedback_ms * 1000
		controller._process(0.0)
	_check(controller.session.phase == GameState.Phase.GAME_OVER and controller.scoring.score == 5
		and controller.performance.summary().failed_rounds == 5 and not controller.configuration.record_eligible,
		"shared controller counts five successes and five timeouts, then ends after round ten")
	controller.emit_run_completed_if_needed()
	controller.emit_run_completed_if_needed()
	_check(_events.size() == 11 and _events.back().kind == ProgressionEvent.Kind.DAILY_CHALLENGE_COMPLETED
		and _events.back().rounds == 10 and _events.back().challenge_id == contract.id
		and _events.back().timestamp == SUNDAY + 86400,
		"duplicate callbacks do not create events and midnight does not change the challenge ID")
	host.queue_free()


func _monotonic() -> int:
	return _now_usec


func _check(condition: bool, message: String) -> void:
	_count += 1
	if not condition:
		_failures += 1
		printerr("FAIL ", message)
