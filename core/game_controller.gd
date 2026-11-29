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
var _foreground: bool = true
var _allow_multitouch: bool = false
var _host: Control
var _selector: MiniGameSelector
var _phase_timer: RoundTimer = RoundTimer.new()


func begin(config: GameRules, host: Control, run_seed: int, allow_multitouch: bool = false) -> void:
	rules = config
	_allow_multitouch = allow_multitouch
	_host = host
	session = GameSession.new(run_seed)
	_selector = MiniGameSelector.new(run_seed)
	session.phase_changed.connect(_on_phase_changed)
	round.resolved.connect(_on_resolved)
	_prepare_round()


func _prepare_round() -> void:
	session.advance(GameState.Phase.PREPARING)
	round.dispose()
	var definition: MiniGameDefinition
	if rules.registry != null and rules.registry.is_valid() and rules.difficulty != null:
		definition = _selector.pick(rules.registry, rules.difficulty.level_for(scoring.score), _allow_multitouch)
	if definition != null:
		var context := MiniGameContext.new(definition, session.round_id,
			rules.difficulty.level_for(scoring.score), _selector.next_seed())
		if round.prepare(context, _host):
			_phase_timer.start(maxi(rules.countdown_ms, definition.minimum_preview_ms))
			session.advance(GameState.Phase.COUNTDOWN)
			return
	round.dispose()
	reason = &"ROUND_UNAVAILABLE"
	_game_over()


func _process(_delta: float) -> void:
	if session == null:
		return
	match session.phase:
		GameState.Phase.COUNTDOWN:
			if _phase_timer.expired() and _foreground:
				# Dispatch queued events while the input gate is still closed.
				Input.flush_buffered_events()
				if session.phase == GameState.Phase.COUNTDOWN and _foreground:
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
				_game_over()


func set_foreground(active: bool) -> void:
	_foreground = active
	if not active and session != null:
		pause_round()


func submit_input(input: InputEvent) -> void:
	if session.phase == GameState.Phase.PLAYING and _foreground:
		round.submit_input(input)


func pause_round() -> void:
	match session.phase:
		GameState.Phase.PLAYING:
			round.poll()
			if session.phase != GameState.Phase.PLAYING:
				return
			round.pause()
		GameState.Phase.COUNTDOWN:
			_phase_timer.pause()
		_:
			return
	session.advance(GameState.Phase.PAUSED)


func resume_round() -> void:
	if session.phase != GameState.Phase.PAUSED or not _foreground:
		return
	Input.flush_buffered_events()
	if session.phase != GameState.Phase.PAUSED or not _foreground:
		return
	var suspended: GameState.Phase = session.suspended
	session.advance(suspended)
	if suspended == GameState.Phase.PLAYING:
		round.resume()
	else:
		_phase_timer.resume()


func _on_resolved(id: int, success: bool, failure_reason: StringName) -> void:
	if session.phase != GameState.Phase.PLAYING or id != session.round_id:
		return
	reason = failure_reason
	_phase_timer.start(rules.feedback_ms)
	if success:
		var awarded: bool = scoring.award(id)
		session.advance(GameState.Phase.ROUND_SUCCESS)
		if awarded:
			round_scored.emit(scoring.score)
	else:
		session.advance(GameState.Phase.ROUND_FAILED)


func _game_over() -> void:
	session.advance(GameState.Phase.GAME_OVER)
	finished.emit(scoring.score, reason)


func _on_phase_changed(_phase: GameState.Phase) -> void:
	changed.emit()


func _exit_tree() -> void:
	round.dispose()
