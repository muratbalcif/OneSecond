extends RefCounted

const COUNTDOWN_USEC: int = 100000
const FEEDBACK_USEC: int = 80000

var _now_usec: int
var _catalog: MiniGameRegistry
var _runner: Node
var _check: Callable


func run(runner: Node, check: Callable, registry: MiniGameRegistry) -> void:
	_runner = runner
	_check = check
	_catalog = registry
	_mode_definitions()
	_classic()
	_survival()
	_marathon()
	_zen()
	_extreme()
	_category()


func _mode_definitions() -> void:
	var table: GameModeRegistry = load("res://data/game_modes.tres")
	var ids: Array[StringName] = []
	for entry: GameModeDefinition in table.definitions:
		ids.append(entry.id)
	_check.call(table.is_valid() and ids.size() == 6 and ids.has(&"classic") and ids.has(&"survival")
		and ids.has(&"marathon") and ids.has(&"zen") and ids.has(&"extreme") and ids.has(&"category_master"),
		"mode registry exposes all six valid unique resource definitions")
	var normal: Array[int] = RoundDuration.VALUES
	_check.call(GameModeRegistry.by_id(&"classic").supported_durations == normal
		and GameModeRegistry.by_id(&"survival").supported_durations == normal
		and GameModeRegistry.by_id(&"marathon").supported_durations == normal
		and GameModeRegistry.by_id(&"category_master").supported_durations == normal
		and GameModeRegistry.by_id(&"extreme").supported_durations == [1000]
		and GameModeRegistry.by_id(&"zen").supported_durations.is_empty(),
		"mode durations are explicit, with fixed Extreme and untimed Zen")
	var draft := RunConfiguration.new(2000, false, false, false, &"survival")
	var game: GameController = _create(draft, [&"tap_target"])
	draft.mode_id = &"marathon"
	draft.duration_ms = 5000
	draft.allow_multitouch = true
	_check.call(game.configuration.mode_id == &"survival" and game.configuration.duration_ms == 2000
		and not game.configuration.allow_multitouch and game.lives == 3,
		"active runs retain a snapshot when the menu draft is edited")
	_release(game)


func _classic() -> void:
	for duration_ms: int in [1000, 2000, 3000, 4000, 5000]:
		var game: GameController = _create(RunConfiguration.new(duration_ms), [&"tap_target"])
		_start(game)
		var valid: bool = game.round.timer.remaining_ms() == duration_ms
		_win(game)
		valid = valid and game.scoring.score == 1
		_advance_feedback(game)
		_start(game)
		_lose(game)
		_advance_feedback(game)
		_check.call(valid and game.session.phase == GameState.Phase.GAME_OVER,
			"Classic preserves its %d ms timer, single-point scoring and first-failure end" % duration_ms)
		_release(game)


func _survival() -> void:
	var game: GameController = _create(RunConfiguration.new(2000, false, false, false, &"survival"), [&"tap_target"])
	var before: bool = game.lives == 3
	_start(game)
	_win(game)
	before = before and game.lives == 3 and game.scoring.score == 1
	_advance_feedback(game)
	for expected: int in [2, 1, 0]:
		if game.session.phase == GameState.Phase.COUNTDOWN:
			_start(game)
		var old_id: int = game.session.round_id
		var mini_game: BaseMiniGame = game.round.mini_game
		if expected == 1:
			_now_usec += 2000000
			game._process(0.0)
		else:
			_lose(game)
		mini_game.failed.emit(&"ROUND_WRONG_CHOICE")
		game.round.resolved.emit(old_id, false, &"ROUND_WRONG_CHOICE")
		_check.call(game.lives == expected and game.scoring.score == 1,
			"Survival leaves %d lives after one failure, ignoring duplicate results" % expected)
		if expected == 2:
			game.pause_round()
			_now_usec += 500000
			var paused: bool = game.session.phase == GameState.Phase.PAUSED and game.lives == 2
			game.resume_round()
			_check.call(paused and game.session.phase == GameState.Phase.ROUND_FAILED,
				"Survival preserves remaining lives when paused during failure feedback")
		_advance_feedback(game)
		_check.call(game.session.phase == (GameState.Phase.GAME_OVER if expected == 0 else GameState.Phase.COUNTDOWN),
			"Survival continues only while a life remains")
		if expected > 0:
			_start(game)
			game.round.resolved.emit(old_id, false, &"ROUND_WRONG_CHOICE")
			_check.call(game.session.phase == GameState.Phase.PLAYING and game.lives == expected,
				"an old Survival outcome cannot affect the next active round")
	_release(game)
	var restart: GameController = _create(RunConfiguration.new(2000, false, false, false, &"survival"), [&"dont_tap"], true)
	_start(restart)
	_now_usec += 2000000
	restart._process(0.0)
	_check.call(before and restart.lives == 3 and restart.scoring.score == 1
		and restart.session.phase == GameState.Phase.ROUND_SUCCESS,
		"Survival restart starts at three lives and a successful deadline costs no life")
	_release(restart)


func _marathon() -> void:
	var configuration := RunConfiguration.new(5000, false, false, false, &"marathon")
	var game: GameController = _create(configuration, [&"tap_target"])
	var before: int = game.session_clock.remaining_ms()
	_now_usec += COUNTDOWN_USEC - 1
	game._process(0.0)
	_check.call(game.session.phase == GameState.Phase.COUNTDOWN and game.session_clock.remaining_ms() == before,
		"Marathon session clock does not spend time during the initial preview")
	_now_usec += 1
	game._process(0.0)
	_check.call(game.session_clock.remaining_ms() == 60000 and game.round.timer.remaining_ms() == 5000,
		"Marathon starts a 60000 ms session and an independent 5000 ms round")
	_now_usec += 120000
	_lose(game)
	_advance_feedback(game)
	_now_usec += COUNTDOWN_USEC - 1
	game._process(0.0)
	var remaining: int = game.session_clock.remaining_ms()
	_check.call(game.session.phase == GameState.Phase.COUNTDOWN and game.scoring.score == 0
		and remaining < 59800, "Marathon failure continues and subsequent feedback and preview spend session time")
	game.set_foreground(false)
	_now_usec += 8000000
	game._process(0.0)
	game.set_foreground(true)
	_check.call(game.session.phase == GameState.Phase.PAUSED and game.session_clock.remaining_ms() == remaining,
		"Marathon background suspension freezes the session clock and requires explicit resume")
	game.resume_round()
	_start(game)
	var until_end: int = game.session_clock.remaining_ms() * 1000
	game.session_clock.start(5000)
	game.round.timer.start(5000)
	var endings: Array[StringName] = []
	game.finished.connect(func(_score: int, reason: StringName) -> void: endings.append(reason))
	_now_usec += 5000000
	game.submit_input(_space())
	game._process(0.0)
	_now_usec += maxi(1, until_end)
	game.submit_input(_space())
	_check.call(game.scoring.score == 0 and game.session.phase == GameState.Phase.GAME_OVER
		and endings == [&"SESSION_COMPLETE"], "simultaneous deadlines and late Marathon input end once without scoring")
	_release(game)

	game = _create(configuration, [&"tap_target"])
	_start(game)
	game.session_clock.start(3)
	_now_usec += 2999
	game.submit_input(_space())
	_check.call(game.scoring.score == 1 and game.session.phase == GameState.Phase.ROUND_SUCCESS,
		"input one microsecond before the Marathon deadline can score")
	_now_usec += 1
	game._process(0.0)
	_check.call(game.session.phase == GameState.Phase.GAME_OVER and game.scoring.score == 1,
		"Marathon keeps the point earned before expiration")
	_release(game)

	game = _create(configuration, [&"tap_target"])
	_start(game)
	game.session_clock.start(3000)
	_win(game)
	_advance_feedback(game)
	_check.call(game.session.phase == GameState.Phase.COUNTDOWN and game.configuration.duration_ms == 5000,
		"a quick challenge can fit the final Marathon window without shortening its round duration")
	_start(game)
	_check.call(game.round.timer.remaining_ms() == 5000, "the final Marathon round retains its full configured timer")
	game.session_clock.start(81)
	_win(game)
	_advance_feedback(game)
	_check.call(game.session.phase == GameState.Phase.GAME_OVER and game.scoring.score == 2,
		"Marathon ends cleanly when even the next countdown cannot fit")
	_release(game)

	game = _create(configuration, [&"tap_target"])
	_start(game)
	game.session_clock.start(600)
	_win(game)
	_advance_feedback(game)
	var admitted: bool = game.session.phase == GameState.Phase.COUNTDOWN
	_now_usec += 180000
	game._process(0.0)
	_check.call(admitted and game.session.phase == GameState.Phase.GAME_OVER and game.scoring.score == 1,
		"a delayed final Marathon preview cannot activate an infeasible challenge")
	_release(game)


func _zen() -> void:
	var configuration := RunConfiguration.new(1000, false, false, false, &"zen")
	var game: GameController = _create(configuration, [&"tap_target"])
	_start(game)
	var context: MiniGameContext = game.round.mini_game.context
	var old_seed: int = context.seed_value
	var old_round_id: int = game.session.round_id
	_now_usec += 9000000
	game._process(0.0)
	_check.call(game.session.phase == GameState.Phase.PLAYING and not game.round.timer.expired()
		and game.round.timer.elapsed_usec() == 9000000, "Zen practice has an explicit untimed round")
	game.pause_round()
	_now_usec += 3000000
	_check.call(game.round.timer.elapsed_usec() == 9000000, "Zen pause freezes intrinsic elapsed time")
	game.resume_round()
	_lose(game)
	_advance_feedback(game)
	_check.call(game.session.phase == GameState.Phase.ROUND_FAILED, "Zen mistakes leave practice available for retry")
	game.retry_practice()
	_advance_feedback(game)
	_check.call(game.session.phase == GameState.Phase.COUNTDOWN and game.session.round_id > old_round_id
		and game.round.mini_game.context.seed_value == old_seed and game.scoring.score == 0,
		"Zen retries the same challenge and seed under a new round token")
	_start(game)
	old_round_id = game.session.round_id
	game.skip_practice()
	game._process(0.0)
	_check.call(game.session.phase == GameState.Phase.COUNTDOWN and game.session.round_id > old_round_id
		and game.scoring.score == 0, "Zen skip advances without awarding a point")
	game.end_practice()
	_check.call(game.session.phase == GameState.Phase.GAME_OVER and game.reason == &"PRACTICE_COMPLETE",
		"Zen practice ends explicitly")
	_release(game)

	# Waiting for an ordinary deadline is the whole Dont Tap challenge, so it cannot be untimed.
	game = _create(configuration, [&"dont_tap"], true)
	_check.call(game.session.phase == GameState.Phase.GAME_OVER and not is_instance_valid(game.round.mini_game),
		"Zen excludes Dont Tap rather than waiting for a disabled deadline")
	_release(game)

	game = _create(configuration, [&"hold_release"], true)
	_start(game)
	var hold := game.round.mini_game as HoldRelease
	if hold != null:
		_now_usec += 3000000
		game.submit_input(_touch(hold, true))
		_now_usec += hold.window_usec.x - 1
		game.submit_input(_touch(hold, false))
	_check.call(game.session.phase == GameState.Phase.ROUND_FAILED and game.reason == &"ROUND_EARLY_RELEASE",
		"Zen Hold and Release retains its intrinsic minimum after the ordinary deadline would have passed")
	_release(game)

	game = _create(configuration, [&"hold_release"], true)
	_start(game)
	hold = game.round.mini_game as HoldRelease
	if hold != null:
		_now_usec += 3000000
		game.submit_input(_touch(hold, true))
		_now_usec += hold.window_usec.x
		game.submit_input(_touch(hold, false))
	_check.call(game.session.phase == GameState.Phase.ROUND_SUCCESS and game.scoring.score == 1,
		"Zen Hold and Release accepts a valid intrinsic hold with no ordinary timeout")
	_release(game)

	game = _create(RunConfiguration.new(1000, false, false, false, &"zen", &"shape", 3),
		[&"tap_target", &"smallest_shape"])
	_check.call(is_instance_valid(game.round.mini_game) and game.current_difficulty == 3
		and game.round.mini_game.context.definition.category == &"shape",
		"Zen honors a requested category and fixed practice level")
	_release(game)
	game = _create(RunConfiguration.new(1000, false, false, false, &"zen", &"shape", 1),
		[&"tap_target", &"smallest_shape"])
	_check.call(game.session.phase == GameState.Phase.GAME_OVER and not is_instance_valid(game.round.mini_game),
		"Zen rejects a category and practice level with no eligible challenge")
	_release(game)


func _extreme() -> void:
	var game: GameController = _create(RunConfiguration.new(5000, false, false, false, &"extreme"), [&"tap_target"])
	_check.call(game.session.phase == GameState.Phase.GAME_OVER and not is_instance_valid(game.round.mini_game),
		"Extreme rejects an unsupported requested duration")
	_release(game)
	game = _create(RunConfiguration.new(1000, false, true, false, &"extreme"), [&"tap_target"])
	_start(game)
	var correct: bool = game.current_difficulty == 5 and game.round.timer.remaining_ms() == 1000 \
		and not game.configuration.personalized and game.configuration.duration_ms == 1000
	game.scoring.score = 300
	_win(game)
	_advance_feedback(game)
	correct = correct and game.current_difficulty == 10
	_start(game)
	_lose(game)
	_advance_feedback(game)
	_check.call(correct and game.session.phase == GameState.Phase.GAME_OVER, "Extreme is fixed to 1000 ms, progresses from level 5 to 10 and ends at first failure")
	_release(game)


func _category() -> void:
	var configuration := RunConfiguration.new(3000, false, false, false, &"category_master", &"shape")
	var game: GameController = _create(configuration, [&"tap_target", &"largest_shape", &"smallest_shape"])
	var valid: bool = game.session.phase == GameState.Phase.COUNTDOWN
	var previous: StringName
	for iteration: int in range(8):
		var challenge: BaseMiniGame = game.round.mini_game
		if not is_instance_valid(challenge):
			valid = false
			break
		valid = valid and challenge.context.definition.category == &"shape" and challenge.context.definition.id != previous
		previous = challenge.context.definition.id
		_start(game)
		_win(game)
		_advance_feedback(game)
	_check.call(valid and game.scoring.score == 8, "Category Master stays within the category and avoids repetition with alternatives")
	_release(game)

	game = _create(RunConfiguration.new(1000, false, false, false, &"category_master", &"reflex"), [&"tap_target", &"multi_touch"])
	_check.call(game.session.phase == GameState.Phase.GAME_OVER and not is_instance_valid(game.round.mini_game),
		"Category Master rejects an empty accessible category without falling across categories")
	_release(game)
	game = _create(RunConfiguration.new(1000, true, false, false, &"category_master", &"reflex"), [&"tap_target", &"multi_touch"])
	_check.call(is_instance_valid(game.round.mini_game) and game.round.mini_game.context.definition.id == &"multi_touch",
		"Category Master restores eligibility with the required capability")
	_release(game)

	game = _create(RunConfiguration.new(1000, false, false, false, &"category_master", &"unregistered"), [&"tap_target"])
	_check.call(game.session.phase == GameState.Phase.GAME_OVER and not is_instance_valid(game.round.mini_game),
		"Category Master rejects an unregistered category")
	_release(game)


func stress(runner: Node, check: Callable, registry: MiniGameRegistry) -> void:
	_runner = runner
	_check = check
	_catalog = registry
	var modes: Array[StringName] = [&"classic", &"survival", &"marathon", &"zen", &"extreme", &"category_master"]
	var released: Array[WeakRef] = []
	var initial_children: int = runner.get_child_count()
	var valid: bool = true
	for index: int in range(1200):
		var mode: StringName = modes[index % modes.size()]
		var category: StringName = &"reaction" if mode == &"category_master" else &""
		var duration_ms: int = 1000 if mode == &"extreme" else 3000
		var game: GameController = _create(RunConfiguration.new(duration_ms, false, false, false, mode, category), [&"tap_target"])
		var outcomes: Array[StringName] = []
		game.finished.connect(func(_score: int, reason: StringName) -> void: outcomes.append(reason))
		_start(game)
		if index % 3 == 0:
			var remaining: int = game.round.timer.remaining_ms()
			game.set_foreground(false)
			_now_usec += 150000
			game._process(0.0)
			game.set_foreground(true)
			valid = valid and game.session.phase == GameState.Phase.PAUSED and game.round.timer.remaining_ms() == remaining
			game.resume_round()
		match mode:
			&"survival":
				_lose(game)
				game.round.resolved.emit(game.session.round_id, false, &"ROUND_WRONG_CHOICE")
				_advance_feedback(game)
				valid = valid and game.lives == 2 and game.session.phase == GameState.Phase.COUNTDOWN
			&"marathon":
				_now_usec += 60000000
				game._process(0.0)
				game._process(0.0)
				valid = valid and outcomes.size() == 1 and game.scoring.score == 0 \
					and game.performance.summary().session_active_ms == 60000
			&"zen":
				_lose(game)
				game.retry_practice()
				_advance_feedback(game)
				_start(game)
				game.skip_practice()
				game._process(0.0)
				valid = valid and game.session.phase == GameState.Phase.COUNTDOWN and outcomes.is_empty()
			_:
				_win(game)
				game.round.resolved.emit(game.session.round_id, true, &"")
				valid = valid and game.scoring.score == 1
		released.append(weakref(game))
		released.append(weakref(game.get_parent()))
		if is_instance_valid(game.round.mini_game):
			released.append(weakref(game.round.mini_game))
		_release(game)
		if index % 60 == 59:
			await runner.get_tree().process_frame
			valid = valid and runner.get_child_count() == initial_children
			for reference: WeakRef in released:
				valid = valid and reference.get_ref() == null
			released.clear()
	_check.call(valid, "1200 session transitions preserve scoring, lives and pause behavior and release all controllers")


func _create(configuration: RunConfiguration, ids: Array[StringName], entry_level: bool = false) -> GameController:
	var registry := MiniGameRegistry.new()
	for definition: MiniGameDefinition in _catalog.definitions:
		if definition.id in ids:
			if entry_level:
				var copy: MiniGameDefinition = definition.duplicate() as MiniGameDefinition
				copy.minimum_difficulty = 1
				registry.definitions.append(copy)
			else:
				registry.definitions.append(definition)
	var rules := GameRules.new()
	rules.registry = registry
	rules.difficulty = DifficultyManager.new()
	rules.countdown_ms = 100
	rules.feedback_ms = 80
	var host := Control.new()
	host.size = Vector2(936, 1200)
	_runner.add_child(host)
	var game := GameController.new()
	host.add_child(game)
	game.set_process(false)
	game.round.timer._clock = _time
	game.session_clock._clock = _time
	game._phase_timer._clock = _time
	game.begin(rules, host, 8123, configuration.allow_multitouch, configuration)
	return game


func _release(game: GameController) -> void:
	game.get_parent().queue_free()


func _start(game: GameController) -> void:
	_now_usec += COUNTDOWN_USEC
	game._process(0.0)


func _advance_feedback(game: GameController) -> void:
	_now_usec += FEEDBACK_USEC
	game._process(0.0)


func _win(game: GameController) -> void:
	if is_instance_valid(game.round.mini_game):
		game.round.mini_game.finish()


func _lose(game: GameController) -> void:
	if is_instance_valid(game.round.mini_game):
		game.round.mini_game.fail(&"ROUND_WRONG_CHOICE")


func _space() -> InputEventKey:
	var input := InputEventKey.new()
	input.physical_keycode = KEY_SPACE
	input.pressed = true
	return input


func _touch(hold: HoldRelease, pressed: bool) -> InputEventScreenTouch:
	var input := InputEventScreenTouch.new()
	input.position = hold.get_global_transform_with_canvas() * hold.target_center()
	input.pressed = pressed
	return input


func _time() -> int:
	return _now_usec
