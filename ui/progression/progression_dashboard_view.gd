class_name ProgressionDashboardView
extends RefCounted

## OS-30 Player Progression dashboard: profile hero, Daily Challenge hero, five destination rows.
## Presentation only: every number comes from PlayerProgression / CosmeticService.

const T = preload("res://ui/design_system/arena_premium_theme.gd")


static func claimable_rewards(ledger: Dictionary) -> int:
	var ready: int = 0
	for id: Variant in ledger:
		if ledger[id] is Dictionary and int((ledger[id] as Dictionary).get("claimed_at", 0)) <= 0:
			ready += 1
	return ready


## Per-level XP copy; `level_progress()` already measures inside the current level.
static func xp_copy(level: Dictionary) -> Dictionary:
	var required: int = int(level["required"])
	if required <= 0:
		return {"progress": TranslationServer.translate("PROG_LEVEL_MAX"), "remaining": ""}
	return {
		"progress": TranslationServer.translate("OS30_XP_PROGRESS").format(
			{"earned": int(level["earned"]), "required": required}),
		"remaining": TranslationServer.translate("OS30_XP_TO_LEVEL").format(
			{"xp": int(level["remaining"]), "level": int(level["level"]) + 1}),
	}


static func avatar_texture(avatar_id: String) -> Texture2D:
	# The default local player shows the OS-33 hooded avatar; any owned avatar shows its own art.
	if avatar_id.is_empty() or avatar_id == "avatar_default":
		return T.texture("hooded_avatar")
	var path: String = ShopProductIcons.cosmetic_path(avatar_id)
	return ShopProductIcons.texture_for(path) if ResourceLoader.exists(path) else T.texture("hooded_avatar")


static func header(parent: Container, back: Callable, title_key: String = "OS30_PROGRESSION_TITLE",
		back_key: String = "ACTION_MENU") -> Control:
	var row := HBoxContainer.new()
	row.name = "PageHeader"
	row.custom_minimum_size.y = T.px(44)
	row.add_theme_constant_override("separation", T.px(6))
	parent.add_child(row)
	var back_button := Button.new()
	back_button.name = "Back"
	back_button.focus_mode = Control.FOCUS_ALL
	back_button.custom_minimum_size = Vector2.ONE * T.px(T.TOUCH_MIN)
	back_button.tooltip_text = back_key
	back_button.accessibility_name = TranslationServer.translate(back_key)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"]:
		var circle := StyleBoxFlat.new()
		circle.bg_color = Color("#1A1F3D", 0.85) if state in [&"normal", &"disabled"] else Color("#262C55")
		circle.border_color = Color("#3A4275") if state != &"focus" else T.CYAN
		circle.set_border_width_all(2)
		circle.set_corner_radius_all(T.px(22))
		circle.set_expand_margin_all(-T.px(5))
		back_button.add_theme_stylebox_override(state, circle)
	back_button.icon = ArcadeIcons.texture(&"back")
	back_button.expand_icon = true
	back_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	back_button.add_theme_constant_override("icon_max_width", T.px(16))
	back_button.pressed.connect(back)
	row.add_child(back_button)
	var title := T.label(row, title_key, T.FONT_SCREEN_TITLE, T.TEXT, 0.95)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(title)
	var balance := Control.new()
	balance.custom_minimum_size.x = T.px(T.TOUCH_MIN)
	balance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(balance)
	return row


## Returns the XP meter so the screen can keep animating level gains.
static func build(body: VBoxContainer) -> PremiumProgressBar:
	var domain: PlayerProgression = ProgressionService.progression
	var meter: PremiumProgressBar = profile_hero(body, domain.data["profile"], domain.level_progress())
	daily_hero(body)
	var missions: Array[Dictionary] = domain.daily_missions()
	destination_row(body, "mission_target", "OS30_DAILY_MISSIONS", _done(missions), missions.size(),
		Color("#7FD6F5"), [Color("#2BB8D6"), Color("#3B82F6")], Color("#6E3FC9"), &"missions")
	var weekly: Array[Dictionary] = domain.weekly_objectives()
	destination_row(body, "weekly_calendar", "OS30_WEEKLY", _done(weekly), weekly.size(),
		Color("#7FD6F5"), [Color("#8B42FF"), Color("#B879FF")], Color("#7B4BE0"), &"weekly")
	var achievements: Array[Dictionary] = domain.achievements()
	var unlocked: int = achievements.filter(func(item: Dictionary) -> bool: return int(item["unlocked_at"]) > 0).size()
	destination_row(body, "leaderboard_trophy", "OS30_ACHIEVEMENTS", unlocked, achievements.size(),
		T.GOLD, [Color("#FFB21E"), T.GOLD], Color("#8A6B3A"), &"achievements")
	var ready: int = claimable_rewards(domain.data["reward_ledger"])
	destination_row(body, "reward_chest", "OS30_REWARDS", -1, ready, T.GOLD, [], Color("#8B42FF"), &"rewards")
	destination_row(body, "profile_icon", "OS30_PLAYER_PROFILE", -1, 0, T.CYAN, [], Color("#27B9C9"), &"profile")
	return meter


static func _done(objectives: Array[Dictionary]) -> int:
	return objectives.filter(func(item: Dictionary) -> bool: return item["completed"]).size()


static func profile_hero(body: VBoxContainer, profile: Dictionary, level: Dictionary) -> PremiumProgressBar:
	var card := GradientCard.new(T.profile_hero(), Vector4(12, 12, 14, 12))
	card.name = "ProfileHero"
	card.custom_minimum_size.y = T.px(112)
	body.add_child(card)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(12))
	card.content.add_child(row)
	row.add_child(_avatar(CosmeticService.loadout.avatar_id, CosmeticService.loadout.frame_id))
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(6))
	row.add_child(column)
	var name_row := HBoxContainer.new()
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_theme_constant_override("separation", T.px(8))
	column.add_child(name_row)
	var display_name: String = profile["display_name"]
	if display_name.is_empty():
		display_name = OnlineService.account_name()
	var title := T.label(card, display_name if not display_name.is_empty() else "OS30_LOCAL_PLAYER", 20.0, T.TEXT, 1.0)
	title.name = "DisplayName"
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED if not display_name.is_empty() \
		else Node.AUTO_TRANSLATE_MODE_ALWAYS
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	# Shrink-begin labels with ellipsis collapse to zero; size to the text, capped for long names.
	var name_font: Font = title.get_theme_font("font")
	title.custom_minimum_size.x = minf(T.px(176), name_font.get_string_size(
		TranslationServer.translate(title.text) if display_name.is_empty() else display_name,
		HORIZONTAL_ALIGNMENT_LEFT, -1, T.px(20)).x + 2.0)
	name_row.add_child(title)
	var edit := IllustratedIcon.new("edit", 22, {"radius": 7.0, "border_width": 1.0,
		"fill_a": Color("#232A55"), "fill_b": Color("#1A1F45"), "border_a": Color("#4A55A0"),
		"border_b": Color("#4A55A0"), "inner_glow": 0.1}, 0.7)
	edit.name = "EditProfile"
	name_row.add_child(edit)
	var pills := HBoxContainer.new()
	pills.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pills.add_theme_constant_override("separation", T.px(8))
	column.add_child(pills)
	var level_pill := StatusPill.new(TranslationServer.translate("PROG_LEVEL") % int(level["level"]),
		Color("#14275A"), Color("#3F7BFF"), Color("#CFE0FF"), 12.0)
	level_pill.name = "LevelPill"
	pills.add_child(level_pill)
	var streak_pill := StatusPill.new(
		TranslationServer.translate("PROG_STREAK_DAYS") % int(profile["current_daily_streak"]),
		Color("#3A2410"), Color("#E9B94A"), Color("#FFD34D"), 12.0, "flame")
	streak_pill.name = "StreakPill"
	pills.add_child(streak_pill)
	var copy: Dictionary = xp_copy(level)
	var xp_row := HBoxContainer.new()
	xp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(xp_row)
	var progress := T.label(card, copy["progress"], 13.0, T.TEXT, 0.7)
	progress.name = "XpProgress"
	progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xp_row.add_child(progress)
	var remaining := T.label(card, copy["remaining"], 11.5, T.TEXT_SECONDARY)
	remaining.name = "XpRemaining"
	xp_row.add_child(remaining)
	var meter := PremiumProgressBar.new(7.0)
	meter.name = "XpMeter"
	meter.configure(int(level["earned"]), maxi(1, int(level["required"])))
	if int(level["required"]) <= 0:
		meter.configure(1, 1)
	column.add_child(meter)
	card.make_pressable("PROG_PROFILE", T.RADIUS_HERO)
	card.pressed.connect(SceneRouter.profile.bind(true))
	return meter


static func _avatar(avatar_id: String, frame_id: String) -> Control:
	var holder := Control.new()
	holder.name = "Avatar"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.custom_minimum_size = Vector2.ONE * T.px(84)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var glow := PremiumSurface.new({"radius": 30.0, "border_width": 0.0, "fill_a": Color(0, 0, 0, 0),
		"fill_b": Color(0, 0, 0, 0), "border_a": Color.TRANSPARENT, "border_b": Color.TRANSPARENT,
		"glow_color": Color(T.CYAN, 0.35), "glow_size": 10.0, "inner_glow": 0.0})
	holder.add_child(glow)
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var portrait := TextureRect.new()
	portrait.name = "Portrait"
	portrait.texture = avatar_texture(avatar_id)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(portrait)
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "top"]:
		portrait.set("offset_" + side, T.px(6))
	for side: String in ["right", "bottom"]:
		portrait.set("offset_" + side, -T.px(6))
	if not frame_id.is_empty() and frame_id != "frame_default":
		var path: String = "res://assets/cosmetics/icons/%s.svg" % frame_id
		if ResourceLoader.exists(path):
			var equipped := TextureRect.new()
			equipped.name = "EquippedFrame"
			equipped.texture = load(path) as Texture2D
			equipped.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			equipped.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			equipped.mouse_filter = Control.MOUSE_FILTER_IGNORE
			portrait.add_child(equipped)
			equipped.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := TextureRect.new()
	frame.name = "NeonFrame"
	frame.texture = T.texture("avatar_frame_octagon")
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return holder


static func daily_hero(body: VBoxContainer) -> void:
	var card := GradientCard.new(T.daily_hero(), Vector4(12, 9, 6, 9))
	card.name = "DailyHero"
	card.custom_minimum_size.y = T.px(118)
	body.add_child(card)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(4))
	card.content.add_child(row)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(5))
	row.add_child(column)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", T.px(10))
	column.add_child(heading)
	heading.add_child(IllustratedIcon.new("calendar_cyan", 32,
		T.icon_tile(Color("#12434B"), Color(T.CYAN, 0.2)), 0.78))
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation", T.px(2))
	heading.add_child(lines)
	var title := T.label(card, "OS30_DAILY", 19.0, T.TEXT, 1.0)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lines.add_child(title)
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	var rules := T.label(card, TranslationServer.translate("PROG_DAILY_RULES") % DailyChallenge.ROUND_COUNT,
		11.0, Color("#CFE7EC"))
	rules.name = "Rules"
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rules.max_lines_visible = 3
	column.add_child(rules)
	var open := NeonButton.new("OS30_OPEN_CHALLENGE", T.mint_button(), 34)
	open.name = "OpenChallenge"
	open.icon = T.texture("play_solid")
	open.set_ink(Color("#062A26"))
	open.pressed.connect(SceneRouter.progression.bind(&"daily"))
	column.add_child(open)
	var target := IllustratedIcon.new("target_hero", 96, {}, 1.18)
	target.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(target)
	target.pulse()


## Destination row; `progress < 0` hides counter + bar. Rewards uses `target` as its real claimable count.
static func destination_row(body: VBoxContainer, icon_id: String, key: String, progress: int, target: int,
		tone: Color, bar: Array, border: Color, page: StringName) -> GradientCard:
	var card := GradientCard.new(T.list_row(Color("#3A4690"), border), Vector4(10, 5, 12, 5))
	card.name = "Row_" + String(page)
	card.custom_minimum_size.y = T.px(44)
	body.add_child(card)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(10))
	card.content.add_child(row)
	row.add_child(IllustratedIcon.new(icon_id, 32))
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(4))
	row.add_child(column)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(heading)
	var title := T.label(card, key, T.FONT_LIST_TITLE, T.TEXT, 0.75)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_child(title)
	if progress >= 0:
		var count := T.label(card, TranslationServer.translate("PROG_COUNTER") % [progress, target], 13.0, tone, 0.6)
		count.name = "Counter"
		heading.add_child(count)
		var meter := PremiumProgressBar.new(6.0)
		meter.name = "Meter"
		meter.track = Color("#262E5C")
		meter.glow = progress > 0
		meter.colors(bar[0], bar[1]).configure(progress, target)
		column.add_child(meter)
	elif page == &"rewards" and target > 0:
		var ready := StatusPill.new(TranslationServer.translate("OS30_REWARD_READY"), Color("#3A2410"),
			T.BORDER_GOLD, T.GOLD, 11.0, "", T.GOLD)
		ready.name = "ClaimableBadge"
		heading.add_child(ready)
	row.add_child(T.icon("arrow_right", 18, Color("#C9D2F0")))
	card.make_pressable(key, 13.0)
	if page == &"profile":
		card.pressed.connect(SceneRouter.profile.bind(true))
	else:
		card.pressed.connect(SceneRouter.progression.bind(page))
	return card
