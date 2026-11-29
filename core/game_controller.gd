class_name GameController
extends Node

signal changed
signal round_scored(score: int)
signal finished(score: int, reason: StringName)

var session: GameSession
var scoring: ScoreManager = ScoreManager.new()
var round: RoundController = RoundController.new()
var rules: GameRules
var reason: StringName = &""
var performance: PerformanceAnalyzer = PerformanceAnalyzer.new()
var combo: ComboTracker = ComboTracker.new()
var current_difficulty: int = 1
var lives: int = 3
var session_clock: RoundTimer = RoundTimer.new()
var _session_started: bool = false
var _practice_definition: MiniGameDefinition
var _practice_seed: int
var _retry_practice: bool = false
var _continue_after_failure: bool = false
var configuration: RunConfigurationSnapshot:
	get: return session.configuration
	set(_value): pass

const GENERATION_ATTEMPTS: int = 3
var _foreground: bool = true
var _adaptive: AdaptiveDifficultyController = AdaptiveDifficultyController.new()
var _previous_category: StringName
var _host: Control
var _selector: MiniGameSelector
var _phase_timer: RoundTimer = RoundTimer.new()


func begin(config: GameRules, host: Control, run_seed: int, allow_multitouch: bool = false,
		run_configuration: RunConfiguration = null) -> void:
	rules = config
	_host = host
	var settings: RunConfiguration = run_configuration if run_configuration != null else RunConfiguration.new(1000, allow_multitouch)
	session = GameSession.new(run_seed, settings)
	_selector = MiniGameSelector.new(run_seed)
	round.untimed = configuration.mode_id == &"zen"
	session.phase_changed.connect(_on_phase_changed)
	round.resolved.connect(_on_resolved)
	_prepare_round()


func _prepare_round() -> void:
	session.advance(GameState.Phase.PREPARING)
	round.dispose()
	if rules.registry != null and rules.registry.is_valid() and rules.difficulty != null:
		var profile: PlayerSkillProfile
		var baseline: int = rules.difficulty.level_for(scoring.score)
		if configuration.mode_id == &"extreme":
			baseline = maxi(5, baseline)
		if configuration.personalized:
			profile = performance.profile(configuration.duration_ms)
			var adjusted: int = _adaptive.evaluate(baseline, profile, _previous_category)
			current_difficulty = clampi(adjusted, current_difficulty - 1, current_difficulty + 1)
		else:
			current_difficulty = baseline
		if configuration.mode_id == &"category_master":
			while current_difficulty < 10 and rules.registry.eligible(current_difficulty, configuration.allow_multitouch, configuration.duration_ms, configuration.allow_color_only, configuration.selected_category).is_empty():
				current_difficulty += 1
		if configuration.mode_id == &"zen":
			if _retry_practice and _practice_definition != null:
				_retry_practice = false
				if _mount_round(_practice_definition, _practice_seed, null):
					return
			var practice_games: Array[MiniGameDefinition] = []
			for candidate: MiniGameDefinition in rules.registry.eligible(current_difficulty, configuration.allow_multitouch, configuration.duration_ms, configuration.allow_color_only):
				if candidate.id in [&"tap_target", &"color_choice", &"largest_shape", &"odd_shape", &"smallest_shape", &"missing_number", &"quick_math", &"count_objects", &"mirror_match", &"missing_piece"]:
					practice_games.append(candidate)
			if not practice_games.is_empty():
				var seed_value: int = _selector.next_seed()
				var index: int = posmod(seed_value, practice_games.size())
				if _mount_round(practice_games[index], seed_value, null):
					_practice_definition = practice_games[index]
					_practice_seed = seed_value
					return
			reason = &"ROUND_UNAVAILABLE"
			_game_over()
			return
		var definition: MiniGameDefinition = _selector.pick(rules.registry, current_difficulty,
			configuration.allow_multitouch, configuration.duration_ms, configuration.allow_color_only, profile, configuration.selected_category)
		if definition != null and _prepare_candidate(definition):
			return
	round.dispose()
	reason = &"ROUND_UNAVAILABLE"
	_game_over()


func _prepare_candidate(definition: MiniGameDefinition) -> bool:
	var seed_value: int = _selector.next_seed()
	var modifier: ChallengeModifierDefinition = ChallengeModifierRegistry.pick(
		definition, current_difficulty, configuration.duration_ms, seed_value)
	for attempt: int in range(GENERATION_ATTEMPTS):
		var derived_seed: int = seed_value + attempt * 104729
		if _mount_round(definition, derived_seed, modifier):
			return true

	if OS.is_debug_build():
		push_warning("Challenge rejected after bounded retries: %s" % definition.id)
	if modifier != null and _mount_round(definition, seed_value, null):
		return true
	var eligible: Array[MiniGameDefinition] = rules.registry.eligible(current_difficulty,
		configuration.allow_multitouch, configuration.duration_ms, configuration.allow_color_only, configuration.selected_category)
	# Prefer the known static challenge, then try each other eligible definition once.
	for fallback: MiniGameDefinition in eligible:
		if fallback.id == &"tap_target" and fallback != definition:
			if _mount_round(fallback, seed_value, null):
				_selector.remember(fallback)
				return true
			break
	for fallback: MiniGameDefinition in eligible:
		if fallback != definition and fallback.id != &"tap_target" and _mount_round(fallback, seed_value, null):
			_selector.remember(fallback)
			return true
	return false


func _mount_round(definition: MiniGameDefinition, seed_value: int, modifier: ChallengeModifierDefinition) -> bool:
	var context := MiniGameContext.new(definition, session.round_id, current_difficulty, seed_value,
		configuration.duration_ms, modifier)
	if not round.prepare(context, _host):
		round.dispose()
		return false
	var preview_ms: int = maxi(rules.countdown_ms, definition.minimum_preview_ms)
	if modifier != null:
		preview_ms = maxi(preview_ms, modifier.minimum_preview_ms)
	_phase_timer.start(preview_ms)
	session.advance(GameState.Phase.COUNTDOWN)
	return true


func _process(_delta: float) -> void:
	if session == null:
		return
	if _session_started and session_clock.expired():
		_end_marathon()
		return
	match session.phase:
		GameState.Phase.COUNTDOWN:
			if _phase_timer.expired() and _foreground:
				# Dispatch queued events while the input gate is still closed.
				Input.flush_buffered_events()
				if session.phase == GameState.Phase.COUNTDOWN and _foreground:
					if configuration.mode_id == &"marathon" and not _session_started:
						session_clock.start(60000)
						_session_started = true
					round.start()
					session.advance(GameState.Phase.PLAYING)
			elif not _foreground:
				pause_round()
		GameState.Phase.PLAYING:
			round.poll()
		GameState.Phase.ROUND_SUCCESS:
			if _phase_timer.expired() and _foreground:
				_prepare_round()
		GameState.Phase.ROUND_FAILED:
			if _phase_timer.expired() and _foreground:
				if configuration.mode_id == &"zen" and reason != &"PRACTICE_SKIPPED" and not _retry_practice:
					return
				if _continue_after_failure:
					_prepare_round()
				else:
					_game_over()


func _end_marathon() -> void:
	if session.phase == GameState.Phase.GAME_OVER:
		return
	round.dispose()
	session_clock.stop()
	reason = &"SESSION_COMPLETE"
	_game_over()


func set_foreground(active: bool) -> void:
	_foreground = active
	if not active and session != null:
		session_clock.pause()
		pause_round()
	


func submit_input(input: InputEvent) -> void:
	if _session_started and session_clock.expired():
		_end_marathon()
		return
	if session.phase == GameState.Phase.PLAYING and _foreground:
		round.submit_input(input)


func pause_round() -> void:
	match session.phase:
		GameState.Phase.PLAYING:
			round.poll()
			if session.phase != GameState.Phase.PLAYING:
				return
			round.pause()
		GameState.Phase.COUNTDOWN, GameState.Phase.ROUND_SUCCESS, GameState.Phase.ROUND_FAILED:
			_phase_timer.pause()
		_:
			return
	session_clock.pause()
	session.advance(GameState.Phase.PAUSED)


func resume_round() -> void:
	if session.phase != GameState.Phase.PAUSED or not _foreground:
		return
	Input.flush_buffered_events()
	if session.phase != GameState.Phase.PAUSED or not _foreground:
		return
	var suspended: GameState.Phase = session.suspended
	session_clock.resume()
	session.advance(suspended)
	if suspended == GameState.Phase.PLAYING:
		round.resume()
	else:
		_phase_timer.resume()


func _on_resolved(id: int, success: bool, failure_reason: StringName) -> void:
	if session.phase != GameState.Phase.PLAYING or id != session.round_id:
		return
	if _session_started and session_clock.expired():
		_end_marathon()
		return
	reason = failure_reason
	var sample := RoundPerformance.new()
	var definition: MiniGameDefinition = round.mini_game.context.definition
	sample.id = definition.id
	sample.category = definition.category
	sample.duration_ms = configuration.duration_ms
	sample.difficulty = current_difficulty
	sample.success = success
	sample.reason = failure_reason
	sample.active_usec = round.settled_elapsed_usec
	sample.input_count = round.input_count
	sample.reaction_usec = round.reaction_usec
	sample.reaction_window_usec = round.reaction_window_usec
	performance.record(sample)
	_previous_category = definition.category
	_phase_timer.start(rules.feedback_ms)
	if success:
		var awarded: bool = scoring.award(id)
		if awarded:
			combo.award()
		session.advance(GameState.Phase.ROUND_SUCCESS)
		if awarded:
			round_scored.emit(scoring.score)
	else:
		combo.reset()
		_continue_after_failure = configuration.mode_id in [&"marathon", &"zen"]
		if configuration.mode_id == &"survival":
			lives = maxi(0, lives - 1)
			_continue_after_failure = lives > 0
		session.advance(GameState.Phase.ROUND_FAILED)


func _game_over() -> void:
	if not session.advance(GameState.Phase.GAME_OVER):
		return
	session_clock.stop()
	finished.emit(scoring.score, reason)


func _on_phase_changed(_phase: GameState.Phase) -> void:
	changed.emit()


func _exit_tree() -> void:
	round.dispose()


func skip_practice() -> void:
	if configuration.mode_id == &"zen" and session.phase in [GameState.Phase.PLAYING, GameState.Phase.ROUND_FAILED]:
		if session.phase == GameState.Phase.ROUND_FAILED:
			_retry_practice = false
			reason = &"PRACTICE_SKIPPED"
			return
		reason = &"PRACTICE_SKIPPED"
		_continue_after_failure = true
		round.dispose()
		_phase_timer.start(0)
		session.advance(GameState.Phase.ROUND_FAILED)


func end_practice() -> void:
	if configuration.mode_id == &"zen" and session.phase in [GameState.Phase.PLAYING, GameState.Phase.COUNTDOWN, GameState.Phase.ROUND_FAILED, GameState.Phase.ROUND_SUCCESS]:
		round.dispose()
		reason = &"PRACTICE_COMPLETE"
		_game_over()


func retry_practice() -> void:
	if configuration.mode_id == &"zen" and session.phase == GameState.Phase.ROUND_FAILED:
		_retry_practice = true
