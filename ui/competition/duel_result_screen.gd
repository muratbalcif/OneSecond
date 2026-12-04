extends SafeScreen

var duel_id: String = ""
var _body: VBoxContainer
var _status: Label
var _generation: int


func _ready() -> void:
	super()
	header("OS23_RESULT_TITLE", SceneRouter.duels_dashboard)
	_status = label("", DesignTokens.CAPTION, DesignTokens.ACCENT)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 16)
	scroll.add_child(_body)
	_load()


func _load() -> void:
	_generation += 1
	for child: Node in _body.get_children():
		child.queue_free()
	if duel_id.is_empty():
		ProgressionWidgets.text(_body, "OS10_DUEL_UNAVAILABLE")
		return
	var generation: int = _generation
	var loading: Label = ProgressionWidgets.text(_body, "OS19_LOADING")
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/duels/" + duel_id.uri_encode())
	if generation != _generation:
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		ProgressionWidgets.text(_body, "OS10_REQUEST_FAILED")
		ProgressionWidgets.action(_body, "OS19_RETRY", _load, true)
		return
	_render(reply.data)


func _render(data: Dictionary) -> void:
	var opponent: Dictionary = data.get("opponent", {}) if data.get("opponent") is Dictionary else {}
	var own: Variant = data.get("own_score", data.get("ownScore"))
	var other: Variant = data.get("opponent_score", data.get("opponentScore"))
	var state: String = str(data.get("state", "")).to_upper()
	if bool(data.get("opponent_pending", false)) or state == "WAITING_FOR_OPPONENT":
		ProgressionWidgets.text(_body, "OS23_WAITING_OPPONENT", DesignTokens.HEADING, DesignTokens.REWARD)
		ProgressionWidgets.text(_body, tr("OS23_YOUR_SCORE") % str(own if own != null else "—"))
		ProgressionWidgets.action(_body, "OS19_REFRESH", _load, true)
		ProgressionWidgets.action(_body, "OS23_BACK_DUELS", SceneRouter.duels_dashboard)
		return
	if bool(data.get("can_start", false)):
		ProgressionWidgets.text(_body, "OS23_READY", DesignTokens.HEADING)
		ProgressionWidgets.text(_body, tr("OS23_ROUNDS_INFO") % 10)
		ProgressionWidgets.action(_body, "OS23_PLAY_NOW", _start, true)
		ProgressionWidgets.action(_body, "OS23_BACK_DUELS", SceneRouter.duels_dashboard)
		return
	var winner: String = str(data.get("winner_id", ""))
	var me: String = str(OnlineService.player.get("id", ""))
	var outcome: String = str(data.get("outcome", "")).to_upper()
	var title: String = "OS23_DRAW"
	var color: Color = DesignTokens.TEXT_PRIMARY
	if outcome in ["WIN", "FORFEIT_WIN"]:
		if winner == me:
			title = "OS23_VICTORY"
			color = DesignTokens.PRIMARY
		else:
			title = "OS23_DEFEAT"
			color = Color("#FF4D8D")
	ProgressionWidgets.text(_body, title, DesignTokens.HEADING, color)
	ProgressionWidgets.text(_body, tr("OS23_SCORE_LINE") % [
		str(own if own != null else "—"), _name(opponent), str(other if other != null else "—"),
	])
	var own_stats: Dictionary = data.get("own_stats", {}) if data.get("own_stats") is Dictionary else {}
	var opp_stats: Dictionary = data.get("opponent_stats", {}) if data.get("opponent_stats") is Dictionary else {}
	if not own_stats.is_empty():
		ProgressionWidgets.text(_body, tr("OS23_DETAIL_STATS") % [
			int(own_stats.get("correct", 0)), int(own_stats.get("timeouts", 0)),
			int(own_stats.get("reaction_ms", 0) if own_stats.get("reaction_ms") != null else 0),
		], DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	if not opp_stats.is_empty():
		ProgressionWidgets.text(_body, tr("OS23_OPP_STATS") % [
			int(opp_stats.get("correct", 0)), int(opp_stats.get("timeouts", 0)),
		], DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var rewards: Dictionary = data.get("rewards", {}) if data.get("rewards") is Dictionary else {}
	if int(rewards.get("total_sc", 0)) > 0:
		ProgressionWidgets.text(_body, tr("OS23_REWARD") % int(rewards.get("total_sc", 0)),
			DesignTokens.BODY, DesignTokens.REWARD)
	if bool(data.get("can_rematch", false)):
		ProgressionWidgets.action(_body, "OS10_REMATCH", _rematch, true)
	var opp_id: String = str(opponent.get("id", ""))
	if not opp_id.is_empty():
		ProgressionWidgets.action(_body, "OS10_PUBLIC_PROFILE", func() -> void:
			SceneRouter.friends_dashboard())
	ProgressionWidgets.action(_body, "OS23_BACK_DUELS", SceneRouter.duels_dashboard, true)


func _start() -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api(
		"/duels/" + duel_id.uri_encode() + "/start", HTTPClient.METHOD_POST, {})
	if generation != _generation:
		return
	if not reply.ok() or not reply.data is Dictionary:
		_status.text = "OS10_REQUEST_FAILED"
		return
	if not SceneRouter.ranked(reply.data):
		_status.text = "OS10_TICKET_INVALID"


func _rematch() -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api(
		"/duels/" + duel_id.uri_encode() + "/rematch", HTTPClient.METHOD_POST, {})
	if generation != _generation:
		return
	if not reply.ok():
		_status.text = "OS10_REQUEST_FAILED"
		return
	SceneRouter.duels_dashboard()


func _name(item: Dictionary) -> String:
	var value: Variant = item.get("display_name", item.get("displayName", ""))
	return value if value is String and not value.is_empty() else tr("OS10_ANONYMOUS")
