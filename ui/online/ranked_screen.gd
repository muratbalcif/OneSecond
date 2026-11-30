extends SafeScreen

const TARGET: PackedScene = preload("res://ui/online/ranked_target.tscn")
const COUNTDOWN: int = 650
const FEEDBACK: int = 350

var ticket: RankedTicket
var _session: GameSession
var _round: RoundController = RoundController.new()
var _phase: RoundTimer = RoundTimer.new()
var _score: ScoreManager = ScoreManager.new()
var _failure_count: int
var _started_usec: int
var _pause_started: int
var _pauses: Array[Dictionary] = []
var _rounds: Array[Dictionary] = []
var _definition: MiniGameDefinition
var _title: Label
var _timer: ProgressBar
var _arena: AspectRatioContainer
var _host: Control
var _pause_button: Button


func _ready() -> void:
	super()
	if ticket == null:
		SceneRouter.menu()
		return
	_title = label("OS10_RANKED", DesignTokens.HEADING)
	_timer = ProgressionWidgets.meter(content, ticket.duration, ticket.duration)
	_pause_button = button("ACTION_PAUSE", _toggle_pause)
	_arena = AspectRatioContainer.new()
	_arena.size_flags_vertical = SIZE_EXPAND_FILL
	content.add_child(_arena)
	_host = Control.new()
	_host.mouse_filter = MOUSE_FILTER_IGNORE
	_arena.add_child(_host)
	button("ACTION_MENU", SceneRouter.menu)
	_definition = MiniGameDefinition.new()
	_definition.id = &"tap_target"
	_definition.category = &"reflex"
	_definition.scene = TARGET
	_session = GameSession.new(0, RunConfiguration.new(ticket.duration))
	_round.resolved.connect(_resolve)
	AppState.foreground_changed.connect(_foreground)
	_started_usec = Time.get_ticks_usec()
	_prepare()


func _prepare() -> void:
	_round.dispose()
	_session.advance(GameState.Phase.PREPARING)
	var context := MiniGameContext.new(_definition, _session.round_id, 1, 0, ticket.duration)
	if not _round.prepare(context, _host):
		_complete(false)
		return
	var target: RankedTarget = _round.mini_game as RankedTarget
	target.manifest = ticket.manifest(_session.round_id)
	_pauses = []
	_phase.start(COUNTDOWN)
	_session.advance(GameState.Phase.COUNTDOWN)
	_timer.value = ticket.duration
	_title.text = tr("OS10_RANKED_READY") % _score.score


func _process(_delta: float) -> void:
	if _session == null or _session.phase == GameState.Phase.GAME_OVER or not AppState.foreground:
		return
	if Time.get_ticks_usec() >= ticket.deadline_usec:
		_complete(false)
		return
	match _session.phase:
		GameState.Phase.COUNTDOWN:
			if _phase.expired():
				Input.flush_buffered_events()
				if _session.phase == GameState.Phase.COUNTDOWN:
					_round.start()
					_session.advance(GameState.Phase.PLAYING)
					_title.text = tr("OS10_RANKED_GO") % _score.score
		GameState.Phase.PLAYING:
			_round.poll()
			_timer.value = _round.timer.remaining_ms()
		GameState.Phase.ROUND_SUCCESS, GameState.Phase.ROUND_FAILED:
			if _phase.expired():
				_prepare()


func _input(event: InputEvent) -> void:
	if _session != null and _session.phase == GameState.Phase.PLAYING and AppState.foreground:
		if TouchTarget.press(_host, event).is_finite():
			_round.submit_input(event)


func _resolve(id: int, success: bool, _reason: StringName) -> void:
	if _session.phase != GameState.Phase.PLAYING or id != _session.round_id:
		return
	var target := _round.mini_game as RankedTarget
	var input: Array[Dictionary] = target.evidence
	var duration_used: int = ticket.duration if input.is_empty() else int(input[0]["at_ms"])
	_rounds.append({"round_id": id, "microgame_id": "tap_target", "challenge_digest": target.manifest["digest"],
		"outcome": "success" if success else "failed", "active_elapsed_ms": duration_used,
		"inputs": input.duplicate(true), "pause_intervals": _pauses.duplicate(true)})
	if success:
		_score.award(id)
		_session.advance(GameState.Phase.ROUND_SUCCESS)
	else:
		_failure_count += 1
		_session.advance(GameState.Phase.ROUND_FAILED)
	var finished: bool = id == 10 if ticket.uses_fixed_round_count() else _failure_count >= (3 if ticket.mode == "survival" else 1)
	if finished or id >= RankedTicket.MAX_ROUNDS:
		_complete(finished)
	else:
		_phase.start(FEEDBACK)
		_title.text = tr("OS10_RANKED_READY") % _score.score


func _complete(eligible: bool) -> void:
	_round.dispose()
	if _session.phase == GameState.Phase.PAUSED:
		_session.advance(_session.suspended)
	_session.advance(GameState.Phase.GAME_OVER)
	_pause_button.hide()
	_title.text = tr("OS10_RANKED_SCORE") % _score.score
	_arena.hide()
	if not eligible:
		ProgressionWidgets.text(content, "OS10_TICKET_INVALID")
		return
	@warning_ignore("integer_division")
	var duration: int = (Time.get_ticks_usec() - _started_usec) / 1000
	var queued: bool = OnlineService.queue_ranked(ticket, _rounds, _score.score, duration)
	if not queued:
		ProgressionWidgets.text(content, "OS10_REQUEST_FAILED")
		return
	_submission_status()
	OnlineService.changed.connect(_submission_status)
	ProgressionWidgets.action(content, "OS10_REFRESH", OnlineService.retry_ranked)


var _receipt_label: Label


func _submission_status() -> void:
	var status: String = OnlineService.ranked_status(ticket.id)
	if _receipt_label == null:
		_receipt_label = label("", DesignTokens.BODY)
	_receipt_label.text = "OS10_SUBMISSION_" + status


func _foreground(active: bool) -> void:
	if not active and _session.phase in [GameState.Phase.PLAYING, GameState.Phase.COUNTDOWN,
			GameState.Phase.ROUND_SUCCESS, GameState.Phase.ROUND_FAILED]:
		_toggle_pause()


func _toggle_pause() -> void:
	if _session == null or _session.phase == GameState.Phase.GAME_OVER:
		return
	if _session.phase == GameState.Phase.PAUSED:
		if not AppState.foreground:
			return
		Input.flush_buffered_events()
		var suspended: GameState.Phase = _session.suspended
		_session.advance(suspended)
		if suspended == GameState.Phase.PLAYING:
			@warning_ignore("integer_division")
			var ended: int = (Time.get_ticks_usec() - _started_usec) / 1000
			if ended > _pause_started:
				if _pauses.size() == 16:
					_complete(false)
					return
				_pauses.append({"start_ms": _pause_started, "end_ms": ended})
			_round.resume()
		else:
			_phase.resume()
		_pause_button.text = "ACTION_PAUSE"
		return
	if _session.phase == GameState.Phase.PLAYING:
		@warning_ignore("integer_division")
		_pause_started = (Time.get_ticks_usec() - _started_usec) / 1000
		_round.pause()
	else:
		_phase.pause()
	_session.advance(GameState.Phase.PAUSED)
	_pause_button.text = "ACTION_RESUME"


func _exit_tree() -> void:
	_round.dispose()
