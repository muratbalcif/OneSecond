extends SafeScreen

## OS-37 Quick Match search. The server owns the queue; this screen only polls it (which doubles as the
## heartbeat) and shows its state. No player counts are shown because none are measured.
## Real match -> verified duel run; AI fallback -> local bot run of the server's seeded session.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const UI = preload("res://ui/competition/ai_battle_ui.gd")
const POLL_SECONDS: float = 1.0

## API seam: defaults to OnlineService.call_api; tests pass a fake with the same signature.
var api: Callable
var store: AiBattleStore
var ticket: Dictionary = {}
var view: StringName = &""
var auto_poll: bool = true
## Navigation seam: tests record the route instead of changing scene.
var navigate: Callable
var _body: VBoxContainer
var _timer: Timer
var _elapsed_label: Label
var _status_label: Label
var _elapsed_base_ms: int
var _elapsed_at_usec: int
var _busy: bool
var _left: bool
var _anim: Tween
## Seconds before the server starts the AI match; the ticket reports the live value.
var fallback_seconds: int = 10


func _ready() -> void:
	super()
	if not api.is_valid():
		api = OnlineService.call_api
	if store == null:
		store = AiBattleStore.new()
	var backdrop := PremiumBackdrop.new(&"arena")
	add_child(backdrop)
	move_child(backdrop, _background.get_index() + 1)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh_cosmetic_background()
	content.add_theme_constant_override("separation", T.px(8))
	CompetitionPremium.header(content, "OS37_QUICK_MATCH", handle_back)
	_body = VBoxContainer.new()
	_body.name = "MatchmakingBody"
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", T.px(12))
	content.add_child(_body)
	_timer = Timer.new()
	_timer.wait_time = POLL_SECONDS
	_timer.timeout.connect(_poll)
	add_child(_timer)
	AppState.foreground_changed.connect(_foreground)
	begin()


func _exit_tree() -> void:
	# Leaving the screen mid-search cancels the ticket instead of leaving a ghost in the queue.
	if not _left and str(ticket.get("state", "")) == "SEARCHING":
		api.call("/matchmaking/tickets/%s/cancel" % str(ticket["id"]), HTTPClient.METHOD_POST, {})


func refresh_cosmetic_background() -> void:
	if is_instance_valid(_background):
		_background.set_palette(Color("#090A11") if SettingsService.high_contrast else UI.BG)


func handle_back() -> void:
	cancel_search()


func _process(_delta: float) -> void:
	if _elapsed_label != null and view == &"searching":
		@warning_ignore("integer_division")
		var ms: int = _elapsed_base_ms + (Time.get_ticks_usec() - _elapsed_at_usec) / 1000
		_elapsed_label.text = elapsed_text(ms)
		if _status_label != null:
			_status_label.text = tr("OS37_SEARCH_NEAR") if ms < 5000 else tr("OS37_SEARCH_WIDE")


static func elapsed_text(ms: int) -> String:
	@warning_ignore("integer_division")
	var seconds: int = maxi(0, ms) / 1000
	@warning_ignore("integer_division")
	return "%d:%02d" % [seconds / 60, seconds % 60]


## Quick Match needs the network and a signed-in player; otherwise suggest AI Battle (works offline).
func begin() -> void:
	if not OnlineService.enabled("FEATURE_QUICK_MATCH") or OnlineService.player.is_empty() \
			or OnlineService.state == OnlineService.State.DEGRADED:
		show_offline()
		return
	_show_searching(0)
	var active: OnlineHttp.Reply = await api.call("/matchmaking/active")
	if not is_inside_tree():
		return
	if active.ok() and active.data is Dictionary:
		if active.data.get("session") is Dictionary:
			await _enter_session(active.data["session"])
			return
		if active.data.get("ticket") is Dictionary:
			apply_ticket(active.data["ticket"])
			return
	elif active.code in ["OFFLINE", "NETWORK_ERROR"]:
		show_offline()
		return
	var reply: OnlineHttp.Reply = await api.call("/matchmaking/tickets", HTTPClient.METHOD_POST, {
		"idempotency_key": "mm" + Crypto.new().generate_random_bytes(12).hex_encode(),
		"auto_bot_fallback": bool(store.data["auto_fallback"]),
		"rules": SceneRouter.current_match_rules()})
	if not is_inside_tree():
		return
	if not reply.ok() or not reply.data is Dictionary:
		if reply.code in ["OFFLINE", "NETWORK_ERROR"]:
			show_offline()
		else:
			_show_message("OS37_SEARCH_FAILED_TITLE", "OS37_SEARCH_FAILED_BODY")
		return
	apply_ticket(reply.data)


## Server state -> screen. Safe to call with the same state repeatedly.
func apply_ticket(data: Dictionary) -> void:
	var state: String = str(data.get("state", ""))
	if state != str(ticket.get("state", "")) or data.get("id") != ticket.get("id"):
		var stage: String = {"SEARCHING":"queued","MATCH_FOUND":"matched","AI_FALLBACK":"ai_fallback",
			"CANCELLED":"cancelled","EXPIRED":"expired"}.get(state, "")
		if not stage.is_empty():
			OnlineService.track_analytics("matchmaking", {"mode":"quick_match","stage":stage})
	ticket = data.duplicate(true)
	fallback_seconds = int(ticket.get("bot_fallback_seconds", fallback_seconds))
	match str(ticket.get("state", "")):
		"SEARCHING":
			if bool(ticket.get("fallback_offered", false)):
				if bool(store.data["auto_fallback"]) and OnlineService.enabled("FEATURE_AI_MATCHMAKING_FALLBACK"):
					play_ai()
				elif view != &"timeout":
					_show_timeout()
			elif view != &"searching":
				_show_searching(int(ticket.get("elapsed_ms", 0)))
			else:
				_elapsed_base_ms = int(ticket.get("elapsed_ms", 0))
				_elapsed_at_usec = Time.get_ticks_usec()
			if auto_poll and _timer.is_stopped() and AppState.foreground:
				_timer.start()
		"MATCH_FOUND", "AI_FALLBACK":
			_timer.stop()
			_open_session(str(ticket.get("session_id", "")))
		"CANCELLED":
			_timer.stop()
			_show_message("OS37_SEARCH_CANCELLED", "OS37_SEARCH_AGAIN_BODY")
		"EXPIRED":
			_timer.stop()
			_show_message("OS37_SEARCH_EXPIRED", "OS37_SEARCH_AGAIN_BODY")


func _poll() -> void:
	if _busy or ticket.is_empty() or str(ticket.get("state", "")) != "SEARCHING":
		return
	_busy = true
	var reply: OnlineHttp.Reply = await api.call("/matchmaking/tickets/%s" % str(ticket["id"]))
	_busy = false
	if not is_inside_tree():
		return
	if reply.ok() and reply.data is Dictionary:
		apply_ticket(reply.data)


## Background: stop polling (the server expires the ticket after 20 s). Foreground: poll at once,
## which either resumes the search or shows that it expired.
func _foreground(active: bool) -> void:
	if not active:
		_timer.stop()
	elif str(ticket.get("state", "")) == "SEARCHING":
		_poll()
		if auto_poll:
			_timer.start()


func cancel_search() -> void:
	if ticket.is_empty() or str(ticket.get("state", "")) != "SEARCHING":
		_leave(SceneRouter.competition)
		return
	_timer.stop()
	var reply: OnlineHttp.Reply = await api.call("/matchmaking/tickets/%s/cancel" % str(ticket["id"]), HTTPClient.METHOD_POST, {})
	if not is_inside_tree():
		return
	# A match that landed just before the cancel wins: the player is sent into it.
	if reply.ok() and reply.data is Dictionary and str(reply.data.get("state", "")) in ["MATCH_FOUND", "AI_FALLBACK"]:
		apply_ticket(reply.data)
		return
	if reply.ok():
		OnlineService.track_analytics("matchmaking", {"mode":"quick_match","stage":"cancelled"})
	ticket["state"] = "CANCELLED"
	_leave(SceneRouter.competition)


func keep_searching() -> void:
	if ticket.is_empty():
		return
	var reply: OnlineHttp.Reply = await api.call("/matchmaking/tickets/%s/keep-searching" % str(ticket["id"]), HTTPClient.METHOD_POST, {})
	if is_inside_tree() and reply.ok() and reply.data is Dictionary:
		view = &""
		apply_ticket(reply.data)


func play_ai() -> void:
	if ticket.is_empty() or _busy:
		return
	_busy = true
	_timer.stop()
	var reply: OnlineHttp.Reply = await api.call("/matchmaking/tickets/%s/play-ai" % str(ticket["id"]), HTTPClient.METHOD_POST, {})
	_busy = false
	if is_inside_tree() and reply.ok() and reply.data is Dictionary:
		apply_ticket(reply.data)


func _open_session(session_id: String) -> void:
	if session_id.is_empty():
		return
	var reply: OnlineHttp.Reply = await api.call("/matchmaking/sessions/%s" % session_id)
	if not is_inside_tree():
		return
	if reply.ok() and reply.data is Dictionary:
		await _enter_session(reply.data)
	else:
		_show_message("OS37_SEARCH_FAILED_TITLE", "OS37_SEARCH_FAILED_BODY")


func _enter_session(session: Dictionary) -> void:
	var real: bool = str(session.get("kind", "")) == "REAL"
	_show_found(session)
	if real:
		var started: OnlineHttp.Reply = await api.call("/matchmaking/sessions/%s/start" % str(session.get("id", "")),
			HTTPClient.METHOD_POST, {})
		if not is_inside_tree():
			return
		if started.ok() and started.data is Dictionary and started.data.get("run") is Dictionary:
			_leave(SceneRouter.ranked.bind(started.data["run"]))
		elif str(session.get("duel_id", "")) != "":
			# Run already used (e.g. reconnect after playing): show the verified duel result instead.
			_leave(SceneRouter.duel_result.bind(str(session["duel_id"])))
		return
	var match_ticket: RankedTicket = await UI.start_session(session, api)
	if not is_inside_tree():
		return
	if match_ticket == null:
		_show_message("OS37_SEARCH_FAILED_TITLE", "OS37_SEARCH_FAILED_BODY")
		return
	_leave(SceneRouter.ai_match.bind(match_ticket))


func _leave(route: Callable) -> void:
	_left = true
	_timer.stop()
	if navigate.is_valid():
		navigate.call(route)
	else:
		route.call()


# ---------------------------------------------------------------------------------------------------------
# Views
# ---------------------------------------------------------------------------------------------------------

func _clear() -> void:
	if _anim != null:
		_anim.kill()
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_elapsed_label = null
	_status_label = null


func _versus(placeholder: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Versus"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", T.px(18))
	var me: Dictionary = UI.player_identity()
	var mine := VBoxContainer.new()
	mine.add_child(UI.avatar(me["texture"], 84, UI.CYAN))
	var name_label := T.label(_body, str(me["name"]), 13.0, UI.TEXT, 0.6)
	name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mine.add_child(name_label)
	row.add_child(mine)
	var vs := T.label(_body, "OS37_VS", 34.0, UI.TEXT, 1.0)
	vs.name = "VsLabel"
	vs.add_theme_font_override("font", T.font(_body, 1.0, true))
	row.add_child(vs)
	row.add_child(placeholder)
	if not SettingsService.reduced_motion:
		vs.resized.connect(func() -> void: vs.pivot_offset = vs.size * 0.5)
		_anim = create_tween().set_loops()
		_anim.tween_property(vs, "scale", Vector2.ONE * 1.12, 0.6).set_trans(Tween.TRANS_SINE)
		_anim.parallel().tween_property(placeholder, "modulate", Color(1, 1, 1, 0.55), 0.6).set_trans(Tween.TRANS_SINE)
		_anim.tween_property(vs, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_SINE)
		_anim.parallel().tween_property(placeholder, "modulate", Color.WHITE, 0.6).set_trans(Tween.TRANS_SINE)
	return row


func _placeholder() -> VBoxContainer:
	var column := VBoxContainer.new()
	column.name = "Placeholder"
	var ring := UI.avatar(T.texture("ic_search"), 84, UI.PURPLE)
	(ring.get_node("Art") as TextureRect).modulate = Color(1, 1, 1, 0.75)
	column.add_child(ring)
	var unknown := T.label(_body, "OS37_OPPONENT_UNKNOWN", 13.0, UI.TEXT_2, 0.6)
	unknown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(unknown)
	return column


func _card(node_name: String) -> VBoxContainer:
	var card := GradientCard.new({"radius": 18.0, "border_width": 1.3, "fill_a": Color("#1D1A4A"), "fill_b": UI.SURFACE,
		"gradient_angle": 0.4, "border_a": UI.CYAN, "border_b": UI.PURPLE, "glow_color": Color(UI.PURPLE, 0.35),
		"glow_size": 8.0, "rays": 0.05, "inner_glow": 0.3}, Vector4(14, 18, 14, 18))
	card.name = node_name
	_body.add_child(card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(12))
	card.content.add_child(column)
	return column


func _title(parent: Container, key: String, color: Color = UI.TEXT) -> Label:
	var item := T.label(_body, key, 24.0, color, 1.0)
	item.name = "StateTitle"
	item.add_theme_font_override("font", T.font(_body, 1.0, true))
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(item)
	return item


func _text(parent: Container, key: String) -> Label:
	var item := T.label(_body, key, 13.0, UI.TEXT_2)
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(item)
	return item


func _auto_toggle(parent: Container) -> void:
	if not OnlineService.enabled("FEATURE_AI_MATCHMAKING_FALLBACK"):
		return
	var row := GradientCard.new(T.list_row(UI.BORDER, UI.PURPLE), Vector4(12, 6, 12, 6))
	row.name = "AutoFallback"
	parent.add_child(row)
	var inner := HBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", T.px(8))
	row.content.add_child(inner)
	inner.add_child(T.icon("ic_robot", 22))
	var caption := T.label(row, tr("OS37_AUTO_FALLBACK") % fallback_seconds, 12.5, UI.TEXT)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inner.add_child(caption)
	var toggle := PremiumToggle.new(bool(store.data["auto_fallback"]))
	inner.add_child(toggle)
	row.make_pressable("OS37_AUTO_FALLBACK")
	row.pressed.connect(func() -> void:
		store.data["auto_fallback"] = not bool(store.data["auto_fallback"])
		store.save()
		toggle.set_on(bool(store.data["auto_fallback"])))


func _show_searching(elapsed_ms: int) -> void:
	_clear()
	view = &"searching"
	_elapsed_base_ms = elapsed_ms
	_elapsed_at_usec = Time.get_ticks_usec()
	var column := _card("SearchingCard")
	_title(column, "OS37_FINDING_OPPONENT")
	column.add_child(_versus(_placeholder()))
	_elapsed_label = T.label(_body, elapsed_text(elapsed_ms), 30.0, UI.CYAN, 1.0)
	_elapsed_label.name = "Elapsed"
	_elapsed_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_elapsed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_elapsed_label)
	_status_label = _text(column, "OS37_SEARCH_NEAR")
	_status_label.name = "SearchRange"
	var rules: Label = _text(column, MatchRules.summary(SceneRouter.current_match_rules()))
	rules.name = "MatchRules"
	rules.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_auto_toggle(_body)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(spacer)
	if OnlineService.enabled("FEATURE_AI_BATTLE"):
		_body.add_child(CompetitionPremium.secondary_action("PlayAi", "ic_robot", "OS37_PLAY_AI", play_ai))
	var cancel := NeonButton.new("OS37_CANCEL_SEARCH", T.danger_button(), 50)
	cancel.name = "CancelSearch"
	cancel.pressed.connect(cancel_search)
	_body.add_child(cancel)


func _show_timeout() -> void:
	_clear()
	view = &"timeout"
	var column := _card("TimeoutCard")
	column.add_child(_versus(_placeholder()))
	_title(column, "OS37_NO_OPPONENT")
	_text(column, "OS37_NO_OPPONENT_BODY")
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(spacer)
	var ai := HomeView.premium_play("OS37_PLAY_AI", 56, Color("#5EF2FF"), Color("#18C6E0"))
	ai.name = "PlayAi"
	ai.pressed.connect(play_ai)
	_body.add_child(ai)
	_body.add_child(CompetitionPremium.secondary_action("KeepSearching", "ic_search", "OS37_KEEP_SEARCHING", keep_searching))
	var cancel := NeonButton.new("OS37_CANCEL_SEARCH", T.danger_button(), 48)
	cancel.name = "CancelSearch"
	cancel.pressed.connect(cancel_search)
	_body.add_child(cancel)


func _show_found(session: Dictionary) -> void:
	_clear()
	view = &"found"
	var opponent: Dictionary = session.get("opponent", {}) if session.get("opponent") is Dictionary else {}
	var column := _card("FoundCard")
	var is_bot: bool = bool(opponent.get("is_bot", false))
	_title(column, "OS37_AI_OPPONENT_READY" if is_bot else "OS37_OPPONENT_FOUND", UI.MINT)
	var other: Control
	if is_bot:
		var difficulty: String = str(opponent.get("difficulty", "normal"))
		other = VBoxContainer.new()
		other.add_child(UI.bot_avatar(difficulty, 84))
		var bot_label := T.label(_body, UI.bot_name(difficulty), 13.0, UI.color(difficulty), 0.8)
		bot_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		bot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		other.add_child(bot_label)
		var tag := UI.ai_tag(_body)
		tag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		other.add_child(tag)
	else:
		other = VBoxContainer.new()
		other.add_child(UI.avatar(ProgressionDashboardView.avatar_texture(str(opponent.get("avatar_id", ""))), 84, UI.MINT))
		var person := T.label(_body, PlayerIdentity.display_name(opponent, "OS37_OPPONENT"), 13.0, UI.TEXT, 0.6)
		person.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		person.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		other.add_child(person)
	column.add_child(_versus(other))
	_text(column, "OS37_AI_NOT_RANKED" if is_bot else "OS37_REAL_ASYNC_NOTE")


func show_offline() -> void:
	_clear()
	view = &"offline"
	var column := _card("OfflineCard")
	column.add_child(IllustratedIcon.new("ic_wifi", 64))
	_title(column, "OS37_QUICK_MATCH_OFFLINE")
	_text(column, "OS37_QUICK_MATCH_OFFLINE_BODY")
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(spacer)
	var ai := HomeView.premium_play("OS37_PLAY_AI_BATTLE", 56, Color("#5EF2FF"), Color("#18C6E0"))
	ai.name = "PlayAiBattle"
	ai.pressed.connect(_leave.bind(SceneRouter.ai_battle))
	_body.add_child(ai)


func _show_message(title_key: String, body_key: String) -> void:
	_clear()
	view = &"message"
	var column := _card("MessageCard")
	_title(column, title_key)
	_text(column, body_key)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(spacer)
	var again := HomeView.premium_play("OS37_SEARCH_AGAIN", 56, Color("#5EF2FF"), Color("#18C6E0"))
	again.name = "SearchAgain"
	again.pressed.connect(func() -> void:
		ticket = {}
		begin())
	_body.add_child(again)
	_body.add_child(CompetitionPremium.secondary_action("PlayAiBattle", "ic_robot", "OS37_PLAY_AI_BATTLE",
		_leave.bind(SceneRouter.ai_battle)))
