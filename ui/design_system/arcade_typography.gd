class_name ArcadeTypography
extends RefCounted

const NUMERIC_META: StringName = &"arcade_numeric_font"


## Requests equal-width digits where the application's Latin font supports them.
static func use_tabular(label: Label) -> void:
	var host: Control = label
	while host.get_parent() is Control:
		host = host.get_parent() as Control
	var numeric := host.get_meta(NUMERIC_META, null) as FontVariation if host.has_meta(NUMERIC_META) else null
	if numeric == null:
		numeric = FontVariation.new()
		numeric.base_font = label.get_theme_default_font()
		numeric.opentype_features = {"tnum": 1}
		host.set_meta(NUMERIC_META, numeric)
	label.add_theme_font_override(&"font", numeric)
