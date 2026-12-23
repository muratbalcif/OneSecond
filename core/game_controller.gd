class_name GameController
extends Node

signal changed
signal progression_event(event: ProgressionEvent)
signal round_scored(score: int)
signal round_began(game_id: StringName, difficulty: int)
signal round_observed(sample: RoundPerformance)
signal finished(score: int, reason: StringName)

var progression_clock: ProgressionClock = ProgressionClock.new()
var _run_id: String
var _settled_rounds: int
var _daily_rounds: Array[DailyChallenge.RoundSpec] = []
var _active_round_ms: int
var session: GameSession
var scoring: ScoreManager = ScoreManager.new()
var round: RoundController = RoundController.new()
var rules: GameRules
var reason: StringName = &""
var performance: PerformanceAnalyzer = PerformanceAnalyzer.new()
var combo: ComboTracker = ComboTracker.new()
var current_difficulty: int = 1
var lives: int
var session_clock: SessionClock = SessionClock.new()
var _session_admitted_input: bool
var _mode: GameModeDefinition
var _policy: ModePolicy
var _minimum_active_ms: int
var _practice_level: int
var _session_started: bool = false
var _practice_definition: MiniGameDefinition
var _practice_seed: int
var _retry_practice: bool = false
var _continue_after_failure: bool = false
var _run_completion_emitted: bool = false
## Rewarded extra life: asked once when a miss would end the run; returning true holds the run in ROUND_FAILED
## until revive() or decline_revive(). Only the local gameplay scene sets it.
var revive_offer: Callable
var revives_used: int
var _awaiting_revive: bool
var _streak_before_miss: int
var configuration: RunConfigurationSnapshot:
	get: return session.configuration
	set(_value): pass

const CasualLiveOps = preload("res://core/modes/casual_live_ops.gd")
const GENERATION_ATTEMPTS: int = 3
## Extra tries for a question not seen lately; games with few variants then repeat rather than stall.
const FRESH_ATTEMPTS: int = 4
## OS46 exposure memory and profile preference, set before begin(). Local rounds only; Daily has a fixed sequence.
var exposure: RotationHistory = RotationHistory.new()
var preferred_games: Array[StringName] = []
## What the last selection did, for telemetry: relaxed rule, diversity score and rejected questions.
var selection: Dictionary = {}
var _rejected: int
var _foreground: bool = true
var _adaptive: AdaptiveDifficultyController = AdaptiveDifficultyController.new()
var _previous_category: StringName
var _host: Control
var _selector: MiniGameSelector
var _live_games: Dictionary = {}
var _phase_timer: RoundTimer = RoundTimer.new()


func begin(config: GameRules, host: Control, run_seed: int, allow_multitouch: bool = false,
		run_configuration: RunConfiguration = null, resume: ResultSession = null, live_games: Dictionary = {}) -> void:
	_run_id = Crypto.new().generate_random_bytes(16).hex_encode()
	rules = config
	_host = host
	var settings: RunConfiguration = run_configuration if run_configuration != null else RunConfiguration.new(1000, allow_multitouch)
	session = GameSession.new(run_seed, settings)
	_mode = GameModeRegistry.by_id(configuration.mode_id)
	session.phase_changed.connect(_on_phase_changed)
	round.resolved.connect(_on_resolved)
	var summary: RunPerformance = performance.summary()
	summary.mode_id = configuration.mode_id
	summary.selected_category = configuration.selected_category
	summary.duration_ms = configuration.duration_ms
	if settings.validated(rules.registry) == null:
		session.advance(GameState.Phase.PREPARING)
		reason = &"ROUND_UNAVAILABLE"
		_game_over()
		return
	_live_games = CasualLiveOps.for_run(rules.registry, configuration, live_games if resume == null else resume.live_games)
	if not configuration.practice_game.is_empty():
		# Repeating one chosen game must not count as exposure.
		exposure = RotationHistory.new()
	_selector = MiniGameSelector.new(configuration.seed, CasualLiveOps.weights(_live_games), exposure)
	_selector.preferred = preferred_games
	_policy = ModePolicy.new(_mode)
	round.untimed = _mode.untimed
	lives = configuration.initial_lives
	if configuration.daily_challenge != null:
		_daily_rounds = configuration.daily_challenge.generate(rules.registry)
	if resume != null:
		apply_resume(resume)
	_prepare_round()


func _advance_round() -> void:
	if configuration.daily_challenge != null and _settled_rounds == DailyChallenge.ROUND_COUNT:
		reason = &"DAILY_CHALLENGE_COMPLETE"
		_game_over()
		return
	_prepare_round()


func _prepare_round() -> void:
	session.advance(GameState.Phase.PREPARING)
	round.dispose()
	selection = {}
	_rejected = 0
	if configuration.daily_challenge != null:
		current_difficulty = DailyChallenge.DIFFICULTY
		var spec: DailyChallenge.RoundSpec = _daily_rounds[session.round_id - 1]
		if not _mount_round(spec.definition, spec.seed, null):
			reason = &"ROUND_UNAVAILABLE"
			_game_over()
		return
	if rules.registry != null and rules.registry.is_valid() and rules.difficulty != null:
		if round.untimed and _retry_practice and _practice_definition != null:
			_retry_practice = false
			current_difficulty = _practice_level
			if _mount_round(_practice_definition, _practice_seed, null):
				return
		var profile: PlayerSkillProfile
		var baseline: int = _policy.difficulty(rules.difficulty.level_for(scoring.score), configuration.practice_difficulty)
		if configuration.personalized and configuration.practice_difficulty == 0:
			profile = performance.profile(configuration.duration_ms)
			var adjusted: int = _adaptive.evaluate(baseline, profile, _previous_category)
			current_difficulty = clampi(adjusted, current_difficulty - 1, current_difficulty + 1)
		else:
			current_difficulty = baseline

		var pool: Array[MiniGameDefinition] = _eligible_for_round()
		if pool.is_empty() and (round.untimed or _mode.category_required):
			for level: int in range(current_difficulty + 1, 11):
				pool = ModePolicy.eligible_for(rules.registry, configuration, level)
				if not pool.is_empty():
					current_difficulty = level
					break
		var definition: MiniGameDefinition = _selector.pick_candidates(pool, profile)
		if definition != null and _prepare_candidate(definition, pool):
			exposure.remember_fingerprint(round.fingerprint)
			selection = {"fingerprint": round.fingerprint, "relaxed": _selector.relaxed,
				"diversity": _selector.diversity_score, "rejected": _rejected}
			return
	round.dispose()
	reason = &"SESSION_COMPLETE" if _session_started else &"ROUND_UNAVAILABLE"
	_game_over()


func _eligible_for_round() -> Array[MiniGameDefinition]:
	var local: Array[MiniGameDefinition] = ModePolicy.eligible_for(rules.registry, configuration, current_difficulty)
	if _live_games.is_empty():
		return local
	var pool: Array[MiniGameDefinition] = CasualLiveOps.filtered(local, configuration, current_difficulty, _live_games)
	if not pool.is_empty():
		return pool
	# A publication can leave the current tier empty on this device. Keep using eligible games from the
	# frozen publication and prefer the easier tier if both are equally far from the requested tier.
	var target: int = current_difficulty
	for distance: int in range(1, 10):
		for level: int in [target - distance, target + distance]:
			if level < 1 or level > 10:
				continue
			pool = CasualLiveOps.filtered(ModePolicy.eligible_for(rules.registry, configuration, level),
				configuration, level, _live_games)
			if not pool.is_empty():
				current_difficulty = level
				return pool
	return local


func live_games_snapshot() -> Dictionary:
	return _live_games.duplicate(true)


func round_instruction(key: String) -> String:
	if not is_instance_valid(round.mini_game):
		return ""
	var rule: Dictionary = _live_games.get(String(round.mini_game.context.definition.id), {})
	return str(rule.get(key, ""))


func _prepare_candidate(definition: MiniGameDefinition, eligible: Array[MiniGameDefinition]) -> bool:
	var seed_value: int = _selector.next_seed()
	var modifier: ChallengeModifierDefinition
	if not round.untimed:
		modifier = ChallengeModifierRegistry.pick(definition, current_difficulty, configuration.duration_ms, seed_value)
	var rejected_before: int = _rejected
	for attempt: int in range(FRESH_ATTEMPTS + 1):
		var derived_seed: int = seed_value + attempt * 104729
		if _mount_round(definition, derived_seed, modifier, attempt < FRESH_ATTEMPTS):
			return true
		if _rejected - rejected_before == GENERATION_ATTEMPTS:
			break

	if OS.is_debug_build() and not _session_started:
		push_warning("Challenge rejected after bounded retries: %s" % definition.id)
	if modifier != null and _mount_round(definition, seed_value, null):
		return true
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


func _mount_round(definition: MiniGameDefinition, seed_value: int, modifier: ChallengeModifierDefinition,
		fresh_only: bool = false) -> bool:
	var preview_ms: int = maxi(rules.countdown_ms, definition.minimum_preview_ms)
	if modifier != null:
		preview_ms = maxi(preview_ms, modifier.minimum_preview_ms)
	_minimum_active_ms = ModePolicy.minimum_active_ms(definition, configuration.duration_ms, modifier != null)
	if _session_started and session_clock.remaining_usec() < (preview_ms + _minimum_active_ms) * 1000:
		return false
	var context := MiniGameContext.new(definition, session.round_id, current_difficulty, seed_value,
		# Untimed play has no limit to fit in; the length only paces motion and previews.
		maxi(configuration.duration_ms, definition.minimum_duration_at(current_difficulty)) if round.untimed \
			else configuration.duration_ms, modifier)
	if not round.prepare(context, _host):
		_rejected += 1
		round.dispose()
		return false
	if fresh_only and round.fingerprint in exposure.fingerprints:
		round.dispose()
		return false
	if _session_started and session_clock.remaining_usec() < (preview_ms + _minimum_active_ms) * 1000:
		round.dispose()
		return false
	if round.untimed:
		_practice_definition = definition
		_practice_seed = seed_value
		_practice_level = current_difficulty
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
						session_clock.start(configuration.session_duration_ms)
						_session_started = true
					if _session_started and session_clock.remaining_usec() < _minimum_active_ms * 1000:
						_end_marathon()
						return
					round_began.emit(round.mini_game.context.definition.id, current_difficulty)
					round.start()
					session.advance(GameState.Phase.PLAYING)
			elif not _foreground:
				pause_round()
		GameState.Phase.PLAYING:
			round.poll()
		GameState.Phase.ROUND_SUCCESS:
			if _phase_timer.expired() and _foreground:
				_advance_round()
		GameState.Phase.ROUND_FAILED:
			if _phase_timer.expired() and _foreground:
				if configuration.mode_id == &"zen" and reason != &"PRACTICE_SKIPPED" and not _retry_practice:
					return
				if _continue_after_failure:
					_advance_round()
				elif _awaiting_revive:
					return
				elif revive_offer.is_valid() and bool(revive_offer.call()):
					_awaiting_revive = true
				else:
					_game_over()


func awaiting_revive() -> bool:
	return _awaiting_revive


## One life for the held run: score, combo, level and mode clock stay as they were before the miss; next question.
func revive() -> bool:
	if not _awaiting_revive:
		return false
	_awaiting_revive = false
	revives_used += 1
	combo.restore(_streak_before_miss)
	performance.summary().successful_streak = _streak_before_miss
	if _mode.failure == GameModeDefinition.Failure.DEDUCT_LIFE:
		lives = 1
	reason = &""
	_advance_round()
	return true


func decline_revive() -> void:
	if _awaiting_revive:
		_awaiting_revive = false
		_game_over()


func _end_marathon() -> void:
	if session.phase == GameState.Phase.GAME_OVER:
		return
	round.dispose()
	reason = &"SESSION_COMPLETE"
	_game_over()


func set_foreground(active: bool) -> void:
	_foreground = active
	if not active and session != null:
		pause_round()


func submit_input(input: InputEvent) -> void:
	if _session_started and session_clock.expired():
		_end_marathon()
		return
	if session.phase == GameState.Phase.PLAYING and _foreground:
		_session_admitted_input = _session_started
		round.submit_input(input)
		_session_admitted_input = false


func pause_round() -> void:
	if _awaiting_revive:
		return # Already held; the ad itself sends the app to the background.
	if _session_started and session_clock.expired():
		_end_marathon()
		return
	match session.phase:
		GameState.Phase.PLAYING:
			round.poll()
			if session.phase != GameState.Phase.PLAYING:
				if session.phase in [GameState.Phase.ROUND_SUCCESS, GameState.Phase.ROUND_FAILED]:
					pause_round()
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
	if _session_started and session_clock.expired() and not (_session_admitted_input and round.settled_by_input):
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
	round_observed.emit(sample)
	_settled_rounds += 1
	_active_round_ms += floori(float(sample.active_usec) / 1000.0)
	var summary: RunPerformance = performance.summary()
	summary.session_active_ms += floori(float(sample.active_usec) / 1000.0)
	if sample.category not in summary.practiced_categories:
		summary.practiced_categories.append(sample.category)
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
		_streak_before_miss = combo.streak
		combo.reset()
		summary.failed_rounds += 1
		if _mode.failure == GameModeDefinition.Failure.DEDUCT_LIFE:
			lives = maxi(0, lives - 1)
			summary.lives_consumed = configuration.initial_lives - lives
		_continue_after_failure = configuration.daily_challenge != null or _policy.after_failure(lives) != ModePolicy.Outcome.END_RUN
		session.advance(GameState.Phase.ROUND_FAILED)
	var kind: ProgressionEvent.Kind = ProgressionEvent.Kind.ROUND_SUCCEEDED if success else ProgressionEvent.Kind.ROUND_FAILED
	var event: ProgressionEvent = _new_progression_event(kind, "round:%s:%d" % [_run_id, id])
	event.category_id = sample.category
	event.microgame_id = sample.id
	event.active_playtime_ms = floori(float(sample.active_usec) / 1000.0)
	progression_event.emit(event)


func _new_progression_event(kind: ProgressionEvent.Kind, event_id: String) -> ProgressionEvent:
	var event := ProgressionEvent.new()
	event.kind = kind
	event.event_id = event_id
	event.run_id = _run_id
	event.round_id = session.round_id
	event.mode_id = configuration.mode_id
	event.duration_ms = configuration.duration_ms
	event.category_id = configuration.selected_category
	event.difficulty = current_difficulty
	event.score = scoring.score
	event.ruleset_version = configuration.ruleset_version
	event.personalized = configuration.personalized
	event.timestamp = progression_clock.now()
	event.streak = combo.streak
	event.rounds = _settled_rounds
	if configuration.daily_challenge != null:
		event.challenge_id = configuration.daily_challenge.id
		event.ruleset_version = DailyChallenge.RULESET_VERSION
	return event


func run_id() -> String:
	return _run_id


func settled_round_count() -> int:
	return _settled_rounds


func active_play_ms() -> int:
	return _active_round_ms


func apply_resume(session: ResultSession) -> void:
	if session == null or session.session_id.is_empty():
		return
	_run_id = session.session_id
	scoring.score = session.raw_score
	current_difficulty = maxi(1, session.difficulty)
	lives = session.lives
	_settled_rounds = session.settled_rounds
	_active_round_ms = session.active_round_ms
	_run_completion_emitted = session.run_completed_emitted
	performance.restore_profiles(session.performance_export)
	_restore_summary(session.summary_snapshot)
	var summary: RunPerformance = performance.summary()
	summary.mode_id = configuration.mode_id
	summary.selected_category = configuration.selected_category
	summary.duration_ms = configuration.duration_ms
	summary.session_active_ms = session.session_active_ms
	# Keep the broken streak from the failed round; do not fabricate continuity.


func emit_run_completed_if_needed() -> void:
	if _run_completion_emitted or reason == &"ROUND_UNAVAILABLE" or _settled_rounds <= 0:
		return
	_run_completion_emitted = true
	var kind: ProgressionEvent.Kind = ProgressionEvent.Kind.RUN_COMPLETED
	if configuration.daily_challenge != null:
		kind = ProgressionEvent.Kind.DAILY_CHALLENGE_COMPLETED
	var event: ProgressionEvent = _new_progression_event(kind, "run:%s:completion" % _run_id)
	event.active_playtime_ms = _active_round_ms
	progression_event.emit(event)


func _restore_summary(data: Dictionary) -> void:
	if data.is_empty():
		return
	var summary: RunPerformance = performance.summary()
	summary.highest_difficulty = int(data.get("highest_difficulty", summary.highest_difficulty))
	summary.longest_streak = int(data.get("longest_streak", summary.longest_streak))
	summary.average_reaction_ms = int(data.get("average_reaction_ms", summary.average_reaction_ms))
	summary.timeout_count = int(data.get("timeout_count", summary.timeout_count))
	summary.incorrect_input_count = int(data.get("incorrect_input_count", summary.incorrect_input_count))
	summary.round_count = int(data.get("round_count", summary.round_count))
	summary.successful_rounds = int(data.get("successful_rounds", summary.successful_rounds))
	summary.failed_rounds = int(data.get("failed_rounds", summary.failed_rounds))
	summary.lives_consumed = int(data.get("lives_consumed", summary.lives_consumed))
	summary.successful_streak = 0


func _game_over() -> void:
	if not session.advance(GameState.Phase.GAME_OVER):
		return
	var summary: RunPerformance = performance.summary()
	if _session_started:
		summary.session_active_ms = mini(configuration.session_duration_ms,
			floori(float(session_clock.elapsed_usec()) / 1000.0))
	summary.end_reason = reason
	_session_started = false
	session_clock.stop()
	finished.emit(scoring.score, reason)


func summary_snapshot() -> Dictionary:
	var summary: RunPerformance = performance.summary()
	return {
		"highest_difficulty": summary.highest_difficulty,
		"longest_streak": summary.longest_streak,
		"average_reaction_ms": summary.average_reaction_ms,
		"timeout_count": summary.timeout_count,
		"incorrect_input_count": summary.incorrect_input_count,
		"round_count": summary.round_count,
		"successful_rounds": summary.successful_rounds,
		"failed_rounds": summary.failed_rounds,
		"lives_consumed": summary.lives_consumed,
	}


func _on_phase_changed(_phase: GameState.Phase) -> void:
	changed.emit()


func _exit_tree() -> void:
	round.dispose()


func skip_practice() -> void:
	if configuration.mode_id == &"zen" and session.phase in [GameState.Phase.PLAYING, GameState.Phase.ROUND_FAILED]:
		if session.phase == GameState.Phase.ROUND_FAILED:
			_retry_practice = false
			reason = &"PRACTICE_SKIPPED"
			_phase_timer.start(0)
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
		_phase_timer.start(0)
