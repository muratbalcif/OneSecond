extends SafeScreen

## Competitive match screen for Ranked, Duels, Daily and AI Battle (catalog modes) plus online single-target runs.
## Catalog rounds are rendered by the same Classic mini-game scenes; this screen only owns the match: opponent,
## scores, round count, timing, evidence and the result.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const TARGET: PackedScene = preload("res://ui/online/ranked_target.tscn")
const COUNTDOWN: int = 650
const FEEDBACK: int = 350
const TECHNICAL_PAUSE: int = 900
## Seeds tried for a seeded game before the round counts as technical; both players walk the same list.
const SEED_ATTEMPTS: int = 12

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
## Catalog id -> Classic definition (one engine for every mode).
var _definitions: Dictionary[String, MiniGameDefinition] = {}
var _title: Label
var _meta: Label
var _status_icon: TextureRect
var _timer: CircularTimer
var _hud: GameplayHUD
var _combo: int
var _input_point: Vector2 = Vector2.INF
var _arena: PanelContainer
var _host: Control
var _dots: HBoxContainer
var _confirm: Control
var _pause_button: Button
var _is_ladder: bool
var _current_duration: int
var _current_challenge: Dictionary = {}
var _abandon_sent: bool
var _prepared_frame: int
var _telemetry_running: bool
var _telemetry_game: String
## Round outcome per round id: success, failed, timeout or void (technical, counts for nobody).
var _outcomes: Dictionary[int, String] = {}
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
	content.add_theme_constant_override("separation", T.px(10))
	_header(title_key)
	if ticket.is_ai_battle():
		_bot_plan = AiBots.simulate(ticket.seed, ticket.difficulty, RankedCatalog.ROUND_COUNT) if ticket.rules.is_empty() \
			else AiBots.simulate(ticket.seed, ticket.difficulty, RankedCatalog.ROUND_COUNT, MatchRules.games(ticket.rules),
				int(ticket.rules["round_duration_ms"]))
		_board = AiBattleUi.scoreboard(self, ticket.difficulty)
		content.add_child(_board)
	_current_duration = ticket.round_duration(1)
	_timer_row()
	_arena = PanelContainer.new()
	_arena.name = "Arena"
	_arena.mouse_filter = MOUSE_FILTER_IGNORE
	_arena.size_flags_vertical = SIZE_EXPAND_FILL
	_set_frame(Color.TRANSPARENT)
	content.add_child(_arena)
	_host = Control.new()
	_host.name = "Host"
	_host.mouse_filter = MOUSE_FILTER_IGNORE
	_arena.add_child(_host)
	if ticket.uses_fixed_round_count():
		_round_dots()
	_meta = T.label(self, "", T.GAME_TYPE["secondary"], T.TEXT_SECONDARY)
	_meta.name = "Meta"
	_meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_meta.hide()
	content.add_child(_meta)
	_definition = MiniGameDefinition.new()
	_definition.id = &"ranked_target"
	_definition.category = &"reflex"
	_definition.scene = TARGET
	for definition: MiniGameDefinition in (load("res://data/game_rules.tres") as GameRules).registry.definitions:
		if RankedCatalog.COMPATIBILITY.has(str(definition.id)) or RankedCatalog.seeded(str(definition.id)):
			_definitions[str(definition.id)] = definition
	_session = GameSession.new(0, RunConfiguration.new(ticket.duration))
	_round.resolved.connect(_resolve)
	AppState.foreground_changed.connect(_foreground)
	_started_usec = Time.get_ticks_usec()
	if ticket.mode in ["ranked", "daily", "duel"]:
		_begin_match()
	else:
		_prepare()


## Compact header: small exit icon, mode title, pause icon (or a balancing spacer where pausing is not allowed).
func _header(title_key: String) -> void:
	var row := HBoxContainer.new()
	row.name = "GameHeader"
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(6))
	content.add_child(row)
	row.add_child(ProfileView.circle_button("ExitButton", ArcadeIcons.texture(&"close"), "OS20_LEAVE_MATCH",
		_ask_leave, 16, Color("#141933", 0.9), T.BORDER))
	var title := T.label(self, title_key, 20.0, T.TEXT, 1.0)
	title.name = "ModeTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(title)
	if not _is_ladder:
		_pause_button = ProfileView.circle_button("PauseButton", ArcadeIcons.texture(&"pause"), "ACTION_PAUSE",
			_toggle_pause, 16, Color("#141933", 0.9), T.BORDER)
		row.add_child(_pause_button)
	else:
		var spacer := Control.new()
		spacer.custom_minimum_size.x = T.px(T.TOUCH_MIN)
		spacer.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_child(spacer)


func refresh_cosmetic_background() -> void:
	if is_instance_valid(_background):
		_background.set_palette(GameplayHUD.background())


func _timer_row() -> void:
	_hud = GameplayHUD.new()
	content.add_child(_hud)
	_hud.mount_score(self)
	_hud.mount_timer()
	var row := HBoxContainer.new()
	_hud.add_child(row)
	row.name = "TimerRow"
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(6))
	_status_icon = TextureRect.new()
	_status_icon.texture = ArcadeIcons.texture(&"check")
	_status_icon.custom_minimum_size = Vector2.ONE * T.px(20)
	_status_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_status_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_status_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status_icon.modulate = T.GAME_CORRECT
	_status_icon.mouse_filter = MOUSE_FILTER_IGNORE
	_status_icon.name = "StatusIcon"
	_status_icon.hide()
	row.add_child(_status_icon)
	_title = T.label(self, "", T.GAME_TYPE["timer"], T.TEXT, 0.8)
	_title.name = "Status"
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_title)
	_timer = _hud.timer
	_timer.display(_current_duration, _current_duration, GameState.Phase.COUNTDOWN)

func _round_dots() -> void:
	_dots = HBoxContainer.new()
	_dots.name = "RoundDots"
	_dots.mouse_filter = MOUSE_FILTER_IGNORE
	_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	_dots.add_theme_constant_override("separation", T.px(6))
	content.add_child(_dots)
	for index: int in range(RankedCatalog.ROUND_COUNT):
		var dot := Panel.new()
		dot.name = "Dot%d" % (index + 1)
		dot.mouse_filter = MOUSE_FILTER_IGNORE
		dot.custom_minimum_size = Vector2.ONE * T.px(12)
		_dots.add_child(dot)
	_paint_dots()


func _paint_dots() -> void:
	if _dots == null:
		return
	var colors: Dictionary[String, Color] = {"success": T.GAME_CORRECT, "failed": T.GAME_INCORRECT,
		"timeout": T.GAME_TIMEOUT, "void": T.TEXT_MUTED}
	for index: int in _dots.get_child_count():
		var round_id: int = index + 1
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(T.px(6))
		style.bg_color = colors.get(_outcomes.get(round_id, ""), T.GAME_ELEVATED)
		if round_id == _session_round() and not _outcomes.has(round_id):
			style.border_color = T.CYAN
			style.set_border_width_all(maxi(2, T.px(1.5)))
		(_dots.get_child(index) as Panel).add_theme_stylebox_override("panel", style)


func _session_round() -> int:
	return _session.round_id if _session != null else 0


func _set_frame(border: Color) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT
	style.border_color = border
	style.set_border_width_all(maxi(2, T.px(2)) if border.a > 0.0 else 0)
	style.set_corner_radius_all(T.px(18))
	style.set_content_margin_all(T.px(8))
	_arena.add_theme_stylebox_override("panel", style)


func _exit_tree() -> void:
	_end_telemetry("abandoned")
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


## Round start order: valid question -> mini-game built and bound -> layout -> renderer drawn ->
## input + timer (in `_process`, never before a frame of the question has been drawn).
func _prepare() -> void:
	_round.dispose()
	_session.advance(GameState.Phase.PREPARING)
	_current_challenge = ticket.challenge_for(_session.round_id) if _is_ladder else {}
	_current_duration = ticket.round_duration(_session.round_id)
	_display_timer(_current_duration, GameState.Phase.COUNTDOWN)
	_hud.animation.cancel()
	_set_frame(Color.TRANSPARENT)
	_status_icon.hide()
	if _is_ladder:
		var shown: Dictionary = RankedCatalog.present(ticket.seed, _current_challenge)
		var problem: String = RankedCatalog.validate(shown)
		var definition: MiniGameDefinition = _definitions.get(str(shown.get("microgame_id", "")))
		if problem.is_empty() and definition == null:
			problem = "unsupported_game"
		if problem.is_empty() and RankedCatalog.seeded(String(definition.id)):
			if not _prepare_seeded(definition):
				problem = "invalid_visual"
		elif problem.is_empty():
			var context := MiniGameContext.new(definition, _session.round_id, 1, 0, _current_duration)
			context.bind_challenge(shown)
			if not _round.prepare(context, _host):
				problem = "invalid_visual"
		if not problem.is_empty():
			_technical_round(problem)
			return
	else:
		var context := MiniGameContext.new(_definition, _session.round_id, 1, 0, _current_duration)
		if not _round.prepare(context, _host):
			_complete(false)
			return
		var target: RankedTarget = _round.mini_game as RankedTarget
		target.manifest = ticket.manifest(_session.round_id)
	_prepared_frame = Engine.get_process_frames()
	_pauses = []
	_phase.start(maxi(COUNTDOWN, _round.mini_game.context.definition.minimum_preview_ms))
	_session.advance(GameState.Phase.COUNTDOWN)
	var ready_key: String = "OS20_GET_READY" if _is_ladder else "OS10_RANKED_READY"
	_update_hud(ready_key)
	_update_board(_session.round_id)
	_paint_dots()


## Full-catalog game: its ordinary scene draws the question from the round's digest, so both players get the same one.
func _prepare_seeded(definition: MiniGameDefinition) -> bool:
	for attempt: int in SEED_ATTEMPTS:
		if _round.prepare(MiniGameContext.new(definition, _session.round_id, MatchRules.level(ticket.rules, definition),
				RankedCatalog.round_seed(_current_challenge, attempt), _current_duration), _host):
			return true
		_round.dispose()
	return false


## What the server grades for a seeded game: the answer code at the moment the round was settled, nothing on a timeout.
func _seeded_evidence(success: bool, reason: StringName) -> Array[Dictionary]:
	if not success and reason == &"ROUND_TIMEOUT":
		return []
	return [{"x": RankedCatalog.answer_code(_current_challenge, success), "y": 0,
		"at_ms": clampi(floori(_round.settled_elapsed_usec / 1000.0), 0, _current_duration - 1)}]


## A question that fails validation is never shown and never scored against the player. AI Battle voids the
## round for both sides; server-graded matches end as a technical error (network grace, no RP loss).
func _technical_round(problem: String) -> void:
	_round.dispose()
	push_warning("Competitive round %d rejected: %s" % [_session.round_id, problem])
	if not ticket.is_ai_battle():
		_complete(false)
		return
	var id: int = _session.round_id
	_outcomes[id] = "void"
	_session.advance(GameState.Phase.COUNTDOWN)
	_session.advance(GameState.Phase.PLAYING)
	_session.advance(GameState.Phase.ROUND_FAILED)
	_title.text = tr("OS38_TECHNICAL_ROUND")
	_title.add_theme_color_override("font_color", T.TEXT_SECONDARY)
	_paint_dots()
	_update_board(id)
	if id >= RankedCatalog.ROUND_COUNT:
		_complete(true)
	else:
		_phase.start(TECHNICAL_PAUSE)


func _process(_delta: float) -> void:
	if _session == null or _session.phase == GameState.Phase.GAME_OVER or not AppState.foreground:
		return
	if Time.get_ticks_usec() >= ticket.deadline_usec:
		_complete(false)
		return
	match _session.phase:
		GameState.Phase.COUNTDOWN:
			if _phase.expired() and _renderer_ready():
				Input.flush_buffered_events()
				if _session.phase == GameState.Phase.COUNTDOWN:
					_begin_telemetry_round()
					_round.start()
					_session.advance(GameState.Phase.PLAYING)
					_update_hud("OS20_GO" if _is_ladder else "OS10_RANKED_GO")
		GameState.Phase.PLAYING:
			_round.poll()
			if _session.phase == GameState.Phase.PLAYING:
				_display_timer(_round.timer.remaining_ms(), _session.phase)
		GameState.Phase.ROUND_SUCCESS, GameState.Phase.ROUND_FAILED:
			if _phase.expired():
				_prepare()


## The question has been laid out and a frame has passed since it was mounted (so it has been drawn).
func _renderer_ready() -> bool:
	var game: BaseMiniGame = _round.mini_game
	return game != null and game.is_visible_in_tree() and game.size.x > 0.0 and game.size.y > 0.0 \
		and Engine.get_process_frames() > _prepared_frame


func _input(event: InputEvent) -> void:
	if _confirm != null and _confirm.visible:
		return
	if _session != null and _session.phase == GameState.Phase.PLAYING and AppState.foreground:
		if TouchTarget.press(_host, event).is_finite() or event is InputEventScreenTouch \
				or event is InputEventMouseButton:
			_input_point = event.position
			_round.submit_input(event)
			_input_point = Vector2.INF
		elif _is_ladder and RankedCatalog.seeded(String(_round.mini_game.context.definition.id)):
			var kind: MiniGameDefinition.InputType = _round.mini_game.context.definition.input_type
			if (kind in [MiniGameDefinition.InputType.DRAG, MiniGameDefinition.InputType.SWIPE] \
					and (event is InputEventScreenDrag or event is InputEventMouseMotion)) \
					or (kind == MiniGameDefinition.InputType.SWIPE and event is InputEventKey):
				_round.submit_input(event)


func _resolve(id: int, success: bool, reason: StringName) -> void:
	if _session.phase != GameState.Phase.PLAYING or id != _session.round_id:
		return
	var microgame_id: String = "tap_target"
	var digest: String = ""
	var input: Array[Dictionary] = []
	if _is_ladder:
		microgame_id = str(_current_challenge.get("microgame_id", "tap_target"))
		digest = str(_current_challenge.get("challenge_digest", ""))
		input = _seeded_evidence(success, reason) if RankedCatalog.seeded(microgame_id) else _round.mini_game.evidence
	else:
		var target := _round.mini_game as RankedTarget
		digest = str(target.manifest["digest"])
		input = target.evidence
	var duration_used: int = _current_duration if input.is_empty() else int(input[0]["at_ms"])
	if not _telemetry_game.is_empty():
		var observed: Dictionary = {"mode":ticket.mode,"game":_telemetry_game,"difficulty":_round.mini_game.context.difficulty,
			"outcome":"success" if success else ("timeout" if input.is_empty() else "failed")}
		var reaction: int = floori(_round.reaction_usec / 1000.0)
		if success and reaction >= 1 and reaction <= 60000:
			observed["reaction_ms"] = reaction
		OnlineService.track_analytics("minigame_outcome", observed)
		_telemetry_game = ""
	_rounds.append({"round_id": id, "microgame_id": microgame_id, "challenge_digest": digest,
		"outcome": "success" if success else "failed", "active_elapsed_ms": duration_used,
		"inputs": input.duplicate(true), "pause_intervals": _pauses.duplicate(true)})
	if success:
		var previous: int = _score.score
		if _score.award(id):
			_combo += 1
			var point: Vector2 = _input_point if _input_point.is_finite() else \
				_host.get_global_transform_with_canvas() * (_host.size * 0.5)
			_hud.animation.award(id, _score.score - previous, point,
				not SettingsService.reduced_motion and SaveService.store.effect_intensity > 0)
		_correct += 1
		_session.advance(GameState.Phase.ROUND_SUCCESS)
		_feedback("success")
	else:
		_combo = 0
		_failure_count += 1
		if input.is_empty():
			_timeouts += 1
		else:
			_incorrect += 1
		_session.advance(GameState.Phase.ROUND_FAILED)
		_feedback("timeout" if input.is_empty() else "failed")
	_hud.display_score(_score.score, _combo)
	_display_timer(maxi(0, _current_duration - ceili(_round.settled_elapsed_usec / 1000.0)), _session.phase)
	_update_board(id)
	var finished: bool = id == 10 if ticket.uses_fixed_round_count() else _failure_count >= (3 if ticket.mode == "survival" else 1)
	if finished or id >= RankedTicket.MAX_ROUNDS:
		_complete(finished)
	else:
		_phase.start(FEEDBACK)
		_update_hud("")


func _begin_telemetry_round() -> void:
	if not _telemetry_running:
		_telemetry_running = true
		OnlineService.track_analytics("game_start", {"mode":ticket.mode})
		if ticket.mode == "daily" and not ticket.practice:
			OnlineService.track_analytics("challenge", {"mode":"daily","stage":"started"})
	_telemetry_game = String(_round.mini_game.context.definition.id) if _is_ladder else "tap_target"
	OnlineService.track_analytics("minigame_selected", {"mode":ticket.mode,"game":_telemetry_game,"difficulty":_round.mini_game.context.difficulty})


func _end_telemetry(outcome: String) -> void:
	if not _telemetry_running:
		return
	_telemetry_running = false
	if not _telemetry_game.is_empty():
		OnlineService.track_analytics("minigame_outcome",
			{"mode":ticket.mode,"game":_telemetry_game,"difficulty":_round.mini_game.context.difficulty,"outcome":"abandoned"})
		_telemetry_game = ""
	OnlineService.track_analytics("game_end", {"mode":ticket.mode,"outcome":outcome})
	if outcome == "completed" and ticket.mode == "daily" and not ticket.practice:
		OnlineService.track_analytics("challenge", {"mode":"daily","stage":"completed"})


## Mint for correct (with check), pink for a wrong answer, amber for a timeout; a short pulse on the arena.
func _feedback(kind: String) -> void:
	_outcomes[_session.round_id] = kind
	var color: Color = {"success": T.GAME_CORRECT, "failed": T.GAME_INCORRECT, "timeout": T.GAME_TIMEOUT}[kind]
	_set_frame(color)
	_title.text = tr({"success": "OS20_CORRECT", "failed": "OS20_INCORRECT", "timeout": "OS38_TIMEOUT"}[kind])
	_title.add_theme_color_override("font_color", color)
	_status_icon.visible = kind == "success"
	_paint_dots()


func _complete(eligible: bool) -> void:
	_end_telemetry("completed" if eligible and ticket.uses_fixed_round_count() else ("failed" if eligible else "abandoned"))
	_round.dispose()
	if _session.phase == GameState.Phase.PAUSED:
		_session.advance(_session.suspended)
	_session.advance(GameState.Phase.GAME_OVER)
	if _pause_button != null:
		_pause_button.hide()
	if _confirm != null:
		_confirm.hide()
	_arena.hide()
	_display_timer(0, GameState.Phase.GAME_OVER)
	_timer.hide()
	_meta.show()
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
	var receipt: Dictionary = OnlineService.ranked_receipt(ticket.id).duplicate(true)
	if receipt.is_empty():
		receipt = {"status": status, "score": _score.score}
	# This device's own round outcomes (the evidence it submitted), for the result timeline.
	var keys: Array = _outcomes.keys()
	keys.sort()
	receipt["round_outcomes"] = keys.map(func(round_id: int) -> String: return _outcomes[round_id])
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


## Android back and the exit icon both ask first; the match is held while the question is open.
func handle_back() -> void:
	_ask_leave()


func _ask_leave() -> void:
	if _session == null or _session.phase == GameState.Phase.GAME_OVER:
		SceneRouter.competition()
		return
	if _confirm == null:
		_confirm = _leave_dialog()
	if _confirm.visible:
		return
	if _session.phase != GameState.Phase.PAUSED:
		if _is_ladder:
			_auto_suspend()
		else:
			_toggle_pause()
	_confirm.show()


func _stay() -> void:
	_confirm.hide()
	if _session.phase == GameState.Phase.PAUSED:
		_toggle_pause()


func _leave_dialog() -> Control:
	var veil := ColorRect.new()
	veil.name = "LeaveConfirm"
	veil.color = Color(T.GAME_BG, 0.82)
	veil.mouse_filter = MOUSE_FILTER_STOP
	veil.visible = false
	add_child(veil)
	veil.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = MOUSE_FILTER_IGNORE
	veil.add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", T.answer_style(T.BORDER, T.GAME_ELEVATED))
	card.custom_minimum_size.x = T.px(320)
	center.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", T.px(12))
	card.add_child(box)
	var heading := T.label(self, "OS38_LEAVE_TITLE", T.GAME_TYPE["question"] - 4.0, T.TEXT, 1.0)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(heading)
	var body := T.label(self, "OS38_LEAVE_AI_BODY" if ticket.is_ai_battle() else "OS38_LEAVE_BODY",
		T.GAME_TYPE["secondary"], T.TEXT_SECONDARY)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(body)
	var stay := Button.new()
	stay.name = "Stay"
	stay.text = "OS38_STAY"
	stay.custom_minimum_size.y = T.px(52)
	stay.add_theme_font_size_override("font_size", T.game_font("instruction"))
	stay.pressed.connect(_stay)
	box.add_child(stay)
	var leave := Button.new()
	leave.name = "Leave"
	leave.text = "OS20_LEAVE_MATCH"
	leave.custom_minimum_size.y = T.px(52)
	leave.add_theme_font_size_override("font_size", T.game_font("instruction"))
	leave.add_theme_color_override("font_color", T.GAME_INCORRECT)
	leave.pressed.connect(_leave_match)
	box.add_child(leave)
	return veil


func _leave_match() -> void:
	if _abandon_sent or ticket == null:
		return
	_abandon_sent = true
	_end_telemetry("abandoned")
	if _confirm != null:
		_confirm.hide()
	if ticket.is_ai_battle():
		# Leaving a bot match counts nothing; the server session (if any) is cancelled.
		_round.dispose()
		_session.advance(GameState.Phase.GAME_OVER)
		if not ticket.session_id.is_empty():
			OnlineService.call_api("/matchmaking/sessions/%s/leave" % ticket.session_id, HTTPClient.METHOD_POST, {})
		SceneRouter.ai_battle()
		return
	_round.dispose()
	if _session.phase == GameState.Phase.PAUSED:
		_session.advance(_session.suspended)
	_session.advance(GameState.Phase.GAME_OVER)
	_arena.hide()
	_display_timer(0, GameState.Phase.GAME_OVER)
	_timer.hide()
	await OnlineService.abandon_ranked(ticket, "player_exit")
	_title.text = tr("OS20_MATCH_ABANDONED")
	ProgressionWidgets.action(content, "OS19_COMPETITION", SceneRouter.competition, true)


func _display_timer(remaining_ms: int, phase: GameState.Phase) -> void:
	_hud.display_time(_session.round_id, _current_duration, remaining_ms, phase)


func _update_hud(title_key: String) -> void:
	if not title_key.is_empty():
		_title.text = tr(title_key) % _score.score if title_key.begins_with("OS10_") else tr(title_key)
		_title.add_theme_color_override("font_color", T.TEXT)
	_meta.text = tr("OS20_ROUND_PROGRESS") % [_session.round_id, 10 if ticket.uses_fixed_round_count() else maxi(1, _session.round_id)]
	_meta.text += " · " + tr("OS20_ROUND_META") % [_correct, _incorrect, _timeouts]


func _foreground(active: bool) -> void:
	if not active and _session.phase in [GameState.Phase.PLAYING, GameState.Phase.COUNTDOWN,
			GameState.Phase.ROUND_SUCCESS, GameState.Phase.ROUND_FAILED]:
		if _is_ladder:
			_auto_suspend()
		else:
			_toggle_pause()
	elif active and _is_ladder and _session.phase == GameState.Phase.PAUSED and (_confirm == null or not _confirm.visible):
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
	_display_timer(_timer.value, GameState.Phase.PAUSED)
	_hud.animation.cancel()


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
			_pause_button.icon = ArcadeIcons.texture(&"pause")
		return
	if _session.phase == GameState.Phase.PLAYING:
		@warning_ignore("integer_division")
		_pause_started = (Time.get_ticks_usec() - _started_usec) / 1000
		_round.pause()
	else:
		_phase.pause()
	_session.advance(GameState.Phase.PAUSED)
	_display_timer(_timer.value, GameState.Phase.PAUSED)
	_hud.animation.cancel()
	if _pause_button != null:
		_pause_button.icon = ArcadeIcons.texture(&"play")


## Bot score shown only up to the round just resolved; the plan never changes after round 1. Void rounds count
## for neither side.
func _update_board(round_id: int) -> void:
	if _board == null:
		return
	var bot_score: int = 0
	for row: Dictionary in _bot_plan.get("rounds", []):
		var id: int = int(row["round_id"])
		if _outcomes.get(id, "") == "void":
			continue
		if id < round_id or (id == round_id \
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
	var voided: int = 0
	for row: Dictionary in _bot_plan.get("rounds", []):
		if _outcomes.get(int(row["round_id"]), "") == "void":
			voided += 1
			if bool(row["success"]):
				bot["score"] = int(bot["score"]) - 1
				bot["correct"] = int(bot["correct"]) - 1
			else:
				bot["incorrect"] = int(bot["incorrect"]) - 1
	bot.erase("rounds")
	return {"battle_id": ticket.id, "session_id": ticket.session_id, "seed": ticket.seed,
		"difficulty": ticket.difficulty, "rules": ticket.rules, "player": player, "bot": bot, "outcome": AiBots.outcome(player, bot),
		"rounds": RankedCatalog.ROUND_COUNT - voided}
