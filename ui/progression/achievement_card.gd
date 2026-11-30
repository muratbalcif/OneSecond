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

signal inspected(definition: Dictionary)


func configure(definition: Dictionary, detail: bool = false) -> void:
	theme_type_variation = &"StatCard"
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	add_child(body)
	var unlocked: int = int(definition["unlocked_at"])
	var target: int = int(definition["target"])
	var progress: int = mini(target, int(definition["progress"]))
	var title: String = tr(definition["title_key"])
	if detail:
		ProgressionWidgets.text(body, title, DesignTokens.HEADING)
	else:
		var item: Button = ProgressionWidgets.action(body, title, func() -> void: inspected.emit(definition))
		item.icon = ArcadeIcons.texture(ICONS.get(definition["icon"], &"trophy"))
		item.add_theme_constant_override("icon_max_width", DesignTokens.ICON)
	ProgressionWidgets.text(body, tr(definition["description_key"]))
	var state: String = tr("PROG_UNLOCKED" if unlocked > 0 else "PROG_LOCKED")
	ProgressionWidgets.text(body, tr("PROG_ACHIEVEMENT_META") % [
		state, tr("PROG_RARITY_" + String(definition["rarity"]).to_upper()), definition["xp"],
	], DesignTokens.CAPTION)
	ProgressionWidgets.meter(body, progress, target)
	ProgressionWidgets.text(body, tr("PROG_COUNTER") % [progress, target], DesignTokens.CAPTION)
	if detail and unlocked > 0:
		ProgressionWidgets.text(body, tr("PROG_UNLOCK_DATE") % Time.get_datetime_string_from_unix_time(unlocked, true),
			DesignTokens.CAPTION)
