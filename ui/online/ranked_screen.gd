extends SafeScreen

const CHALLENGE: PackedScene = preload("res://ui/online/ranked_challenge.tscn")
const TARGET: PackedScene = preload("res://ui/online/ranked_target.tscn")
const COUNTDOWN: int = 650
const FEEDBACK: int = 350

var ticket: RankedTicket
var _session: GameSession
var _round: RoundController = RoundController.new()
var _phase: RoundTimer = RoundTimer.new()
var _score: ScoreManager = ScoreManager.new()
var _failure_count: int
var _correct: int
var _incorrect: int
var _timeouts: int
var _started_usec: int
var _pause_started: int
var _pauses: Array[Dictionary] = []
var _rounds: Array[Dictionary] = []
var _definition: MiniGameDefinition
var _title: Label
var _meta: Label
var _timer: ProgressBar
var _arena: AspectRatioContainer
var _host: Control
var _pause_button: Button
var _is_ladder: bool
var _current_duration: int
var _current_challenge: Dictionary = {}
var _abandon_sent: bool
## OS-37 AI Battle: the bot's whole match is fixed from the seed before round 1 and revealed round by round.
var _bot_plan: Dictionary = {}
var _board: GradientCard


func _ready() -> void:
	super()
	if ticket == null:
		SceneRouter.menu()
		return
	_is_ladder = ticket.uses_catalog()
	MonetizationService.set_ranked_session_active(true)
	var title_key: String = "OS20_RANKED_TITLE"
	if ticket.mode == "daily":
		title_key = "OS21_DAILY_TITLE"
	elif ticket.mode == "duel":
		title_key = "OS23_DUELS_TITLE"
	elif ticket.is_ai_battle():
		title_key = "OS37_AI_BATTLE_TITLE"
		_bot_plan = AiBots.simulate(ticket.seed, ticket.difficulty, RankedCatalog.ROUND_COUNT)
		_board = AiBattleUi.scoreboard(self, ticket.difficulty)
		content.add_child(_board)
	_title = label(title_key, DesignTokens.HEADING)
	_meta = label("", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	_current_duration = ticket.round_duration(1)
	_timer = ProgressionWidgets.meter(content, _current_duration, _current_duration)
	if not _is_ladder:
		_pause_button = button("ACTION_PAUSE", _toggle_pause)
	elif _is_ladder:
		button("OS20_LEAVE_MATCH", _leave_match)
	_arena = AspectRatioContainer.new()
	_arena.size_flags_vertical = SIZE_EXPAND_FILL
	content.add_child(_arena)
	_host = Control.new()
	_host.mouse_filter = MOUSE_FILTER_IGNORE
	_arena.add_child(_host)
	_definition = MiniGameDefinition.new()
	_definition.id = &"ranked_challenge"
	_definition.category = &"reflex"
	_definition.scene = CHALLENGE if _is_ladder else TARGET
	_session = GameSession.new(0, RunConfiguration.new(ticket.duration))
	_round.resolved.connect(_resolve)
	AppState.foreground_changed.connect(_foreground)
	_started_usec = Time.get_ticks_usec()
	if ticket.mode in ["ranked", "daily", "duel"]:
		_begin_match()
	else:
		_prepare()


func _exit_tree() -> void:
	MonetizationService.set_ranked_session_active(false)
	_round.dispose()
	# Ambiguous disconnect: request network grace rather than intentional RP penalty.
	if _is_ladder and ticket != null and ticket.begun and not _abandon_sent \
			and _session != null and _session.phase != GameState.Phase.GAME_OVER:
		OnlineService.abandon_ranked(ticket, "network")
		_abandon_sent = true


func _begin_match() -> void:
	_title.text = tr("OS20_MATCH_PREP")
	var ok: bool = await OnlineService.begin_ranked(ticket)
	if not ok:
		_title.text = tr("OS10_REQUEST_FAILED")
		ProgressionWidgets.action(content, "OS19_COMPETITION", SceneRouter.competition, true)
		return
	ticket.begun = true
	_prepare()


func _prepare() -> void:
	_round.dispose()
	_session.advance(GameState.Phase.PREPARING)
	_current_challenge = ticket.challenge_for(_session.round_id) if _is_ladder else {}
	_current_duration = ticket.round_duration(_session.round_id)
	_timer.max_value = _current_duration
	_timer.value = _current_duration
	var context := MiniGameContext.new(_definition, _session.round_id, 1, 0, _current_duration)
	if not _round.prepare(context, _host):
		_complete(false)
		return
	if _is_ladder:
		var challenge_view: RankedChallenge = _round.mini_game as RankedChallenge
		challenge_view.challenge = _current_challenge.duplicate(true)
		challenge_view.queue_redraw()
	else:
		var target: RankedTarget = _round.mini_game as RankedTarget
		target.manifest = ticket.manifest(_session.round_id)
	_pauses = []
	_phase.start(COUNTDOWN)
	_session.advance(GameState.Phase.COUNTDOWN)
	var ready_key: String = "OS20_GET_READY" if _is_ladder else "OS10_RANKED_READY"
	_update_hud(ready_key)
	_update_board(_session.round_id)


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
					_update_hud("OS20_GO" if _is_ladder else "OS10_RANKED_GO")
		GameState.Phase.PLAYING:
			_round.poll()
			_timer.value = _round.timer.remaining_ms()
		GameState.Phase.ROUND_SUCCESS, GameState.Phase.ROUND_FAILED:
			if _phase.expired():
				_prepare()


func _input(event: InputEvent) -> void:
	if _session != null and _session.phase == GameState.Phase.PLAYING and AppState.foreground:
		if TouchTarget.press(_host, event).is_finite() or event is InputEventScreenTouch \
				or event is InputEventMouseButton:
			_round.submit_input(event)


func _resolve(id: int, success: bool, _reason: StringName) -> void:
	if _session.phase != GameState.Phase.PLAYING or id != _session.round_id:
		return
	var microgame_id: String = "tap_target"
	var digest: String = ""
	var input: Array[Dictionary] = []
	if _is_ladder:
		var view := _round.mini_game as RankedChallenge
		microgame_id = str(_current_challenge.get("microgame_id", "tap_target"))
		digest = str(_current_challenge.get("challenge_digest", ""))
		input = view.evidence
	else:
		var target := _round.mini_game as RankedTarget
		digest = str(target.manifest["digest"])
		input = target.evidence
	var duration_used: int = _current_duration if input.is_empty() else int(input[0]["at_ms"])
	_rounds.append({"round_id": id, "microgame_id": microgame_id, "challenge_digest": digest,
		"outcome": "success" if success else "failed", "active_elapsed_ms": duration_used,
		"inputs": input.duplicate(true), "pause_intervals": _pauses.duplicate(true)})
	if success:
		_score.award(id)
		_correct += 1
		_session.advance(GameState.Phase.ROUND_SUCCESS)
		_title.text = tr("OS20_CORRECT")
	else:
		_failure_count += 1
		if input.is_empty():
			_timeouts += 1
		else:
			_incorrect += 1
		_session.advance(GameState.Phase.ROUND_FAILED)
		_title.text = tr("OS20_INCORRECT")
	_update_board(id)
	var finished: bool = id == 10 if ticket.uses_fixed_round_count() else _failure_count >= (3 if ticket.mode == "survival" else 1)
	if finished or id >= RankedTicket.MAX_ROUNDS:
		_complete(finished)
	else:
		_phase.start(FEEDBACK)
		_update_hud("")


func _complete(eligible: bool) -> void:
	_round.dispose()
	if _session.phase == GameState.Phase.PAUSED:
		_session.advance(_session.suspended)
	_session.advance(GameState.Phase.GAME_OVER)
	if _pause_button != null:
		_pause_button.hide()
	_arena.hide()
	_timer.hide()
	if not eligible:
		_title.text = tr("OS10_TICKET_INVALID")
		ProgressionWidgets.action(content, "OS19_COMPETITION", SceneRouter.competition, true)
		return
	if ticket.is_ai_battle():
		SceneRouter.ai_battle_result(ai_result())
		return
	@warning_ignore("integer_division")
	var duration: int = (Time.get_ticks_usec() - _started_usec) / 1000
	var queued: bool = OnlineService.queue_ranked(ticket, _rounds, _score.score, duration)
	if not queued:
		_title.text = tr("OS10_REQUEST_FAILED")
		ProgressionWidgets.action(content, "OS19_RETRY", OnlineService.retry_ranked, true)
		return
	_title.text = tr("OS20_SUBMITTING")
	_meta.text = tr("OS20_ROUND_META") % [_correct, _incorrect, _timeouts]
	_submission_status()
	if not OnlineService.changed.is_connected(_submission_status):
		OnlineService.changed.connect(_submission_status)
	ProgressionWidgets.action(content, "OS10_REFRESH", OnlineService.retry_ranked)


var _receipt_label: Label
var _result_opened: bool


func _submission_status() -> void:
	var status: String = OnlineService.ranked_status(ticket.id)
	if _receipt_label == null:
		_receipt_label = label("", DesignTokens.BODY)
	_receipt_label.text = "OS20_SUBMISSION_%s" % status
	if _result_opened or status not in ["ACCEPTED", "REJECTED", "REVIEW_REQUIRED", "ABANDONED"]:
		return
	_result_opened = true
	if OnlineService.changed.is_connected(_submission_status):
		OnlineService.changed.disconnect(_submission_status)
	var receipt: Dictionary = OnlineService.ranked_receipt(ticket.id)
	if receipt.is_empty():
		receipt = {"status": status, "score": _score.score}
	if ticket.mode == "daily":
		SceneRouter.daily_result(receipt)
	elif ticket.mode == "duel":
		var duel_id: String = ticket.challenge_id
		if duel_id.is_empty():
			SceneRouter.duels_dashboard()
		else:
			SceneRouter.duel_result(duel_id)
	else:
		SceneRouter.ranked_result(receipt)


func _leave_match() -> void:
	if _abandon_sent or ticket == null:
		return
	_abandon_sent = true
	if ticket.is_ai_battle():
		# Leaving a bot match counts nothing; the server session (if any) is cancelled.
		_round.dispose()
		_session.advance(GameState.Phase.GAME_OVER)
		if not ticket.session_id.is_empty():
			OnlineService.call_api("/matchmaking/sessions/%s/leave" % ticket.session_id, HTTPClient.METHOD_POST, {})
		SceneRouter.ai_battle()
		return
	_round.dispose()
	_session.advance(GameState.Phase.GAME_OVER)
	await OnlineService.abandon_ranked(ticket, "player_exit" if ticket.begun else "player_exit")
	_title.text = tr("OS20_MATCH_ABANDONED")
	ProgressionWidgets.action(content, "OS19_COMPETITION", SceneRouter.competition, true)


func _update_hud(title_key: String) -> void:
	if not title_key.is_empty():
		_title.text = tr(title_key) % _score.score if title_key.begins_with("OS10_") else tr(title_key)
	if _is_ladder and not _current_challenge.is_empty():
		_meta.text = tr(str(_current_challenge.get("prompt_key", "OS20_RANKED_TITLE")))
		_meta.text += " · " + tr("OS20_ROUND_PROGRESS") % [_session.round_id, 10]
	else:
		_meta.text = tr("OS20_ROUND_PROGRESS") % [_session.round_id, 10 if ticket.uses_fixed_round_count() else maxi(1, _session.round_id)]
	_meta.text += " · " + tr("OS20_ROUND_META") % [_correct, _incorrect, _timeouts]


func _foreground(active: bool) -> void:
	if not active and _session.phase in [GameState.Phase.PLAYING, GameState.Phase.COUNTDOWN,
			GameState.Phase.ROUND_SUCCESS, GameState.Phase.ROUND_FAILED]:
		if _is_ladder:
			_auto_suspend()
		else:
			_toggle_pause()
	elif active and _is_ladder and _session.phase == GameState.Phase.PAUSED:
		_toggle_pause()


func _auto_suspend() -> void:
	if _session.phase == GameState.Phase.PAUSED:
		return
	if _session.phase == GameState.Phase.PLAYING:
		@warning_ignore("integer_division")
		_pause_started = (Time.get_ticks_usec() - _started_usec) / 1000
		_round.pause()
	else:
		_phase.pause()
	_session.advance(GameState.Phase.PAUSED)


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
		if _pause_button != null:
			_pause_button.text = "ACTION_PAUSE"
		return
	if _session.phase == GameState.Phase.PLAYING:
		@warning_ignore("integer_division")
		_pause_started = (Time.get_ticks_usec() - _started_usec) / 1000
		_round.pause()
	else:
		_phase.pause()
	_session.advance(GameState.Phase.PAUSED)
	if _pause_button != null:
		_pause_button.text = "ACTION_RESUME"


## Bot score shown only up to the round just resolved; the plan never changes after round 1.
func _update_board(round_id: int) -> void:
	if _board == null:
		return
	var bot_score: int = 0
	for row: Dictionary in _bot_plan.get("rounds", []):
		if int(row["round_id"]) < round_id or (int(row["round_id"]) == round_id \
				and _session.phase in [GameState.Phase.ROUND_SUCCESS, GameState.Phase.ROUND_FAILED]):
			bot_score += 1 if bool(row["success"]) else 0
	AiBattleUi.set_scores(_board, _score.score, bot_score, round_id, RankedCatalog.ROUND_COUNT)


## Player summary with the same fields and tie rules as a duel, plus the bot's precomputed summary.
func ai_result() -> Dictionary:
	var reaction_sum: int = 0
	var reaction_count: int = 0
	for row: Dictionary in _rounds:
		if row["outcome"] == "success" and not (row["inputs"] as Array).is_empty():
			reaction_sum += int(row["active_elapsed_ms"])
			reaction_count += 1
	var player: Dictionary = {"score": _score.score, "correct": _correct, "incorrect": _incorrect,
		"timeouts": _timeouts, "average_reaction_ms": roundi(float(reaction_sum) / reaction_count) if reaction_count > 0 else -1}
	var bot: Dictionary = _bot_plan.duplicate(true)
	bot.erase("rounds")
	return {"battle_id": ticket.id, "session_id": ticket.session_id, "seed": ticket.seed,
		"difficulty": ticket.difficulty, "player": player, "bot": bot, "outcome": AiBots.outcome(player, bot),
		"rounds": RankedCatalog.ROUND_COUNT}
