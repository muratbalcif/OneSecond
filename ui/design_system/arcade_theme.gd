class_name ArcadeTheme
extends RefCounted

static func premium(base: Theme) -> Theme:
	var source: Theme = base if base != null else load("res://data/theme.tres") as Theme
	var polished := source.duplicate() as Theme
	var normal := _panel_style(DesignTokens.SURFACE, DesignTokens.BORDER)
	var hover := _panel_style(DesignTokens.SURFACE_ELEVATED, DesignTokens.ACCENT)
	var pressed := _panel_style(Color("#183A34"), DesignTokens.PRIMARY)
	var disabled := _panel_style(Color("#181B29"), Color("#343A4F"))
	var focus := _panel_style(Color.TRANSPARENT, DesignTokens.ACCENT)
	focus.draw_center = false
	focus.set_border_width_all(3)
	for type: StringName in [&"Button", &"OptionButton", &"CheckButton", &"LineEdit"]:
		polished.set_stylebox(&"normal", type, normal)
		polished.set_stylebox(&"hover", type, hover)
		polished.set_stylebox(&"pressed", type, pressed)
		polished.set_stylebox(&"hover_pressed", type, pressed)
		polished.set_stylebox(&"focus", type, focus)
		polished.set_stylebox(&"disabled", type, disabled)
		polished.set_color(&"font_color", type, DesignTokens.TEXT_PRIMARY)
		polished.set_color(&"font_hover_color", type, DesignTokens.TEXT_PRIMARY)
		polished.set_color(&"font_pressed_color", type, DesignTokens.PRIMARY)
		polished.set_color(&"font_disabled_color", type, DesignTokens.TEXT_SECONDARY)
	# Mint primary buttons need dark ink in every state; inherited Button colors left focus/pressed text white.
	for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
		polished.set_color("font%s_color" % state, &"PrimaryButton", Color("#0B1F1A"))
	var track := StyleBoxFlat.new()
	track.bg_color = DesignTokens.SURFACE_ELEVATED
	track.set_corner_radius_all(12)
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = DesignTokens.PRIMARY
	polished.set_stylebox(&"slider", &"HSlider", track)
	polished.set_stylebox(&"grabber_area", &"HSlider", fill)
	polished.set_stylebox(&"grabber_area_highlight", &"HSlider", fill)
	var knob: Texture2D = load("res://assets/icons/slider_knob.svg") as Texture2D
	polished.set_icon(&"grabber", &"HSlider", knob)
	polished.set_icon(&"grabber_highlight", &"HSlider", knob)
	polished.set_icon(&"grabber_disabled", &"HSlider", knob)
	polished.set_stylebox(&"background", &"ProgressBar", track)
	polished.set_stylebox(&"fill", &"ProgressBar", fill)
	return polished


static func high_contrast(base: Theme) -> Theme:
	var source: Theme = premium(base)
	var contrast := source.duplicate() as Theme
	contrast.set_color(&"font_color", &"Label", Color.WHITE)
	for type: StringName in [&"Button", &"OptionButton", &"CheckButton", &"IconButton", &"DurationButton",
			&"ArcadeButton", &"PanelContainer", &"Panel", &"StatCard", &"TapTarget", &"OverlayCard"]:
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


static func _panel_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(22)
	style.content_margin_left = 24.0
	style.content_margin_top = 12.0
	style.content_margin_right = 24.0
	style.content_margin_bottom = 12.0
	return style
