class_name ModePresentation
extends RefCounted

const COLORS: Dictionary[StringName, Color] = {
	&"classic": Color("#79E8B0"),
	&"survival": Color("#FF647C"),
	&"marathon": Color("#79A9FF"),
	&"zen": Color("#A9DFB5"),
	&"extreme": Color("#FF9655"),
	&"category_master": Color("#C4A1FF"),
}


static func color_for(mode: StringName) -> Color:
	return COLORS.get(mode, DesignTokens.PRIMARY)


static func category_key(category: StringName) -> String:
	return "CATEGORY_" + String(category).to_upper()


static func configured_run(mode: StringName, duration: int, category: StringName, level: int) -> RunConfiguration:
	return RunConfiguration.new(duration, not SettingsService.one_handed,
		SettingsService.adaptive_practice, false, mode, category, level)
