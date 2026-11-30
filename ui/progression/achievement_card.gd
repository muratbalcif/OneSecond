class_name AchievementCard
extends PanelContainer

const ICONS: Dictionary[String, StringName] = {
	"first_steps": &"play",
	"reflex_mastery": &"timer",
	"correct_streaks": &"check",
	"classic_mastery": &"trophy",
	"mode_exploration": &"settings",
	"duration_mastery": &"timer",
	"daily_challenges": &"timer",
	"weekly_challenges": &"statistics",
	"player_progression": &"statistics",
	"playing_consistency": &"restart",
}
const RARITY_COLORS: Dictionary[String, Color] = {
	"common": Color("#B2BCD3"), "rare": Color("#7AA8FF"), "epic": Color("#C99BFF"), "legendary": Color("#FFDB68"),
}

signal inspected(definition: Dictionary)


func configure(definition: Dictionary, detail: bool = false) -> void:
	var unlocked: int = int(definition["unlocked_at"])
	var target: int = int(definition["target"])
	var progress: int = mini(target, int(definition["progress"]))
	var rarity: String = String(definition["rarity"])
	var tone: Color = RARITY_COLORS.get(rarity, DesignTokens.TEXT_SECONDARY)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#1A1F33").lerp(tone, 0.08) if unlocked > 0 else Color("#171B2C")
	style.border_color = Color(tone, 0.6) if unlocked > 0 else Color("#2C3452")
	style.set_border_width_all(2)
	style.set_corner_radius_all(30)
	style.set_content_margin_all(24)
	add_theme_stylebox_override("panel", style)
	var bold := FontVariation.new()
	bold.base_font = get_theme_default_font()
	bold.variation_embolden = 0.8

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(112, 112)
	badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var circle := StyleBoxFlat.new()
	circle.bg_color = Color(tone, 0.16) if unlocked > 0 else Color("#232838")
	circle.border_color = tone if unlocked > 0 else Color("#3A4158")
	circle.set_border_width_all(3)
	circle.set_corner_radius_all(56)
	badge.add_theme_stylebox_override("panel", circle)
	row.add_child(badge)
	var icon := TextureRect.new()
	icon.texture = ArcadeIcons.texture(ICONS.get(definition["icon"], &"trophy"))
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(56, 56)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.modulate = tone if unlocked > 0 else Color("#6B7390")
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(icon)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(column)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(heading)
	var title: Label = ProgressionWidgets.text(heading, tr(definition["title_key"]), 46 if detail else 36)
	title.add_theme_font_override("font", bold)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(ProgressionWidgets.art(
		"res://assets/missions/check.svg" if unlocked > 0 else "res://assets/rewards/lock.svg", 48))
	ProgressionWidgets.text(column, tr(definition["description_key"]), 28) \
		.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	var pills := HBoxContainer.new()
	pills.add_theme_constant_override("separation", 10)
	pills.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(pills)
	ProgressionWidgets.pill(pills, tr("PROG_RARITY_" + rarity.to_upper()), tone)
	ProgressionWidgets.pill(pills, tr("PROG_XP_REWARD") % int(definition["xp"]), DesignTokens.REWARD)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(bar)
	var meter: ProgressBar = ProgressionWidgets.meter(bar, progress, target)
	meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	(meter.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = tone if unlocked > 0 else DesignTokens.PRIMARY
	var counter: Label = ProgressionWidgets.text(bar, tr("PROG_COUNTER") % [progress, target], 28)
	counter.autowrap_mode = TextServer.AUTOWRAP_OFF
	if detail and unlocked > 0:
		ProgressionWidgets.text(column, tr("PROG_UNLOCK_DATE") % Time.get_datetime_string_from_unix_time(unlocked, true),
			28).add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	if not detail:
		var hit := Button.new()
		hit.text = tr(definition["title_key"])
		hit.flat = true
		for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
			hit.add_theme_color_override("font%s_color" % state, Color.TRANSPARENT)
		hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		hit.pressed.connect(func() -> void: inspected.emit(definition))
		add_child(hit)
