class_name CompetitionModuleTile
extends PanelContainer

signal pressed

var title_label: Label
var description_label: Label
var badge_label: Label
var _icon: TextureRect
var _hit: Button
var _accent: Color = ArenaDesignTokens.ACCENT_LEADERBOARDS
var _enabled: bool = true
var _press_tween: Tween


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(0, ArenaDesignTokens.MODULE_CARD_MIN_HEIGHT)
	clip_contents = true
	resized.connect(func() -> void: pivot_offset = size * 0.5)
	_apply_panel(false)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_SM)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	var icon_wrap := PanelContainer.new()
	icon_wrap.custom_minimum_size = Vector2(ArenaDesignTokens.ICON_CONTAINER, ArenaDesignTokens.ICON_CONTAINER)
	icon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		ArenaDesignTokens.ACCENT_LEADERBOARDS_BG, Color(0, 0, 0, 0), ArenaDesignTokens.RADIUS_MD, 12))
	top.add_child(icon_wrap)
	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.custom_minimum_size = Vector2(ArenaDesignTokens.ICON_MD, ArenaDesignTokens.ICON_MD)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_child(_icon)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)
	var chevron := TextureRect.new()
	chevron.texture = ArcadeIcons.texture(&"back")
	chevron.flip_h = true
	chevron.custom_minimum_size = Vector2(28, 28)
	chevron.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chevron.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	chevron.modulate = ArenaDesignTokens.TEXT_TERTIARY
	chevron.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	chevron.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(chevron)
	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(grow)
	title_label = Label.new()
	title_label.add_theme_font_override("font", ArenaDesignTokens.bold(title_label))
	title_label.add_theme_font_size_override("font_size", ArenaDesignTokens.CARD_TITLE)
	title_label.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_PRIMARY)
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(title_label)
	description_label = Label.new()
	description_label.add_theme_font_size_override("font_size", ArenaDesignTokens.CARD_DESCRIPTION)
	description_label.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_SECONDARY)
	description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description_label.max_lines_visible = 1
	description_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	description_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(description_label)
	badge_label = Label.new()
	badge_label.visible = false
	badge_label.add_theme_font_size_override("font_size", ArenaDesignTokens.BADGE_TEXT)
	badge_label.add_theme_color_override("font_color", ArenaDesignTokens.PRIMARY_LIGHT)
	badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(badge_label)
	_hit = Button.new()
	_hit.flat = true
	_hit.focus_mode = Control.FOCUS_ALL
	for state: String in ["", "_hover", "_pressed", "_focus", "_hover_pressed", "_disabled"]:
		_hit.add_theme_color_override("font%s_color" % state, Color.TRANSPARENT)
	_hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hit.button_down.connect(_on_down)
	_hit.button_up.connect(_on_up)
	_hit.pressed.connect(func() -> void: pressed.emit())
	add_child(_hit)


func configure(title_key: String, description_key: String, icon: Texture2D, accent: Color,
		icon_bg: Color, enabled: bool = true) -> void:
	_accent = accent
	_enabled = enabled
	title_label.text = title_key
	description_label.text = description_key
	_icon.texture = icon
	_icon.modulate = accent if enabled else ArenaDesignTokens.TEXT_DISABLED
	var wrap: PanelContainer = _icon.get_parent() as PanelContainer
	if wrap != null:
		wrap.add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
			icon_bg if enabled else ArenaDesignTokens.SURFACE_ELEVATED, Color(0, 0, 0, 0),
			ArenaDesignTokens.RADIUS_MD, 12))
	set_enabled_state(enabled)
	_hit.text = title_key


func set_title(text: String) -> void:
	title_label.text = text


func set_description(text: String) -> void:
	description_label.text = text


func set_badge_count(count: int) -> void:
	if count <= 0:
		badge_label.visible = false
		return
	badge_label.visible = true
	badge_label.text = str(count)


func set_enabled_state(enabled: bool) -> void:
	_enabled = enabled
	_hit.disabled = not enabled
	modulate = Color(1, 1, 1, 1.0 if enabled else 0.72)
	_apply_panel(false)


func _apply_panel(pressed: bool) -> void:
	var bg: Color = ArenaDesignTokens.SURFACE_PRESSED if pressed else ArenaDesignTokens.SURFACE
	add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		bg, ArenaDesignTokens.BORDER, ArenaDesignTokens.RADIUS_LG, ArenaDesignTokens.CARD_PADDING))


func _on_down() -> void:
	if not _enabled:
		return
	_apply_panel(true)
	if SettingsService.reduced_motion:
		return
	if _press_tween != null:
		_press_tween.kill()
	_press_tween = create_tween()
	_press_tween.tween_property(self, "scale", Vector2(0.97, 0.97), 0.09)


func _on_up() -> void:
	_apply_panel(false)
	if SettingsService.reduced_motion:
		scale = Vector2.ONE
		return
	if _press_tween != null:
		_press_tween.kill()
	_press_tween = create_tween()
	_press_tween.tween_property(self, "scale", Vector2.ONE, 0.14)
