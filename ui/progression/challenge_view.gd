class_name ChallengeView
extends RefCounted

## OS-36 premium Daily and Weekly Challenge pages. Pure builders: every value comes from the caller, which
## reads the existing local progression (DailyChallenge, PlayerProgression); nothing here writes progress or rewards.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const INK: Color = Color("#06201C")
## Objective description key → icon id; unknown objectives fall back to the play icon instead of sharing one icon.
const OBJECTIVE_ICONS: Dictionary[String, String] = {
	"PROG_MISSION_SUCCESS": "ch_target_gold", "PROG_MISSION_DAILY": "weekly_calendar", "PROG_MISSION_RUNS": "ch_play",
	"PROG_MISSION_STREAK": "bolt_yellow", "PROG_MISSION_PLAY_MINUTES": "ch_clock", "PROG_MISSION_PERSONAL_BEST": "trophy_gold",
	"PROG_MISSION_MODES": "home_controller", "PROG_MISSION_CATEGORIES": "cat_all", "PROG_MISSION_DURATION": "stopwatch",
	"PROG_MISSION_MARATHON": "home_flame", "PROG_MISSION_SURVIVAL": "flame", "PROG_MISSION_CATEGORY_MASTER": "star_gold",
}
const OBJECTIVE_ACCENTS: Dictionary[String, Color] = {"PROG_MISSION_SUCCESS": Color("#FFD34D"),
	"PROG_MISSION_DAILY": Color("#B879FF"), "PROG_MISSION_RUNS": Color("#21F2CC")}


# ---------------------------------------------------------------------------------------------------------
# Shared pieces
# ---------------------------------------------------------------------------------------------------------

## Large hero illustration; fades and settles in once unless reduced motion is on.
static func hero(parent: Container, id: String, logical: Vector2, animate: bool) -> Control:
	var art := T.icon(id, logical.y)
	art.name = "Hero"
	art.custom_minimum_size = Vector2(T.px(logical.x), T.px(logical.y))
	art.size_flags_horizontal = Control.SIZE_FILL
	parent.add_child(art)
	if animate and not T.reduced_motion():
		art.modulate.a = 0.0
		art.create_tween().tween_property(art, "modulate:a", 1.0, 0.22)
	return art


## The shared rules sentence, with the continue rule on its own line as in the reference.
static func rules_text() -> String:
	var sentences: PackedStringArray = (TranslationServer.translate("PROG_DAILY_RULES") % DailyChallenge.ROUND_COUNT).split(". ")
	if sentences.size() < 3:
		return ". ".join(sentences)
	return ". ".join(sentences.slice(0, 2)) + ".\n" + ". ".join(sentences.slice(2))


static func objective_icon(key: String) -> String:
	return OBJECTIVE_ICONS.get(key, "ch_play")


## "1d 09:44:22" style countdown text; the label is updated by the screen's one-second ticker.
static func countdown(seconds_left: int) -> String:
	var left: int = maxi(0, seconds_left)
	@warning_ignore("integer_division")
	var clock: String = "%02d:%02d:%02d" % [left / 3600 % 24, left / 60 % 60, left % 60]
	if left >= 86400:
		@warning_ignore("integer_division")
		clock = TranslationServer.translate("PROG_DAYS_CLOCK") % [left / 86400, clock]
	return TranslationServer.translate("PROG_RESETS_IN") % clock


static func _card(params: Dictionary, padding: Vector4) -> GradientCard:
	var base: Dictionary = {"radius": 17.0, "border_width": 1.5, "gradient_angle": 1.1, "glow_size": 6.0,
		"inner_glow": 0.28}
	base.merge(params, true)
	return GradientCard.new(base, padding)


static func _row(parent: Container, gap: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(gap))
	parent.add_child(row)
	return row


static func _column(parent: Container, gap: float, expand: bool = true) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(gap))
	if expand:
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	return column


static func _text(parent: Container, host: Control, text: String, size: float, color: Color = T.TEXT,
		weight: float = 0.0) -> Label:
	var item := T.label(host, text, size, color, weight)
	parent.add_child(item)
	return item


# ---------------------------------------------------------------------------------------------------------
# Daily Challenge
# ---------------------------------------------------------------------------------------------------------

## Builds the page and returns {hero, info, play, durations}. `info` is refilled by `fill_daily_info`.
static func daily(body: VBoxContainer, duration_ms: int, on_duration: Callable, on_play: Callable,
		animate: bool) -> Dictionary:
	var parts: Dictionary = {}
	parts["hero"] = hero(body, "ch_calendar_hero", Vector2(200, 128), animate)
	var pill_row := _row(body, 0)
	pill_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var pill := PremiumSurface.new({"radius": 22.0, "border_width": 1.6, "fill_a": Color("#24163F"),
		"fill_b": Color("#1A1240"), "border_a": T.CYAN, "border_b": T.PURPLE, "glow_color": Color(T.PURPLE, 0.45),
		"glow_size": 8.0, "inner_glow": 0.3})
	pill.name = "TodayPill"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.custom_minimum_size = Vector2(T.px(240), T.px(42))
	pill_row.add_child(pill)
	var pill_title := T.label(pill, "OS36_TODAY", 20.0, T.TEXT, 1.0)
	pill_title.name = "TodayTitle"
	pill_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pill_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pill.add_child(pill_title)
	pill_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pill_title.offset_left = T.px(14)
	pill_title.offset_right = -T.px(14)
	pill.resized.connect(func() -> void:
		pill.custom_minimum_size.x = maxf(T.px(240), pill_title.get_minimum_size().x + T.px(36)))
	var rules := T.label(body, rules_text(), 14.0, T.TEXT_SECONDARY)
	rules.name = "Rules"
	rules.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(rules)
	_rules_card(body)
	var heading := _text(body, body, "OS36_ROUND_DURATION", 16.5, T.TEXT, 1.0)
	heading.name = "DurationTitle"
	var durations := DurationSelector.new()
	durations.selected_ms = duration_ms
	durations.duration_changed.connect(on_duration)
	body.add_child(durations)
	style_durations(durations)
	parts["durations"] = durations
	var info := _card({"fill_a": Color("#2A1650"), "fill_b": Color("#171338"), "border_a": T.PURPLE_LIGHT,
		"border_b": T.MAGENTA, "glow_color": Color(T.MAGENTA, 0.3), "spot_a": Color(T.CYAN, 0.16),
		"spot_a_geo": Vector3(0.5, 1.05, 0.55)}, Vector4(14, 11, 14, 11))
	info.name = "DailyInfo"
	body.add_child(info)
	parts["info"] = info
	var records := T.label(body, "PROG_LOCAL_RECORDS", 11.0, T.TEXT_MUTED)
	records.name = "LocalRecords"
	records.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(records)
	var play := HomeView.premium_play("OS36_PLAY", 64, Color("#36F59B"), Color("#00CFE8"))
	play.name = "PlayChallenge"
	play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play.pressed.connect(on_play)
	body.add_child(play)
	parts["play"] = play
	return parts


static func _rules_card(body: VBoxContainer) -> void:
	var card := _card({"fill_a": Color("#1C1C45"), "fill_b": Color("#141634"), "border_a": Color("#4A3F8F"),
		"border_b": Color("#6A3FC9"), "glow_color": Color(T.PURPLE, 0.25), "glow_size": 5.0}, Vector4(6, 9, 6, 9))
	card.name = "RulesCard"
	body.add_child(card)
	var row := _row(card.content, 0)
	var columns: Array = [["ch_target", str(DailyChallenge.ROUND_COUNT), "OS36_ROUNDS"],
		["star_gold", "+%d" % DailyChallenge.POINTS_PER_CORRECT, "OS36_PER_CORRECT"]]
	if DailyChallenge.CONTINUES_AFTER_MISS:
		columns.append(["ch_infinity", "OS36_CONTINUE", "OS36_AFTER_MISS"])
	for index: int in columns.size():
		if index > 0:
			var line := ColorRect.new()
			line.color = Color("#4A4F86", 0.8)
			line.custom_minimum_size = Vector2(maxf(1.0, T.px(0.8)), 0)
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(line)
		var column := _column(row, 1)
		column.name = "Rule%d" % index
		var art := T.icon(columns[index][0], 30)
		art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(art)
		var value := _text(column, card, columns[index][1], 17.5, T.TEXT, 1.0)
		value.name = "Value"
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var caption := _text(column, card, columns[index][2], 12.5, T.TEXT_SECONDARY)
		caption.name = "Caption"
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## Premium skin for the shared DurationSelector: equal 48 pt segments, cyan neon selection with a check.
static func style_durations(selector: DurationSelector) -> void:
	selector.add_theme_constant_override("separation", T.px(7))
	for node: Node in selector.get_children():
		var option := node as Button
		if option == null:
			continue
		option.custom_minimum_size.y = T.px(48)
		option.add_theme_font_size_override("font_size", T.px(16))
		option.add_theme_font_override("font", T.font(option, 0.8))
		option.add_theme_constant_override("icon_max_width", T.px(15))
		var idle := _segment(Color("#15192F"), Color("#3A3F6E"), 1.2, Color.TRANSPARENT)
		var chosen := _segment(Color("#0E3540"), T.CYAN, 2.0, Color(T.CYAN, 0.35))
		chosen.bg_color = Color("#0F3A44")
		var muted := _segment(Color("#121528"), Color("#2A2F50"), 1.0, Color.TRANSPARENT)
		for state: StringName in [&"normal", &"hover", &"focus"]:
			option.add_theme_stylebox_override(state, idle)
		for state: StringName in [&"pressed", &"hover_pressed"]:
			option.add_theme_stylebox_override(state, chosen)
		option.add_theme_stylebox_override(&"disabled", muted)
		for state: String in ["", "_hover", "_focus"]:
			option.add_theme_color_override("font%s_color" % state, T.TEXT)
		for state: String in ["_pressed", "_hover_pressed"]:
			option.add_theme_color_override("font%s_color" % state, T.CYAN)
		option.add_theme_color_override("font_disabled_color", T.TEXT_MUTED)
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			option.add_theme_color_override("icon_%s_color" % state, T.CYAN)


static func _segment(fill: Color, border: Color, width: float, glow: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(maxi(1, T.px(width * 0.5)))
	style.set_corner_radius_all(T.px(12))
	style.shadow_color = glow
	style.shadow_size = T.px(5) if glow.a > 0.0 else 0
	style.anti_aliasing = true
	return style


## state: {date, completed, rolled_back, best, reward_xp, reset} — all read by the caller from progression data.
static func fill_daily_info(info: GradientCard, state: Dictionary) -> void:
	for child: Node in info.content.get_children():
		info.content.remove_child(child)
		child.queue_free()
	var lines := _column(info.content, 6, false)
	lines.alignment = BoxContainer.ALIGNMENT_BEGIN
	var date_row := _row(lines, 10)
	date_row.add_child(T.icon("weekly_calendar", 30))
	var date := _text(date_row, info, TranslationServer.translate("PROG_CHALLENGE_DATE") % state["date"], 17.0, T.TEXT, 1.0)
	date.name = "Date"
	var reward_row := _row(lines, 6)
	reward_row.name = "RewardRow"
	if state["completed"]:
		reward_row.add_child(T.icon("ch_check", 20))
		var earned := _text(reward_row, info, "OS36_REWARD_EARNED", 13.5, T.MINT, 0.6)
		earned.name = "Reward"
	elif state["rolled_back"]:
		reward_row.add_child(T.icon("info", 17, T.WARNING))
		var paused := _text(reward_row, info, "PROG_CLOCK_ROLLBACK", 12.0, T.WARNING)
		paused.name = "Reward"
		paused.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		paused.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		reward_row.add_child(T.icon("star_gold", 20))
		_text(reward_row, info, "OS36_FIRST_REWARD", 13.5, T.TEXT_SECONDARY)
		var xp := _text(reward_row, info, TranslationServer.translate("OS36_XP") % int(state["reward_xp"]), 13.5, T.GOLD, 1.0)
		xp.name = "Reward"
	var best_row := _row(lines, 6)
	best_row.add_child(T.icon("trophy_gold", 20))
	var best: int = int(state["best"])
	var record := _text(best_row, info, TranslationServer.translate("OS36_BEST") % [best, DailyChallenge.ROUND_COUNT]
		if best >= 0 else "OS36_NO_RECORD", 13.0, T.TEXT if best >= 0 else T.TEXT_SECONDARY, 0.5 if best >= 0 else 0.0)
	record.name = "Record"
	var reset_row := _row(lines, 6)
	reset_row.add_child(T.icon("ch_clock", 20))
	var reset := _text(reset_row, info, TranslationServer.translate("PROG_UTC_RESET") % state["reset"], 12.5,
		T.TEXT_SECONDARY)
	reset.name = "Reset"


# ---------------------------------------------------------------------------------------------------------
# Weekly Challenge
# ---------------------------------------------------------------------------------------------------------

## state: {week_id, reward_xp, objectives, current_week, claim (&"none"|&"ready"|&"claimed"|&"granted"), claimable}
## Returns {hero, reset (Label or null), cards (Array[Control]), rewards}.
static func weekly(body: VBoxContainer, state: Dictionary, on_claim: Callable, on_rewards: Callable,
		animate: bool) -> Dictionary:
	var parts: Dictionary = {}
	parts["hero"] = hero(body, "ch_trophy_hero", Vector2(220, 132), animate)
	var objectives: Array[Dictionary] = state["objectives"]
	var done: int = objectives.filter(func(item: Dictionary) -> bool: return item["completed"]).size()
	var overview := _card({"fill_a": Color("#2E1760"), "fill_b": Color("#1A1240"), "border_a": T.PURPLE_LIGHT,
		"border_b": T.MAGENTA, "glow_color": Color(T.PURPLE, 0.4), "glow_size": 8.0, "spot_a": Color(T.CYAN, 0.14),
		"spot_a_geo": Vector3(0.02, 0.02, 0.4)}, Vector4(15, 13, 15, 13))
	overview.name = "WeeklyOverview"
	body.add_child(overview)
	var stack := _column(overview.content, 9, false)
	var top := _row(stack, 12)
	top.add_child(T.icon("weekly_calendar", 50))
	var heading := _column(top, 6)
	var title := _text(heading, overview, "OS36_WEEKLY_TITLE", 21.0, T.TEXT, 1.0)
	title.name = "Title"
	var pills := _row(heading, 8)
	var week := StatusPill.new(str(state["week_id"]), Color("#201A48"), Color("#6F5BD8"), Color("#D9CCFF"), 13.5)
	week.name = "WeekId"
	pills.add_child(week)
	var reward := StatusPill.new(TranslationServer.translate("OS36_XP") % int(state["reward_xp"]), Color("#2E2410"),
		T.BORDER_GOLD, T.GOLD, 13.5)
	reward.name = "WeekReward"
	pills.add_child(reward)
	var clock_row := _row(stack, 8)
	clock_row.add_child(T.icon("ch_clock", 19))
	var reset := _text(clock_row, overview, "" if state["current_week"] else "PROG_CLOCK_ROLLBACK", 14.0,
		T.TEXT_SECONDARY)
	reset.name = "Reset"
	reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not state["current_week"]:
		reset.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parts["reset"] = reset if state["current_week"] else null
	var progress_row := _row(stack, 12)
	var bar := PremiumProgressBar.new(9.0)
	bar.name = "WeeklyProgress"
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.colors(T.CYAN, T.MINT).configure(done, maxi(1, objectives.size()), animate)
	progress_row.add_child(bar)
	var count := _text(progress_row, overview, "%d / %d" % [done, objectives.size()], 17.0, T.TEXT, 1.0)
	count.name = "WeeklyCount"
	_weekly_claim(stack, overview, state["claim"], on_claim)
	var cards: Array[Control] = []
	if objectives.is_empty():
		var empty := _text(body, body, "PROG_EMPTY", 13.0, T.TEXT_SECONDARY)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for objective: Dictionary in objectives:
		var card := objective_card(objective)
		body.add_child(card)
		cards.append(card)
	parts["cards"] = cards
	parts["rewards"] = _rewards_card(body, int(state["claimable"]), on_rewards)
	return parts


## Completion reward of the whole week: the existing ledger decides; nothing is granted by drawing it.
static func _weekly_claim(stack: VBoxContainer, host: Control, claim: StringName, on_claim: Callable) -> void:
	match claim:
		&"ready":
			var button := HomeView.premium_play("PROG_CLAIM", 48, Color("#36F59B"), Color("#00CFE8"))
			button.name = "ClaimWeekly"
			button.get_node("Face/Glyph").hide()
			button.pressed.connect(func() -> void:
				button.disabled = true
				on_claim.call())
			stack.add_child(button)
		&"claimed", &"granted":
			var row := _row(stack, 6)
			row.name = "WeeklyDone"
			row.add_child(T.icon("ch_check", 17))
			_text(row, host, "PROG_CLAIMED" if claim == &"claimed" else "PROG_COMPLETED", 13.0, T.MINT, 0.6)


static func objective_text(objective: Dictionary) -> String:
	var key: String = objective["description_key"]
	var target: int = int(objective["target"])
	return TranslationServer.translate(key) % [floori(float(objective.get("parameter", 3000)) / 1000.0), target] \
		if key == "PROG_MISSION_DURATION" else TranslationServer.translate(key) % target


static func objective_card(objective: Dictionary) -> GradientCard:
	var key: String = objective["description_key"]
	var target: int = int(objective["target"])
	var progress: int = clampi(int(objective["progress"]), 0, target)
	var completed: bool = objective["completed"]
	var accent: Color = OBJECTIVE_ACCENTS.get(key, T.PURPLE_LIGHT)
	var card := _card({"fill_a": Color("#181D3C"), "fill_b": Color("#121530"),
		"border_a": Color(T.MINT, 0.85) if completed else Color("#3D3F78"),
		"border_b": Color("#36F59B", 0.6) if completed else Color("#4B3C8E"),
		"glow_color": Color(T.MINT, 0.3) if completed else Color(accent, 0.12), "glow_size": 4.0,
		"spot_a": Color(accent, 0.1), "spot_a_geo": Vector3(0.05, 0.5, 0.4)}, Vector4(13, 9, 13, 9))
	card.name = "Objective_" + key.trim_prefix("PROG_MISSION_").to_lower()
	card.custom_minimum_size.y = T.px(66)
	var row := _row(card.content, 12)
	var art := T.icon(objective_icon(key), 35)
	art.name = "ObjectiveIcon"
	row.add_child(art)
	var column := _column(row, 7)
	var title := _text(column, card, objective_text(objective), 15.0, T.TEXT, 0.3)
	title.name = "Title"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var meter_row := _row(column, 10)
	var bar := PremiumProgressBar.new(7.0)
	bar.name = "ObjectiveProgress"
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.colors(T.CYAN, T.MINT).configure(progress, target)
	meter_row.add_child(bar)
	var count := _text(meter_row, card, "%d / %d" % [progress, target], 12.5, T.TEXT, 0.7)
	count.name = "Count"
	if completed:
		var check := T.icon("ch_check", 22)
		check.name = "Completed"
		check.tooltip_text = "PROG_COMPLETED"
		row.add_child(check)
	return card


static func _rewards_card(body: VBoxContainer, claimable: int, on_rewards: Callable) -> GradientCard:
	var card := _card({"fill_a": Color("#2B1650"), "fill_b": Color("#1B1240"), "border_a": T.BORDER_GOLD,
		"border_b": T.MAGENTA, "glow_color": Color(T.MAGENTA, 0.35), "glow_size": 7.0, "spot_a": Color(T.GOLD, 0.22),
		"spot_a_geo": Vector3(0.08, 0.5, 0.45)}, Vector4(10, 6, 16, 6))
	card.name = "RewardsCard"
	card.custom_minimum_size.y = T.px(68)
	body.add_child(card)
	var row := _row(card.content, 14)
	var gift := IllustratedIcon.new("home_gift", 60, {}, 1.3)
	gift.name = "Gift"
	row.add_child(gift)
	var title := T.label(card, "PROG_REWARDS", 22.0, T.TEXT, 1.0)
	title.name = "Title"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(title)
	# Only real, unclaimed ledger entries raise the badge.
	if claimable > 0:
		var badge := StatusPill.new(str(claimable), Color("#3A1030"), T.PINK, Color("#FFC2EC"), 12.0)
		badge.name = "ClaimableBadge"
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(badge)
	var arrow := T.icon("home_arrow", 20)
	arrow.name = "Arrow"
	row.add_child(arrow)
	card.make_pressable("PROG_REWARDS")
	card.pressed.connect(on_rewards)
	return card
