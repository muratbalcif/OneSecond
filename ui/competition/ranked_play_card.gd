class_name RankedPlayCard
extends PanelContainer

signal activated

var _title: Label
var _body: Label
var _badge: Label
var _hit: Button
var _enabled: bool = true


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size.y = ArenaDesignTokens.RANKED_CARD_MIN_HEIGHT
	add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		ArenaDesignTokens.RANKED_BG, ArenaDesignTokens.RANKED_BORDER, ArenaDesignTokens.RADIUS_LG,
		ArenaDesignTokens.CARD_PADDING))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_MD)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var icon_wrap := PanelContainer.new()
	icon_wrap.custom_minimum_size = Vector2(ArenaDesignTokens.ICON_CONTAINER, ArenaDesignTokens.ICON_CONTAINER)
	icon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		ArenaDesignTokens.ACCENT_RANKED_BG, Color(0, 0, 0, 0), ArenaDesignTokens.RADIUS_MD, 12))
	row.add_child(icon_wrap)
	var icon := TextureRect.new()
	icon.texture = load("res://assets/modes/crown.svg") as Texture2D
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(ArenaDesignTokens.ICON_MD, ArenaDesignTokens.ICON_MD)
	icon.modulate = ArenaDesignTokens.ACCENT_RANKED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_child(icon)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_XS)
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(copy)
	_title = Label.new()
	_title.text = "OS19_PLAY_RANKED"
	_title.add_theme_font_override("font", ArenaDesignTokens.bold(_title))
	_title.add_theme_font_size_override("font_size", ArenaDesignTokens.CARD_TITLE)
	_title.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_PRIMARY)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_child(_title)
	_body = Label.new()
	_body.text = "ARENA_RANKED_DESC"
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_font_size_override("font_size", ArenaDesignTokens.CARD_DESCRIPTION)
	_body.add_theme_color_override("font_color", ArenaDesignTokens.RANKED_BODY)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_child(_body)
	var badge_wrap := PanelContainer.new()
	badge_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_wrap.add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		ArenaDesignTokens.RANKED_BADGE_BG, Color(0, 0, 0, 0), 999, 12))
	row.add_child(badge_wrap)
	_badge = Label.new()
	_badge.text = "OS19_COMING_SOON"
	_badge.add_theme_font_size_override("font_size", ArenaDesignTokens.BADGE_TEXT)
	_badge.add_theme_color_override("font_color", ArenaDesignTokens.RANKED_BADGE_TEXT)
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_wrap.add_child(_badge)
	_hit = Button.new()
	_hit.flat = true
	_hit.text = "OS19_PLAY_RANKED"
	for state: String in ["", "_hover", "_pressed", "_focus", "_hover_pressed", "_disabled"]:
		_hit.add_theme_color_override("font%s_color" % state, Color.TRANSPARENT)
	_hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hit.pressed.connect(func() -> void: activated.emit())
	add_child(_hit)


func configure(enabled: bool, coming_soon: bool) -> void:
	_enabled = enabled and not coming_soon
	# Keep tappable when coming soon so the hub can surface status copy.
	_hit.disabled = false
	var show_badge: bool = coming_soon or not enabled
	_badge.get_parent().visible = show_badge
	_badge.text = "OS19_COMING_SOON" if show_badge else ""
	modulate = Color(1, 1, 1, 1.0 if enabled or coming_soon else 0.75)
