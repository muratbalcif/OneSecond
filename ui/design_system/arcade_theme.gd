class_name ArcadeTheme
extends RefCounted

static func high_contrast(base: Theme) -> Theme:
	var source: Theme = base if base != null else load("res://data/theme.tres") as Theme
	var contrast := source.duplicate() as Theme
	contrast.set_color(&"font_color", &"Label", Color.WHITE)
	for type: StringName in [&"Button", &"OptionButton", &"CheckButton", &"IconButton", &"DurationButton",
			&"PanelContainer", &"Panel", &"StatCard", &"TapTarget", &"OverlayCard"]:
		for style: StringName in contrast.get_stylebox_list(type):
			var original := contrast.get_stylebox(style, type) as StyleBoxFlat
			if original == null:
				continue
			var contrast_box := original.duplicate() as StyleBoxFlat
			contrast_box.border_color = Color.WHITE if style != &"pressed" and style != &"hover_pressed" else DesignTokens.PRIMARY
			for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				contrast_box.set_border_width(side, maxi(contrast_box.get_border_width(side), 4))
			contrast.set_stylebox(style, type, contrast_box)
	return contrast
