class_name ProfileView
extends RefCounted

## OS-33 Player Profile: header, hero (hex avatar, level/streak, XP, crown), quick navigation cards,
## Quick Stats, achievement showcase, Edit Profile and the guest/account card.
## Presentation only: every number comes from PlayerProgression, CosmeticService and OnlineService.

const T = preload("res://ui/design_system/arena_premium_theme.gd")

## One distinct badge symbol per achievement category.
const BADGE_SYMBOLS: Dictionary[String, String] = {
	"first_steps": "ach_star", "reflex_mastery": "ach_bolt", "correct_streaks": "ach_target",
	"classic_mastery": "ach_trophy", "mode_exploration": "ach_compass", "duration_mastery": "ach_stopwatch",
	"daily_challenges": "ach_calendar", "weekly_challenges": "ach_shield", "player_progression": "ach_crown",
	"playing_consistency": "ach_flame",
}
## [profile counter or "total_xp", icon, label key]
const QUICK_STATS: Array[Array] = [
	["total_successful_rounds", "trophy_gold", "OS33_STAT_CORRECT"],
	["total_completed_runs", "target_pink", "OS33_STAT_GAMES"],
	["longest_correct_streak", "bolt_yellow", "OS33_STAT_BEST_STREAK"],
	["total_xp", "star_gold", "OS33_STAT_TOTAL_XP"],
]
const SHOWCASE_SIZE: int = 5


## Recently unlocked first (up to four), then the locked achievements closest to completion.
static func showcase(achievements: Array[Dictionary], count: int = SHOWCASE_SIZE) -> Array[Dictionary]:
	var unlocked: Array[Dictionary] = achievements.filter(func(item: Dictionary) -> bool:
		return int(item["unlocked_at"]) > 0)
	unlocked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["unlocked_at"]) > int(b["unlocked_at"]))
	var locked: Array[Dictionary] = achievements.filter(func(item: Dictionary) -> bool:
		return int(item["unlocked_at"]) <= 0)
	locked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _ratio(a) > _ratio(b) or (_ratio(a) == _ratio(b) and int(a["target"]) < int(b["target"])))
	var picked: Array[Dictionary] = unlocked.slice(0, mini(unlocked.size(), count - 1 if locked.size() > 0 else count))
	for item: Dictionary in locked:
		if picked.size() >= count:
			break
		picked.append(item)
	for item: Dictionary in unlocked.slice(picked.size()):
		if picked.size() >= count:
			break
		if not picked.has(item):
			picked.append(item)
	return picked


static func _ratio(item: Dictionary) -> float:
	return float(item["progress"]) / maxf(1.0, float(item["target"]))


static func quick_stat_value(profile: Dictionary, key: String) -> int:
	return int(profile.get(key, 0))


## Title centred; circular Settings on the right; Back only when Profile was opened as a secondary page.
static func header(parent: Container, back: Callable, show_back: bool) -> Control:
	var row := HBoxContainer.new()
	row.name = "PageHeader"
	row.custom_minimum_size.y = T.px(46)
	row.add_theme_constant_override("separation", T.px(6))
	parent.add_child(row)
	if show_back:
		row.add_child(circle_button("Back", ArcadeIcons.texture(&"back"), "ACTION_BACK", back, 16))
	else:
		var spacer := Control.new()
		spacer.custom_minimum_size.x = T.px(T.TOUCH_MIN)
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(spacer)
	var title := T.label(row, "OS33_PLAYER_PROFILE", 22.0, T.TEXT, 1.0)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(title)
	row.add_child(circle_button("Settings", T.texture("settings_button"), "ACTION_SETTINGS", SceneRouter.settings, 20,
		Color("#2A1D5C"), Color("#8B5CFF")))
	return row


static func circle_button(node_name: String, icon: Texture2D, key: String, run: Callable, icon_edge: float,
		fill: Color = Color("#1A1F3D", 0.85), border: Color = Color("#3A4275")) -> Button:
	var button := Button.new()
	button.name = node_name
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = Vector2.ONE * T.px(T.TOUCH_MIN)
	button.tooltip_text = key
	button.accessibility_name = TranslationServer.translate(key)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"]:
		var circle := StyleBoxFlat.new()
		circle.bg_color = fill if state in [&"normal", &"disabled"] else fill.lightened(0.12)
		circle.border_color = border if state != &"focus" else T.CYAN
		circle.set_border_width_all(2)
		circle.set_corner_radius_all(T.px(22))
		circle.set_expand_margin_all(-T.px(4))
		circle.shadow_color = Color(border, 0.35)
		circle.shadow_size = T.px(3)
		button.add_theme_stylebox_override(state, circle)
	button.icon = icon
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("icon_max_width", T.px(icon_edge))
	button.pressed.connect(run)
	return button


## Hero: cyan-left/magenta-right border, diagonal rays, hex avatar with edit badge, crown on the right.
static func hero(body: Container, profile: Dictionary, level: Dictionary, edit: Callable) -> PremiumProgressBar:
	var card := GradientCard.new({"radius": T.RADIUS_HERO, "border_width": 1.6, "fill_a": Color("#221A5C"),
		"fill_b": Color("#170F3A"), "gradient_angle": 0.0, "border_a": Color("#2FE6F0"),
		"border_b": Color("#E05BF0"), "glow_color": Color(T.PURPLE, 0.5), "glow_size": 10.0,
		"spot_a": Color(T.CYAN, 0.14), "spot_a_geo": Vector3(0.08, 0.9, 0.6), "spot_b": Color(T.MAGENTA, 0.28),
		"spot_b_geo": Vector3(0.92, 0.25, 0.55), "rays": 0.12, "inner_glow": 0.38}, Vector4(12, 10, 6, 10))
	card.name = "ProfileHero"
	card.custom_minimum_size.y = T.px(112)
	body.add_child(card)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(12))
	card.content.add_child(row)
	row.add_child(avatar_frame(CosmeticService.loadout.avatar_id, CosmeticService.loadout.frame_id, 90, edit))
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_stretch_ratio = 2.6
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(7))
	row.add_child(column)
	var identity := HBoxContainer.new()
	identity.name = "Identity"
	identity.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(identity)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", T.px(6))
	identity.add_child(lines)
	var display_name: String = profile["display_name"]
	if display_name.is_empty():
		display_name = OnlineService.account_name()
	var title := T.label(card, display_name if not display_name.is_empty() else "OS30_LOCAL_PLAYER", 20.0, T.TEXT, 1.0)
	title.name = "DisplayName"
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED if not display_name.is_empty() \
		else Node.AUTO_TRANSLATE_MODE_ALWAYS
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lines.add_child(title)
	var pills := HBoxContainer.new()
	pills.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pills.add_theme_constant_override("separation", T.px(7))
	lines.add_child(pills)
	var level_pill := StatusPill.new(TranslationServer.translate("PROG_LEVEL") % int(level["level"]),
		Color("#14275A"), Color("#3F7BFF"), Color("#CFE0FF"), 11.0)
	level_pill.name = "LevelBadge"
	pills.add_child(level_pill)
	var streak_pill := StatusPill.new(
		TranslationServer.translate("PROG_STREAK_DAYS") % int(profile["current_daily_streak"]),
		Color("#3A2410"), Color("#E9B94A"), Color("#FFD34D"), 11.0, "flame")
	streak_pill.name = "StreakBadge"
	pills.add_child(streak_pill)
	# Decorative only: it never implies an earned rank.
	var crown := IllustratedIcon.new("crown_hero", 70, {}, 1.3)
	crown.name = "Crown"
	crown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crown.custom_minimum_size = Vector2(T.px(78), T.px(60))
	identity.add_child(crown)
	var xp_row := HBoxContainer.new()
	xp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(xp_row)
	var total := T.label(card, TranslationServer.translate("PROG_XP_TOTAL") % int(level["total_xp"]), 12.0, T.TEXT, 0.85)
	total.name = "XpTotal"
	total.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	total.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	total.clip_text = true
	xp_row.add_child(total)
	var remaining_text: String = TranslationServer.translate("PROG_XP_REMAINING") % int(level["remaining"]) \
		if int(level["required"]) > 0 else TranslationServer.translate("PROG_LEVEL_MAX")
	var remaining := T.label(card, remaining_text, 10.0, T.TEXT_SECONDARY)
	remaining.name = "XpRemaining"
	remaining.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	remaining.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	remaining.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	remaining.clip_text = true
	xp_row.add_child(remaining)
	var meter := PremiumProgressBar.new(8.0)
	meter.name = "XpMeter"
	meter.track = Color("#2A1F5E")
	meter.colors(Color("#22E6EF"), Color("#21F2CC"))
	# Per-level progress (earned inside the current level), never lifetime XP / next threshold.
	if int(level["required"]) > 0:
		meter.configure(int(level["earned"]), int(level["required"]))
	else:
		meter.configure(1, 1)
	column.add_child(meter)
	return meter


## Hexagonal layered frame around the equipped avatar, clipped to the inner hex; edit badge bottom-right.
static func avatar_frame(avatar_id: String, frame_id: String, edge: float, edit: Callable = Callable()) -> Control:
	var holder := Control.new()
	holder.name = "AvatarFrame"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.custom_minimum_size = Vector2(T.px(edge * 0.9), T.px(edge))
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var mask := TextureRect.new()
	mask.name = "Mask"
	mask.texture = T.texture("avatar_inner_hex")
	mask.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mask.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(mask)
	mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var portrait := TextureRect.new()
	portrait.name = "Portrait"
	portrait.texture = ProgressionDashboardView.avatar_texture(avatar_id)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.add_child(portrait)
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var neon := TextureRect.new()
	neon.name = "NeonFrame"
	neon.texture = T.texture("avatar_frame_hex")
	neon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	neon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	neon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(neon)
	neon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not frame_id.is_empty() and frame_id != "frame_default":
		var path: String = ShopProductIcons.cosmetic_path(frame_id)
		if ResourceLoader.exists(path):
			var equipped := TextureRect.new()
			equipped.name = "EquippedFrame"
			equipped.texture = ShopProductIcons.texture_for(path)
			equipped.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			equipped.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			equipped.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.add_child(equipped)
			equipped.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if edit.is_valid():
		var badge := Button.new()
		badge.name = "EditAvatar"
		badge.tooltip_text = "PROG_EDIT_PROFILE"
		badge.accessibility_name = TranslationServer.translate("PROG_EDIT_PROFILE")
		badge.icon = T.texture("pencil")
		badge.expand_icon = true
		badge.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.add_theme_constant_override("icon_max_width", T.px(13))
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
			var circle := StyleBoxFlat.new()
			circle.bg_color = Color("#2A1D5C") if state == &"normal" else Color("#3A2A78")
			circle.border_color = Color("#B879FF") if state != &"focus" else T.CYAN
			circle.set_border_width_all(2)
			circle.set_corner_radius_all(T.px(16))
			# The visible badge is 28 pt; the transparent margin keeps a 44 pt touch target.
			circle.set_expand_margin_all(-T.px(8))
			badge.add_theme_stylebox_override(state, circle)
		holder.add_child(badge)
		badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		badge.offset_left = -T.px(36)
		badge.offset_top = -T.px(36)
		badge.offset_right = T.px(8)
		badge.offset_bottom = T.px(8)
		badge.pressed.connect(edit)
	return holder


## Three equal cards: Statistics (blue), Customize (magenta), Settings (mint).
static func quick_actions(body: Container) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "QuickActions"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(9))
	body.add_child(row)
	_quick_card(row, "Statistics", "stats_blue", "STATISTICS", "OS33_RECORDS_STATS",
		[Color("#1A2560"), Color("#121838"), Color("#4B7BFF"), Color("#8B5CFF")], SceneRouter.statistics)
	_quick_card(row, "Customize", "palette_gold", "COS_CUSTOMIZATION_TITLE", "OS33_AVATAR_COSMETICS",
		[Color("#2C1658"), Color("#170F38"), Color("#B65CFF"), Color("#E05BF0")], SceneRouter.customization)
	_quick_card(row, "Settings", "gear_mint", "ACTION_SETTINGS", "OS33_GAME_ACCOUNT",
		[Color("#0F3236"), Color("#0D1A2A"), Color("#2FF0D0"), Color("#21C8B8")], SceneRouter.settings)
	return row


static func _quick_card(row: HBoxContainer, node_name: String, icon_id: String, title_key: String, subtitle_key: String,
		tones: Array, run: Callable) -> GradientCard:
	var card := GradientCard.new({"radius": T.RADIUS_CARD, "border_width": 1.3, "fill_a": tones[0],
		"fill_b": tones[1], "gradient_angle": 1.2, "border_a": tones[2], "border_b": tones[3],
		"glow_color": Color(tones[2], 0.30), "glow_size": 6.0, "inner_glow": 0.3,
		"spot_a": Color(tones[2], 0.16), "spot_a_geo": Vector3(0.5, 0.0, 0.7)}, Vector4(6, 9, 6, 9))
	card.name = node_name
	card.custom_minimum_size.y = T.px(84)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(3))
	card.content.add_child(column)
	var icon := IllustratedIcon.new(icon_id, 30)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(icon)
	var title := T.label(card, title_key, 14.0, T.TEXT, 1.0)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(title)
	var subtitle := T.label(card, subtitle_key, 9.5, T.TEXT_SECONDARY)
	subtitle.name = "Subtitle"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(subtitle)
	card.make_pressable(title_key, T.RADIUS_CARD)
	card.pressed.connect(run)
	return card


static func _panel(body: Container, node_name: String, icon_id: String, title_key: String, tones: Array) -> Array:
	var card := GradientCard.new({"radius": T.RADIUS_CARD, "border_width": 1.2, "fill_a": Color("#1B1B48"),
		"fill_b": Color("#121334"), "gradient_angle": 1.2, "border_a": tones[0], "border_b": tones[1],
		"glow_color": Color(tones[1], 0.24), "glow_size": 5.0, "inner_glow": 0.22}, Vector4(10, 8, 10, 10))
	card.name = node_name
	body.add_child(card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(7))
	card.content.add_child(column)
	var heading := HBoxContainer.new()
	heading.name = "Heading"
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", T.px(8))
	column.add_child(heading)
	heading.add_child(T.icon(icon_id, 19))
	var title := T.label(card, title_key, 16.0, T.TEXT, 1.0)
	title.name = "Title"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	return [card, column, heading]


## Four compact tiles from real profile counters; a 2x2 grid when four columns would not fit.
static func quick_stats(body: Container, profile: Dictionary) -> GridContainer:
	var parts: Array = _panel(body, "QuickStats", "stats_header", "OS33_QUICK_STATS",
		[Color("#5A4BD0"), Color("#8B42FF")])
	var grid := GridContainer.new()
	grid.name = "StatTiles"
	grid.columns = 4
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", T.px(7))
	grid.add_theme_constant_override("v_separation", T.px(7))
	(parts[1] as VBoxContainer).add_child(grid)
	for stat: Array in QUICK_STATS:
		var tile := GradientCard.new({"radius": 11.0, "border_width": 1.0, "fill_a": Color("#1E1D4E"),
			"fill_b": Color("#16173C"), "gradient_angle": 1.4, "border_a": Color("#3D3A86"),
			"border_b": Color("#4A3A9A"), "inner_glow": 0.15}, Vector4(4, 6, 4, 6))
		tile.name = "Stat_" + String(stat[0])
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(tile)
		var column := VBoxContainer.new()
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_theme_constant_override("separation", T.px(2))
		tile.content.add_child(column)
		var top := HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.alignment = BoxContainer.ALIGNMENT_CENTER
		top.add_theme_constant_override("separation", T.px(5))
		column.add_child(top)
		top.add_child(T.icon(stat[1], 18))
		var value := T.label(tile, str(quick_stat_value(profile, stat[0])), 17.0, T.TEXT, 1.0)
		value.name = "Value"
		value.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		top.add_child(value)
		var caption := T.label(tile, stat[2], 9.5, T.TEXT_SECONDARY)
		caption.name = "Caption"
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(caption)
	return grid


## Up to five hex badges inside an inner tray; View All opens the Achievements page.
static func achievements(body: Container, items: Array[Dictionary], inspect: Callable) -> HBoxContainer:
	var parts: Array = _panel(body, "Achievements", "medal_gold", "OS30_ACHIEVEMENTS",
		[Color("#7442E8"), Color("#B65CFF")])
	var heading: HBoxContainer = parts[2]
	var view_all := Button.new()
	view_all.name = "ViewAll"
	view_all.text = "OS33_VIEW_ALL"
	view_all.flat = true
	view_all.icon = T.texture("chevron")
	view_all.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	view_all.expand_icon = false
	view_all.custom_minimum_size = Vector2(T.px(T.TOUCH_MIN), T.px(T.TOUCH_MIN))
	view_all.add_theme_constant_override("icon_max_width", T.px(12))
	view_all.add_theme_font_size_override("font_size", T.px(11.5))
	for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
		view_all.add_theme_color_override("font%s_color" % state, Color("#6FA8FF"))
	view_all.add_theme_color_override("icon_normal_color", Color("#6FA8FF"))
	view_all.pressed.connect(SceneRouter.progression.bind(&"achievements"))
	heading.add_child(view_all)
	var tray := GradientCard.new({"radius": 11.0, "border_width": 1.0, "fill_a": Color("#17163E"),
		"fill_b": Color("#131236"), "border_a": Color("#2E2C66"), "border_b": Color("#2E2C66"),
		"inner_glow": 0.1}, Vector4(4, 6, 4, 6))
	tray.name = "BadgeTray"
	(parts[1] as VBoxContainer).add_child(tray)
	var row := HBoxContainer.new()
	row.name = "Badges"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", T.px(4))
	tray.content.add_child(row)
	for index: int in items.size():
		row.add_child(badge(items[index], inspect, index))
	return row


static func badge(item: Dictionary, inspect: Callable, index: int = 0) -> Button:
	var unlocked: bool = int(item["unlocked_at"]) > 0
	var button := Button.new()
	button.name = "Badge_" + String(item["id"])
	button.flat = true
	button.focus_mode = Control.FOCUS_ALL
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(T.px(T.TOUCH_MIN), T.px(50))
	button.tooltip_text = String(item["title_key"])
	button.accessibility_name = TranslationServer.translate(String(item["title_key"])) + ", " + \
		TranslationServer.translate("OS33_UNLOCKED" if unlocked else "OS33_LOCKED")
	button.set_meta("unlocked", unlocked)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = T.CYAN
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(T.px(10))
	button.add_theme_stylebox_override(&"focus", focus)
	var frame := TextureRect.new()
	frame.name = "Frame"
	frame.texture = T.texture("badge_frame" if unlocked else "badge_frame_locked")
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var symbol := TextureRect.new()
	symbol.name = "Symbol"
	symbol.texture = T.texture("ach_lock" if not unlocked else symbol_for(item))
	symbol.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	symbol.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	symbol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(symbol)
	symbol.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	symbol.anchor_left = 0.5
	symbol.anchor_right = 0.5
	symbol.anchor_top = 0.5
	symbol.anchor_bottom = 0.5
	var half: int = T.px(11)
	symbol.offset_left = -half
	symbol.offset_right = half
	symbol.offset_top = -half
	symbol.offset_bottom = half
	button.pressed.connect(inspect.bind(item))
	if unlocked and not T.reduced_motion():
		# Staggered reveal, 180 ms per badge; purely visual.
		button.modulate.a = 0.0
		button.create_tween().tween_property(button, "modulate:a", 1.0, 0.18).set_delay(0.04 * index)
	return button


static func symbol_for(item: Dictionary) -> String:
	return BADGE_SYMBOLS.get(String(item.get("category", "")), "ach_star")


static func edit_button(body: Container, run: Callable) -> NeonButton:
	var edit := NeonButton.new("", {"fill_a": Color("#2A1D5C"), "fill_b": Color("#1E1546"),
		"gradient_angle": 0.0, "border_a": Color("#9A5BFF"), "border_b": Color("#B879FF"),
		"glow_color": Color(T.PURPLE, 0.32), "glow_size": 5.0, "top_highlight": 0.08, "radius": 14.0}, 46)
	edit.name = "EditProfile"
	edit.tooltip_text = "PROG_EDIT_PROFILE"
	edit.accessibility_name = TranslationServer.translate("PROG_EDIT_PROFILE")
	edit.pressed.connect(run)
	body.add_child(edit)
	# Pencil sits right before the centred title, as in the reference.
	var face := HBoxContainer.new()
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.alignment = BoxContainer.ALIGNMENT_CENTER
	face.add_theme_constant_override("separation", T.px(8))
	edit.add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	face.add_child(T.icon("pencil", 18))
	var caption := T.label(edit, "PROG_EDIT_PROFILE", 14.5, T.TEXT, 0.9)
	caption.name = "Caption"
	face.add_child(caption)
	return edit


## Guest: compact invitation (OS-28 sign-in / register or guest upgrade). Signed in: real account + sync status.
static func account_card(body: Container) -> GradientCard:
	var card := GradientCard.new(T.settings_section(), Vector4(12, 10, 12, 10))
	card.name = "AccountCard"
	body.add_child(card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(8))
	card.content.add_child(column)
	var signed_in: bool = not OnlineService.player.is_empty() and not OnlineService.is_guest_session()
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", T.px(10))
	column.add_child(top)
	top.add_child(T.icon("cloud_check" if signed_in else "avatar_guest", 26))
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(lines)
	var status := T.label(card, SettingsScreen.account_summary(), 14.0, T.TEXT, 0.9)
	status.name = "AccountStatus"
	status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(status)
	if signed_in:
		var presentation: Array = SettingsScreen.sync_presentation()
		var sync := T.label(card, TranslationServer.translate("OS10_CLOUD_SYNC") + ": " +
			TranslationServer.translate(String(presentation[0])), 12.0, presentation[1])
		sync.name = "SyncStatus"
		sync.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		sync.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lines.add_child(sync)
		return card
	var invite := T.label(card, "OS33_SAVE_PROGRESS", 12.0, T.TEXT_SECONDARY)
	invite.name = "Invite"
	invite.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(invite)
	var available: bool = OnlineService.configured() and OnlineService.enabled("FEATURE_ONLINE_AUTH") \
		and OnlineService.enabled("FEATURE_USERNAME_AUTH")
	var upgrade: bool = OnlineService.is_guest_session() and OnlineService.enabled("FEATURE_GUEST_ACCOUNT_UPGRADE")
	var actions := HBoxContainer.new()
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_theme_constant_override("separation", T.px(8))
	column.add_child(actions)
	var sign_in := NeonButton.new("OS28_SIGN_IN", {"fill_a": Color("#1A1F3D"), "fill_b": Color("#161A36"),
		"border_a": T.CYAN, "border_b": Color("#3D8BFF"), "glow_size": 0.0, "top_highlight": 0.0}, 44)
	sign_in.name = "SignIn"
	sign_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sign_in.disabled = not available
	sign_in.pressed.connect(SceneRouter.auth.bind(&"sign_in"))
	actions.add_child(sign_in)
	var create := NeonButton.new("OS28_CREATE_ACCOUNT", T.purple_button(), 44)
	create.name = "CreateAccount"
	create.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create.disabled = not available
	create.pressed.connect(SceneRouter.auth.bind(&"upgrade" if upgrade else &"register"))
	actions.add_child(create)
	return card
