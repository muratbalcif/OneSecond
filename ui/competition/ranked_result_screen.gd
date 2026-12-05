extends SafeScreen

## Ranked result (premium): league badge on laurels and a neon stage, league name, total RP counting from the
## previous value, the RP change, promotion/demotion, progress to the next league from the server's league table
## (/ranked/me), a 2x2 performance grid, the round-by-round timeline and Play Again / Leaderboards / Competition.
## Ranked never offers rewarded ads, multipliers or revives: there is no ad entry point on this screen.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const L = preload("res://ui/result/game_result_layout.gd")

var receipt: Dictionary = {}
var _rp_label: Label
var _shown_rp: int
var _progress: VBoxContainer


func _ready() -> void:
	super()
	GameModesKit.neon_background(self)
	var page := MarginContainer.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var side: int = maxi(0, T.px(16) - INSET)
	page.add_theme_constant_override("margin_left", side)
	page.add_theme_constant_override("margin_right", side)
	content.add_child(page)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(8))
	page.add_child(column)
	column.add_child(_header())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	column.add_child(scroll)
	var body := VBoxContainer.new()
	body.name = "ResultBody"
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", T.px(L.GAP))
	scroll.add_child(body)
	var status: String = str(receipt.get("status", ""))
	if receipt.is_empty() or status != "ACCEPTED":
		_status_card(body, "OS19_REQUEST_FAILED" if receipt.is_empty() else "OS20_SUBMISSION_%s" % status)
		_actions(body)
		return
	var rating: Dictionary = receipt.get("rating", {}) if receipt.get("rating") is Dictionary else {}
	var league: String = str(rating.get("current_league", "bronze"))
	var previous: int = int(rating.get("previous_rating", 0))
	var current: int = int(rating.get("current_rating", previous))
	var delta: int = int(rating.get("rating_delta", current - previous))
	body.add_child(_stage(league))
	var name_label: Label = T.label(body, "OS20_LEAGUE_%s" % league.to_upper(), 22.0, T.GM_TEXT, 1.0)
	name_label.name = "LeagueName"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(name_label)
	_shown_rp = previous
	_rp_label = T.label(body, tr("OS20_RP_VALUE") % previous, 48.0, T.GM_GOLD, 1.0)
	_rp_label.name = "TotalRp"
	_rp_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_rp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ArcadeTypography.use_tabular(_rp_label)
	body.add_child(_rp_label)
	var change := HBoxContainer.new()
	change.name = "RpChange"
	change.mouse_filter = Control.MOUSE_FILTER_IGNORE
	change.alignment = BoxContainer.ALIGNMENT_CENTER
	change.add_theme_constant_override("separation", T.px(8))
	body.add_child(change)
	var gain: bool = delta >= 0
	change.add_child(_pill(("+%d RP" if delta > 0 else "%d RP") % delta,
		T.GM_MINT if gain else T.GM_PINK, "Delta"))
	if bool(rating.get("promoted", false)):
		change.add_child(_pill(tr("OS20_PROMOTED"), T.GM_GOLD, "Promoted"))
	elif bool(rating.get("demoted", false)):
		change.add_child(_pill(tr("OS20_DEMOTED"), T.GM_PINK, "Demoted"))
	_progress = VBoxContainer.new()
	_progress.name = "LeagueProgress"
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(_progress)
	_load_progress(league, current)
	var stats: Dictionary = rating.get("stats", {}) if rating.get("stats") is Dictionary else {}
	_performance(body, stats)
	var outcomes: Array = receipt.get("round_outcomes", []) if receipt.get("round_outcomes") is Array else []
	if not outcomes.is_empty():
		_timeline(body, outcomes)
	var season_id: Variant = rating.get("season_id")
	if season_id is String and not str(season_id).is_empty():
		var note: Label = T.label(body, "OS24_RP_SEASON_BOUND", 12.5, T.GM_TEXT_SECONDARY)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(note)
	_actions(body)
	if not T.reduced_motion() and previous != current:
		_animate_rp(previous, current)
	else:
		_set_rp(current)


func _header() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "PageHeader"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(GameModesKit.back_button(SceneRouter.ranked_dashboard, "ACTION_BACK"))
	var title: Label = T.label(self, "OS20_RESULT_TITLE", 28.0, T.GM_TEXT, 1.0)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(title)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2.ONE * T.px(48)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	return row


## Neon platform, league-tinted laurels and the league badge, stacked on one 3:2 stage.
func _stage(league: String) -> Control:
	var stage := Control.new()
	stage.name = "LeagueStage"
	stage.custom_minimum_size.y = T.px(124)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id: String in ["result_platform", "result_laurels"]:
		var layer := TextureRect.new()
		layer.name = id
		layer.texture = load("res://assets/result/%s.svg" % id) as Texture2D
		layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if id == "result_laurels":
			layer.self_modulate = T.league_color(league).lightened(0.15)
		stage.add_child(layer)
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var badge := RankedLeagueBadge.new()
	badge.name = "LeagueBadge"
	badge.league_id = league
	stage.add_child(badge)
	badge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Badge sits inside the laurel ring, above the platform.
	badge.anchor_top = 0.04
	badge.anchor_bottom = 0.74
	badge.offset_top = 0
	badge.offset_bottom = 0
	badge.ready.connect(func() -> void: badge.reveal.call_deferred())
	return stage


func _pill(text: String, accent: Color, node_name: String) -> PanelContainer:
	var pill: PanelContainer = L._pill(self, text, accent)
	pill.name = node_name
	return pill


## Progress toward the next league from the server's league table and this result's RP.
func _load_progress(league: String, current: int) -> void:
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/ranked/me")
	if not is_inside_tree() or not reply.ok() or not reply.data is Dictionary:
		return
	var leagues: Array = reply.data.get("leagues", []) if reply.data.get("leagues") is Array else []
	show_progress(league, current, leagues)


## Public so tests and captures can pass a server-shaped league table.
func show_progress(league: String, current: int, leagues: Array) -> void:
	if not is_instance_valid(_progress):
		return
	for child: Node in _progress.get_children():
		child.queue_free()
	var index: int = -1
	for position: int in leagues.size():
		if leagues[position] is Dictionary and str(leagues[position].get("id", "")) == league:
			index = position
	if index < 0:
		return
	var floor_rp: int = int(leagues[index].get("min_rp", 0))
	var next: Dictionary = leagues[index + 1] if index + 1 < leagues.size() and leagues[index + 1] is Dictionary else {}
	var card := GradientCard.new(T.gm_card(T.GM_NEON_PURPLE, T.GM_CYAN, 0.12, 18.0), Vector4(14, 10, 14, 10))
	card.name = "ProgressCard"
	_progress.add_child(card)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(10))
	card.content.add_child(row)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation", T.px(6))
	row.add_child(lines)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(top)
	var current_name: Label = T.label(card, "OS20_LEAGUE_%s" % league.to_upper(), 14.0, T.GM_TEXT, 0.8)
	current_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(current_name)
	var bar := ProgressBar.new()
	bar.name = "LeagueBar"
	bar.show_percentage = false
	bar.custom_minimum_size.y = T.px(12)
	bar.add_theme_stylebox_override("background", _bar_style(T.GM_SURFACE, T.GM_BORDER))
	bar.add_theme_stylebox_override("fill", _bar_style(T.GM_MINT, T.GM_MINT_LIGHT))
	lines.add_child(bar)
	var caption: Label
	if next.is_empty():
		bar.max_value = 1
		bar.value = 1
		caption = T.label(card, "OS20_MAX_LEAGUE", 12.5, T.GM_TEXT_SECONDARY)
	else:
		var required: int = maxi(1, int(next.get("min_rp", floor_rp + 1)) - floor_rp)
		var earned: int = clampi(current - floor_rp, 0, required)
		bar.max_value = required
		bar.value = earned
		var amount: Label = T.label(card, "%d / %d RP" % [earned, required], 13.0, T.GM_TEXT, 0.8)
		amount.name = "ProgressAmount"
		amount.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		top.add_child(amount)
		caption = T.label(card, tr("RR_RP_TO_NEXT").format({"rp": required - earned,
			"league": tr("OS20_LEAGUE_%s" % str(next.get("id", "")).to_upper())}), 12.5, T.GM_TEXT_SECONDARY)
		var next_badge := RankedLeagueBadge.new()
		next_badge.league_id = str(next.get("id", ""))
		next_badge.custom_minimum_size = Vector2.ONE * T.px(40)
		next_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(next_badge)
	caption.name = "ProgressCaption"
	caption.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(caption)


func _bar_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(T.px(6))
	return style


func _performance(body: Container, stats: Dictionary) -> void:
	var correct: int = int(stats.get("correct", 0))
	var incorrect: int = int(stats.get("incorrect", 0))
	var timeouts: int = int(stats.get("timeouts", 0))
	var total: int = correct + incorrect + timeouts
	var reaction: Variant = stats.get("average_reaction_ms")
	var grid := GridContainer.new()
	grid.name = "PerformanceGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", T.px(10))
	grid.add_theme_constant_override("v_separation", T.px(10))
	body.add_child(grid)
	_tile(grid, "st_trophy", "%d / %d" % [correct, total],
		tr("RR_ACCURACY") % roundi(float(stats.get("accuracy", 0.0)) * 100.0), T.GM_GOLD)
	_tile(grid, "st_bolt", tr("OS27_REACTION_MS") % int(reaction) if reaction != null else "—", tr("RR_REACTION"), T.GM_GOLD)
	_tile(grid, "st_target", str(correct), tr("RR_CORRECT"), T.GM_PINK)
	_tile(grid, "st_cross", str(incorrect), tr("RR_MISS_TIMEOUT") % timeouts, T.GM_PINK)


func _tile(grid: GridContainer, glyph: String, value: String, caption: String, accent: Color) -> void:
	var tile := GradientCard.new(T.gm_card(Color(accent, 0.8), T.GM_NEON_PURPLE, 0.12, 18.0), Vector4(12, 10, 10, 10))
	tile.name = "PerfTile"
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.accessibility_name = "%s %s" % [caption, value]
	grid.add_child(tile)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(10))
	tile.content.add_child(row)
	row.add_child(L.art_icon(glyph, 34))
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", 0)
	row.add_child(lines)
	var number: Label = T.label(tile, value, L.VALUE, T.GM_TEXT, 1.0)
	number.name = "Value"
	number.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	number.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ArcadeTypography.use_tabular(number)
	lines.add_child(number)
	var label: Label = T.label(tile, caption, L.LABEL, T.GM_TEXT_SECONDARY)
	label.name = "Label"
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(label)


## One marker per played round: check (correct), cross (miss), clock (timeout), dash (technical void).
func _timeline(body: Container, outcomes: Array) -> void:
	var card := GradientCard.new(T.gm_card(T.GM_BORDER, T.GM_NEON_PURPLE, 0.0, 18.0), Vector4(8, 8, 8, 8))
	card.name = "RoundTimeline"
	body.add_child(card)
	var row := HBoxContainer.new()
	row.name = "Rounds"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", T.px(2))
	card.content.add_child(row)
	for index: int in outcomes.size():
		var kind: String = str(outcomes[index])
		var cell := VBoxContainer.new()
		cell.name = "Round_%d" % (index + 1)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", T.px(2))
		cell.set_meta("outcome", kind)
		row.add_child(cell)
		var glyph: String = {"success": "st_check", "failed": "st_cross", "timeout": "st_clock"}.get(kind, "")
		if glyph.is_empty():
			var dash: Label = T.label(card, "–", 16.0, T.GM_TEXT_MUTED, 1.0)
			dash.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			dash.custom_minimum_size.y = T.px(26)
			cell.add_child(dash)
		else:
			var icon: TextureRect = L.art_icon(glyph, 26)
			icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			cell.add_child(icon)
		var number: Label = T.label(card, str(index + 1), 11.0, T.GM_TEXT_SECONDARY, 0.6)
		number.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(number)


func _status_card(body: Container, key: String) -> void:
	var card := GradientCard.new(T.gm_card(T.GM_GOLD if key.ends_with("REVIEW_REQUIRED") or key.ends_with("PENDING")
		else T.GM_PINK, T.GM_NEON_PURPLE, 0.12, 18.0), Vector4(16, 18, 16, 18))
	card.name = "SubmissionStatus"
	body.add_child(card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(8))
	card.content.add_child(column)
	var title: Label = T.label(card, key, 20.0, T.GM_TEXT, 1.0)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(title)
	var note: Label = T.label(card, "RR_STATUS_NOTE", 13.0, T.GM_TEXT_SECONDARY)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(note)


func _actions(body: Container) -> void:
	L.play_again(body, "OS20_PLAY_AGAIN", &"play", SceneRouter.ranked_dashboard)
	L.secondary_pair(body, ["OS19_LEADERBOARDS", &"statistics", SceneRouter.competition_leaderboards],
		["OS19_COMPETITION", &"trophy", SceneRouter.competition])


func _animate_rp(from_value: int, to_value: int) -> void:
	var tween := create_tween()
	tween.tween_method(_set_rp, from_value, to_value, 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _set_rp(value: int) -> void:
	_shown_rp = value
	if _rp_label != null:
		_rp_label.text = tr("OS20_RP_VALUE") % value
