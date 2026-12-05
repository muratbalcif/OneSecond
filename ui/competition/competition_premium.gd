class_name CompetitionPremium
extends RefCounted

## OS-34 building blocks shared by Seasons and Ranked Play: header, hero, state cards, league card, stat
## cards, panels, history rows and actions. Pure presentation rules live here too so tests can call them
## without a server. All values come from the backend responses passed in; nothing here invents data.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const LEAGUES: Array[String] = ArenaPremiumTheme.LEAGUES
const DASH: String = "—"

enum SeasonState { LOADING, NO_ACTIVE_SEASON, UPCOMING_SEASON, ACTIVE_SEASON, FINALIZING, COMPLETED_SEASON,
	SIGN_IN_REQUIRED, OFFLINE, ERROR, FEATURE_DISABLED }
enum RewardState { LOCKED, ELIGIBLE, PENDING, GRANTED, NOT_ELIGIBLE }


# ---------------------------------------------------------------------------------------------------------
# Presentation rules (pure)
# ---------------------------------------------------------------------------------------------------------

## Maps the backend lifecycle onto screen states. Network failures are never shown as "no season".
## `current` is /seasons/current `season` (ACTIVE or FINALIZING only); `upcoming` comes from /seasons.
static func season_state(feature_on: bool, signed_in: bool, reply_code: String, current: Dictionary,
		upcoming: Dictionary) -> SeasonState:
	if not feature_on or reply_code == "FEATURE_DISABLED":
		return SeasonState.FEATURE_DISABLED
	if not signed_in or reply_code in ["AUTH_REQUIRED", "UNAUTHORIZED"]:
		return SeasonState.SIGN_IN_REQUIRED
	if reply_code in ["OFFLINE", "NETWORK_ERROR"]:
		return SeasonState.OFFLINE
	if not reply_code.is_empty():
		return SeasonState.ERROR
	match str(current.get("status", "")):
		"ACTIVE":
			return SeasonState.ACTIVE_SEASON
		"FINALIZING":
			return SeasonState.FINALIZING
		"COMPLETED", "ARCHIVED":
			return SeasonState.COMPLETED_SEASON
	return SeasonState.UPCOMING_SEASON if not upcoming.is_empty() else SeasonState.NO_ACTIVE_SEASON


## Next publicly scheduled season from GET /seasons. DRAFT and CANCELLED are never public, and are
## dropped here as well in case an older server returns them.
static func upcoming_season(seasons: Array, server_time: String) -> Dictionary:
	var now: int = iso_to_unix_ms(server_time)
	var best: Dictionary = {}
	for row: Variant in seasons:
		if not row is Dictionary or str(row.get("status", "")) != "SCHEDULED":
			continue
		var starts: int = iso_to_unix_ms(str(row.get("starts_at", "")))
		if starts <= 0 or (now > 0 and starts <= now):
			continue
		if best.is_empty() or starts < iso_to_unix_ms(str(best.get("starts_at", ""))):
			best = row
	return best


## Unix milliseconds for an ISO-8601 UTC timestamp (with optional fraction / Z); 0 when unreadable.
static func iso_to_unix_ms(iso: String) -> int:
	if iso.length() < 19:
		return 0
	var base: String = iso.substr(0, 19)
	var seconds: int = Time.get_unix_time_from_datetime_string(base)
	if seconds <= 0 and not base.begins_with("1970"):
		return 0
	var millis: int = 0
	if iso.length() > 20 and iso[19] == ".":
		var fraction: String = ""
		for index: int in range(20, iso.length()):
			if not iso[index].is_valid_int():
				break
			fraction += iso[index]
		millis = int((fraction + "000").substr(0, 3))
	return seconds * 1000 + millis


## Remaining time computed from the server's own clock: the offset between server_time and the device
## at the moment the reply arrived is added to the device's monotonic elapsed time since then.
static func remaining_ms(target_iso: String, server_time_iso: String, elapsed_since_reply_ms: int) -> int:
	var target: int = iso_to_unix_ms(target_iso)
	var server: int = iso_to_unix_ms(server_time_iso)
	if target <= 0 or server <= 0:
		return -1
	return maxi(0, target - (server + maxi(0, elapsed_since_reply_ms)))


## "02d : 14h : 32m" (localized unit letters); under a day shows hours, minutes and seconds.
static func format_countdown(ms: int) -> String:
	if ms < 0:
		return DASH
	var total: int = ms / 1000
	var days: int = total / 86400
	var hours: int = (total % 86400) / 3600
	var minutes: int = (total % 3600) / 60
	var seconds: int = total % 60
	if days > 0:
		return TranslationServer.translate("OS34_COUNTDOWN_DHM") % [days, hours, minutes]
	return TranslationServer.translate("OS34_COUNTDOWN_HMS") % [hours, minutes, seconds]


static func league_index(league_id: String) -> int:
	return LEAGUES.find(league_id)


static func league_name(league_id: String) -> String:
	return TranslationServer.translate("OS34_LEAGUE_%s" % (league_id if league_id in LEAGUES else "bronze").to_upper())


## Progress inside the current league as the server reports it; the top league has no next league.
static func league_progress(data: Dictionary, rp_key: String = "rating_points") -> Dictionary:
	var rp: int = int(data.get(rp_key, 0))
	var next_id: Variant = data.get("next_league")
	var has_next: bool = next_id is String and not (next_id as String).is_empty()
	var next_min: int = int(data.get("next_league_min_rp", 0)) if data.get("next_league_min_rp") != null else 0
	return {
		"rp": rp,
		"earned": int(data.get("progress_earned", 0)),
		"required": maxi(1, int(data.get("progress_required", 1))),
		"next": str(next_id) if has_next else "",
		"remaining": maxi(0, next_min - rp) if has_next else 0,
		"max": not has_next,
	}


## Quick stats: zero games is a real 0; accuracy and reaction without any measured game are unknown (—).
static func stat_texts(profile: Dictionary) -> Dictionary:
	var games: int = int(profile.get("total_matches", 0))
	var reaction: Variant = profile.get("average_reaction_ms")
	return {
		"games": str(games),
		"accuracy": DASH if games <= 0 else "%d%%" % roundi(float(profile.get("average_accuracy", 0.0)) * 100.0),
		"reaction": DASH if reaction == null or games <= 0 else TranslationServer.translate("OS34_MS") % int(reaction),
	}


static func rp_change_text(delta: int) -> String:
	return ("+%d RP" % delta) if delta > 0 else ("%d RP" % delta)


static func rp_change_color(delta: int) -> Color:
	if delta > 0:
		return T.MINT
	if delta < 0:
		return T.DANGER
	return T.TEXT_MUTED


## Rating events exist only for server-accepted runs (unverified runs never reach the history), and the
## abandon penalty is its own event kind.
static func history_status_key(item: Dictionary) -> String:
	return "OS34_RUN_ABANDONED" if str(item.get("event_kind", "match")) == "abandon" else "OS34_RUN_COMPLETED"


## Reward card state from /seasons/:id/me. Granting stays on the server; this only reads it.
static func reward_state(entry_league: String, rating: Dictionary, reward: Dictionary, season_status: String) -> RewardState:
	var reward_status: String = str(reward.get("status", ""))
	if reward_status in ["GRANTED", "ACKNOWLEDGED"] and str(reward.get("final_league", "")) == entry_league:
		return RewardState.GRANTED
	if reward_status == "NOT_ELIGIBLE":
		return RewardState.NOT_ELIGIBLE
	var reached: bool = league_index(str(rating.get("current_league", "bronze"))) >= league_index(entry_league)
	if not reached:
		return RewardState.LOCKED
	if not bool(rating.get("eligible", false)):
		return RewardState.LOCKED if season_status == "ACTIVE" else RewardState.NOT_ELIGIBLE
	return RewardState.PENDING if season_status in ["FINALIZING", "COMPLETED"] else RewardState.ELIGIBLE


static func reward_state_key(state: RewardState) -> String:
	return ["OS34_REWARD_LOCKED", "OS34_REWARD_ELIGIBLE", "OS34_REWARD_PENDING", "OS34_REWARD_GRANTED",
		"OS34_REWARD_NOT_ELIGIBLE"][state]


static func error_key(code: String) -> String:
	match code:
		"OFFLINE", "NETWORK_ERROR": return "OS19_OFFLINE"
		"AUTH_REQUIRED", "UNAUTHORIZED": return "OS10_AUTH_REQUIRED"
		"FEATURE_DISABLED": return "OS34_UNAVAILABLE_BODY"
	return "OS19_REQUEST_FAILED"


# ---------------------------------------------------------------------------------------------------------
# Building blocks
# ---------------------------------------------------------------------------------------------------------

## Round back button, centred title, a matching spacer so the title stays centred.
static func header(parent: Container, title_key: String, back: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "PageHeader"
	row.custom_minimum_size.y = T.px(48)
	row.add_theme_constant_override("separation", T.px(6))
	parent.add_child(row)
	row.add_child(ProfileView.circle_button("Back", ArcadeIcons.texture(&"back"), "ACTION_BACK", back, 17,
		Color("#141933", 0.9), Color("#4F7BFF")))
	var title := T.label(row, title_key, 25.0, T.TEXT, 1.0)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(title)
	var spacer := Control.new()
	spacer.custom_minimum_size.x = T.px(T.TOUCH_MIN)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	return row


## Hero banner: art on the left, title + description, large art on the right (cyan→magenta border, rays).
static func hero(node_name: String, left_art: String, title_key: String, body_key: String, right_art: String) -> GradientCard:
	var card := GradientCard.new(T.settings_hero(), Vector4(8, 8, 4, 8))
	card.name = node_name
	card.custom_minimum_size.y = T.px(96)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(8))
	card.content.add_child(row)
	var left := IllustratedIcon.new(left_art, 70, {}, 1.15)
	left.name = "LeftArt"
	row.add_child(left)
	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", T.px(4))
	row.add_child(text)
	var title := T.label(card, title_key, 17.5, T.TEXT, 1.0)
	title.name = "Title"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(title)
	var body := T.label(card, body_key, 11.5, T.TEXT_SECONDARY)
	body.name = "Description"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(body)
	var right := IllustratedIcon.new(right_art, 80, {}, 1.18)
	right.name = "RightArt"
	row.add_child(right)
	right.ready.connect(right.pulse)
	return card


## Big illustrated state card (no season, no history, sign-in, offline…): purple surface and horizon glow.
static func state_card(node_name: String, art_id: String, title_key: String, body_key: String,
		translate_body: bool = true) -> GradientCard:
	var params: Dictionary = {"radius": 16.0, "border_width": 1.3, "fill_a": Color("#1E1546"), "fill_b": Color("#120F2C"),
		"gradient_angle": 1.57, "border_a": Color("#8E5BFF"), "border_b": Color("#B879FF"),
		"glow_color": Color(T.PURPLE, 0.3), "glow_size": 6.0, "spot_a": Color("#A45CFF", 0.42),
		"spot_a_geo": Vector3(0.5, 1.05, 0.55), "spot_b": Color(T.MAGENTA, 0.12),
		"spot_b_geo": Vector3(0.5, 0.35, 0.5), "inner_glow": 0.3}
	var card := GradientCard.new(params, Vector4(16, 14, 16, 16))
	card.name = node_name
	var column := VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(6))
	card.content.add_child(column)
	var stage := HBoxContainer.new()
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.alignment = BoxContainer.ALIGNMENT_CENTER
	stage.add_theme_constant_override("separation", T.px(14))
	column.add_child(stage)
	stage.add_child(_sparkle(12, 0.8))
	var art := IllustratedIcon.new(art_id, 78, {}, 1.0)
	art.name = "StateArt"
	stage.add_child(art)
	stage.add_child(_sparkle(10, 0.6))
	var title := T.label(card, title_key, 22.0, T.TEXT, 1.0)
	title.name = "StateTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(title)
	var body := T.label(card, body_key if translate_body else "", 13.0, T.TEXT_SECONDARY)
	if not translate_body:
		body.text = body_key
	body.name = "StateBody"
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(body)
	var horizon := TextureRect.new()
	horizon.name = "Horizon"
	horizon.texture = T.texture("horizon")
	horizon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	horizon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	horizon.stretch_mode = TextureRect.STRETCH_SCALE
	horizon.custom_minimum_size.y = T.px(16)
	horizon.size_flags_vertical = Control.SIZE_SHRINK_END
	column.add_child(horizon)
	return card


static func _sparkle(edge: float, alpha: float) -> TextureRect:
	var star := T.icon("sparkle", edge)
	star.modulate.a = alpha
	star.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return star


## Equal-width navigation card: big centred illustration, bold title, compact subtitle.
static func nav_card(node_name: String, art_id: String, title_key: String, subtitle_key: String, run: Callable) -> GradientCard:
	var card := GradientCard.new(T.tile_card(Color("#6E47E0"), Color("#9A6BFF"), Color(T.PURPLE, 0.25)), Vector4(6, 9, 6, 9))
	card.name = node_name
	card.custom_minimum_size.y = T.px(94)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(3))
	card.content.add_child(column)
	var art := IllustratedIcon.new(art_id, 36, {}, 1.15)
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(art)
	var title := T.label(card, title_key, 12.5, T.TEXT, 1.0)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(title)
	var subtitle := T.label(card, subtitle_key, 11.0, T.TEXT_SECONDARY)
	subtitle.name = "Subtitle"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(subtitle)
	card.make_pressable(title_key)
	card.pressed.connect(run)
	return card


static func row_of(parent: Container, node_name: String, items: Array, gap: float = 8.0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = node_name
	row.add_theme_constant_override("separation", T.px(gap))
	parent.add_child(row)
	for item: Control in items:
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item.size_flags_stretch_ratio = 1.0
		row.add_child(item)
	return row


## Full-width mint→cyan primary action with a dark play icon and dark text.
static func primary_action(node_name: String, key: String, run: Callable) -> NeonButton:
	var params: Dictionary = T.mint_button()
	params["radius"] = 15.0
	params["fill_a"] = Color("#5CF7C0")
	params["fill_b"] = Color("#2FE3D6")
	var button := NeonButton.new(key, params, 52)
	button.name = node_name
	button.icon = T.texture("play_dark")
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.ready.connect(func() -> void:
		button.add_theme_font_size_override("font_size", T.px(16))
		button.add_theme_font_override("font", T.font(button, 1.0))
		button.set_ink(Color("#0B1A22")), CONNECT_ONE_SHOT)
	button.pressed.connect(run)
	return button


## Compact purple secondary action with its own icon.
static func secondary_action(node_name: String, icon_id: String, key: String, run: Callable) -> NeonButton:
	var button := NeonButton.new(key, {"radius": 13.0, "fill_a": Color("#2A1D5E"), "fill_b": Color("#1B1542"),
		"gradient_angle": 1.2, "border_a": Color("#9A6BFF"), "border_b": Color("#7442E8"),
		"glow_color": Color(T.PURPLE, 0.3), "glow_size": 4.0, "top_highlight": 0.08}, 48)
	button.name = node_name
	button.icon = T.texture(icon_id)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.add_theme_constant_override("icon_max_width", T.px(22))
	button.ready.connect(func() -> void:
		button.add_theme_font_size_override("font_size", T.px(14.5))
		button.add_theme_font_override("font", T.font(button, 0.9))
		button.set_ink(T.TEXT), CONNECT_ONE_SHOT)
	button.pressed.connect(run)
	return button


## Compact statistic: icon, big value, small caption; accent coloured border.
static func stat_card(node_name: String, icon_id: String, value: String, caption_key: String, accent: Color) -> GradientCard:
	var card := GradientCard.new(T.tile_card(accent, accent.darkened(0.25), Color(accent, 0.18)), Vector4(9, 7, 6, 7))
	card.name = node_name
	card.custom_minimum_size.y = T.px(56)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(7))
	card.content.add_child(row)
	var icon := T.icon(icon_id, 26)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 0)
	row.add_child(column)
	var number := T.label(card, value, 19.0, T.TEXT, 1.0)
	number.name = "Value"
	number.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(number)
	var caption := T.label(card, caption_key, 11.0, T.TEXT_SECONDARY)
	caption.name = "Caption"
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(caption)
	return card


## Large league card: dedicated badge, league name, RP, progress, next league and an info button.
static func league_card(league_id: String, progress: Dictionary, info: Callable, caption_key: String = "") -> GradientCard:
	var tone: Color = T.league_color(league_id)
	var params: Dictionary = {"radius": 16.0, "border_width": 1.6, "fill_a": tone.darkened(0.78),
		"fill_b": Color("#120F28"), "gradient_angle": 0.3, "border_a": tone.lightened(0.15), "border_b": tone.darkened(0.2),
		"glow_color": Color(tone, 0.3), "glow_size": 7.0, "spot_a": Color(tone, 0.22),
		"spot_a_geo": Vector3(0.15, 0.5, 0.5), "inner_glow": 0.3}
	var card := GradientCard.new(params, Vector4(10, 10, 12, 10))
	card.name = "LeagueCard"
	card.custom_minimum_size.y = T.px(112)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(12))
	card.content.add_child(row)
	var badge := RankedLeagueBadge.new()
	badge.name = "LeagueBadge"
	badge.league_id = league_id
	badge.custom_minimum_size = Vector2.ONE * T.px(92)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(badge)
	badge.ready.connect(badge.reveal)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(3))
	row.add_child(column)
	if not caption_key.is_empty():
		var caption := T.label(card, caption_key, 11.5, T.TEXT_SECONDARY)
		caption.name = "Caption"
		column.add_child(caption)
	var name_label := T.label(card, "", 21.0, T.TEXT, 1.0)
	name_label.name = "LeagueName"
	name_label.text = TranslationServer.translate("OS34_LEAGUE_NAME") % league_name(league_id)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(name_label)
	var rp := T.label(card, "", 26.0, T.GOLD if league_id == "bronze" else tone.lightened(0.2), 1.0)
	rp.name = "RP"
	rp.text = TranslationServer.translate("OS20_RP_VALUE") % int(progress.get("rp", 0))
	column.add_child(rp)
	var bar := PremiumProgressBar.new(7.0)
	bar.name = "LeagueProgress"
	bar.track = Color("#2A2745")
	bar.colors(tone.darkened(0.1), tone.lightened(0.35))
	column.add_child(bar)
	bar.ready.connect(func() -> void:
		bar.configure(int(progress.get("earned", 0)), int(progress.get("required", 1)), not T.reduced_motion()), CONNECT_ONE_SHOT)
	var foot := HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_theme_constant_override("separation", T.px(4))
	column.add_child(foot)
	var next := T.label(card, "", 12.0, T.TEXT_SECONDARY)
	next.name = "NextLeague"
	next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	next.text = TranslationServer.translate("OS34_MAX_LEAGUE") if bool(progress.get("max", false)) else \
		TranslationServer.translate("OS34_NEXT_LEAGUE") % [league_name(str(progress.get("next", ""))), int(progress.get("remaining", 0))]
	foot.add_child(next)
	if info.is_valid():
		var info_button := ProfileView.circle_button("LeagueInfo", T.texture("rk_info"), "OS34_LEAGUE_INFO", info, 16,
			Color(0, 0, 0, 0), Color(0, 0, 0, 0))
		info_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		foot.add_child(info_button)
	return card


## Grouped panel with an icon + title header and an optional "View All"; returns [card, body].
static func panel(node_name: String, icon_id: String, title_key: String, view_all: Callable = Callable()) -> Array:
	var card := GradientCard.new(T.settings_section(), Vector4(10, 8, 10, 10))
	card.name = node_name
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(6))
	card.content.add_child(column)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", T.px(8))
	column.add_child(head)
	var icon := T.icon(icon_id, 20)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(icon)
	var title := T.label(card, title_key, 16.5, T.TEXT, 1.0)
	title.name = "PanelTitle"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	if view_all.is_valid():
		var link := Button.new()
		link.name = "ViewAll"
		link.text = "OS34_VIEW_ALL"
		link.flat = true
		link.focus_mode = Control.FOCUS_ALL
		link.custom_minimum_size = Vector2(T.px(T.TOUCH_MIN), T.px(T.TOUCH_MIN))
		link.add_theme_font_size_override("font_size", T.px(12.5))
		for state: String in ["", "_hover", "_pressed", "_focus"]:
			link.add_theme_color_override("font%s_color" % state, T.CYAN)
		link.pressed.connect(view_all)
		head.add_child(link)
	var body := VBoxContainer.new()
	body.name = "Body"
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", T.px(6))
	column.add_child(body)
	return [card, body]


## Compact illustrated empty block used inside panels.
static func inset_empty(art_id: String, title_key: String, body_key: String) -> PanelContainer:
	var box := PanelContainer.new()
	box.name = "EmptyHistory"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#110F28")
	style.border_color = Color("#2E2A5A")
	style.set_border_width_all(1)
	style.set_corner_radius_all(T.px(12))
	style.set_content_margin_all(T.px(10))
	box.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(3))
	box.add_child(column)
	var art := T.icon(art_id, 30)
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(art)
	var title := T.label(box, title_key, 13.5, T.TEXT, 0.9)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(title)
	var body := T.label(box, body_key, 11.5, T.TEXT_SECONDARY)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(body)
	return box


## One verified rating event: status icon, score and stats, date and the RP change badge.
static func history_row(item: Dictionary) -> PanelContainer:
	var delta: int = int(item.get("rating_delta", 0))
	var box := PanelContainer.new()
	box.name = "HistoryRow"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#151935")
	style.border_color = Color(rp_change_color(delta), 0.45)
	style.set_border_width_all(1)
	style.set_corner_radius_all(T.px(11))
	style.content_margin_left = T.px(10)
	style.content_margin_right = T.px(10)
	style.content_margin_top = T.px(7)
	style.content_margin_bottom = T.px(7)
	box.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(9))
	box.add_child(row)
	var status_key: String = history_status_key(item)
	var icon := T.icon("controller_mint" if status_key == "OS34_RUN_COMPLETED" else "clock_purple", 24)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var info := VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 0)
	row.add_child(info)
	var correct: int = int(item.get("correct_answers", 0))
	var rounds: int = correct + int(item.get("incorrect_answers", 0)) + int(item.get("timeout_count", 0))
	var headline := T.label(box, "", 13.5, T.TEXT, 0.9)
	headline.name = "Headline"
	headline.text = TranslationServer.translate("OS34_HISTORY_SCORE") % [int(item.get("score", 0)), correct, rounds]
	headline.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(headline)
	var parts := PackedStringArray([TranslationServer.translate(status_key)])
	if rounds > 0:
		parts.append(TranslationServer.translate("OS34_ACCURACY_SHORT") % roundi(100.0 * correct / rounds))
	if item.get("average_reaction_ms") != null:
		parts.append(TranslationServer.translate("OS34_MS") % int(item.get("average_reaction_ms")))
	var stamp: String = str(item.get("created_at", ""))
	if stamp.length() >= 10:
		parts.append(stamp.substr(0, 10))
	var detail := T.label(box, " · ".join(parts), 11.0, T.TEXT_SECONDARY)
	detail.name = "Detail"
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(detail)
	var badge := T.label(box, rp_change_text(delta), 15.0, rp_change_color(delta), 1.0)
	badge.name = "RPChange"
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(badge)
	return box


## Sign-in invitation / offline / error / unavailable notice with optional actions.
static func notice(node_name: String, art_id: String, title_key: String, body_key: String, actions: Array) -> GradientCard:
	var card := state_card(node_name, art_id, title_key, body_key)
	var column := card.content.get_node("Column") as VBoxContainer
	if actions.is_empty():
		return card
	var row := HBoxContainer.new()
	row.name = "Actions"
	row.add_theme_constant_override("separation", T.px(8))
	column.add_child(row)
	for action: Array in actions:
		var button := NeonButton.new(str(action[1]), T.mint_button() if bool(action[3]) else T.purple_button(), 46)
		button.name = str(action[0])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(action[2] as Callable)
		if bool(action[3]):
			button.ready.connect(func() -> void: button.set_ink(Color("#0B1A22")), CONNECT_ONE_SHOT)
		row.add_child(button)
	return card


## Skeleton placeholders while the first reply is pending: never shows zeros that are not real.
static func skeleton(parent: Container, heights: Array) -> void:
	for height: float in heights:
		var block := PanelContainer.new()
		block.name = "Skeleton"
		block.mouse_filter = Control.MOUSE_FILTER_IGNORE
		block.custom_minimum_size.y = T.px(height)
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#171B36")
		style.border_color = Color("#262B52")
		style.set_border_width_all(1)
		style.set_corner_radius_all(T.px(15))
		block.add_theme_stylebox_override("panel", style)
		parent.add_child(block)
		if not T.reduced_motion():
			var tween := block.create_tween().set_loops()
			tween.tween_property(block, "modulate:a", 0.55, 0.6).set_trans(Tween.TRANS_SINE)
			tween.tween_property(block, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)


## Text line helper for cards built by the screens.
static func line(parent: Container, host: Control, text: String, logical: float, color: Color = T.TEXT_SECONDARY,
		weight: float = 0.0, translate: bool = true) -> Label:
	var item := T.label(host, text if translate else "", logical, color, weight)
	if not translate:
		item.text = text
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(item)
	return item
