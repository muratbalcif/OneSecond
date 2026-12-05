class_name CompetitionModuleTile
extends GradientCard

## 2×2 Arena tile: illustration LEFT of title, small arrow top-right, ≤2-line description,
## notification badge only from real counts.

const MIN_TITLE: float = 12.5

var title_label: Label
var description_label: Label
var badge_label: Label
var _icon: IllustratedIcon
var _badge: Panel
var _arrow: TextureRect
var _enabled: bool = true
var _title_size: float = ArenaPremiumTheme.FONT_GRID_TITLE
var _badge_pulse: Tween


func _init() -> void:
	super(ArenaPremiumTheme.tile_card(ArenaPremiumTheme.BORDER, ArenaPremiumTheme.BORDER), Vector4(9, 9, 8, 9))
	custom_minimum_size.y = ArenaPremiumTheme.px(76)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", ArenaPremiumTheme.px(6))
	content.add_child(row)
	_icon = IllustratedIcon.new("", 37)
	_icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(_icon)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", ArenaPremiumTheme.px(2))
	row.add_child(column)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", ArenaPremiumTheme.px(3))
	column.add_child(heading)
	title_label = ArenaPremiumTheme.label(self, "", ArenaPremiumTheme.FONT_GRID_TITLE)
	title_label.name = "Title"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.clip_text = true
	heading.add_child(title_label)
	_arrow = ArenaPremiumTheme.icon("arrow_right", 13, Color("#C9D2F0"))
	_arrow.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	heading.add_child(_arrow)
	description_label = ArenaPremiumTheme.label(self, "", 11.5, ArenaPremiumTheme.TEXT_SECONDARY)
	description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description_label.max_lines_visible = 2
	description_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(description_label)
	_badge = Panel.new()
	_badge.name = "NotificationBadge"
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.visible = false
	var dot := StyleBoxFlat.new()
	dot.bg_color = Color("#F0304E")
	dot.set_corner_radius_all(99)
	dot.shadow_color = Color("#F0304E", 0.6)
	dot.shadow_size = ArenaPremiumTheme.px(3)
	_badge.add_theme_stylebox_override("panel", dot)
	badge_label = ArenaPremiumTheme.label(self, "", 10.5, Color.WHITE)
	badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge_label.visible = false
	_badge.add_child(badge_label)
	make_pressable("")
	title_label.resized.connect(_fit_title)


func _ready() -> void:
	title_label.add_theme_font_override("font", ArenaPremiumTheme.font(self, 0.85, false, true))
	badge_label.add_theme_font_override("font", ArenaPremiumTheme.font(self, 1.0))
	# Badge overlaps the card corner like the reference; decorative only.
	surface.add_child(_badge)
	_badge.z_index = 1
	resized.connect(_place_badge)
	_place_badge()


func configure(title_key: String, description_key: String, icon: Texture2D, accent: Color,
		icon_bg: Color, enabled: bool = true) -> void:
	title_label.text = title_key
	description_label.text = description_key
	_icon.art.texture = icon
	surface.apply(ArenaPremiumTheme.tile_card(accent, icon_bg, Color(accent, 0.16)))
	hit.text = title_key
	hit.tooltip_text = title_key
	set_enabled_state(enabled)
	_fit_title.call_deferred()


func set_title(text: String) -> void:
	title_label.text = text
	_fit_title.call_deferred()


func set_description(text: String) -> void:
	description_label.text = text


func set_badge_count(count: int) -> void:
	_badge.visible = count > 0
	badge_label.visible = count > 0
	badge_label.text = str(mini(count, 99)) if count > 0 else ""
	_arrow.modulate.a = 0.0 if count > 0 else 1.0
	if _badge_pulse != null:
		_badge_pulse.kill()
		_badge_pulse = null
	_badge.scale = Vector2.ONE
	if count > 0 and not ArenaPremiumTheme.reduced_motion():
		# Two soft pulses to draw the eye, then rest (no endless animation on cards).
		_badge.pivot_offset = _badge.size * 0.5
		_badge_pulse = create_tween().set_loops(2)
		_badge_pulse.tween_property(_badge, "scale", Vector2.ONE * 1.15, 0.2).set_trans(Tween.TRANS_SINE)
		_badge_pulse.tween_property(_badge, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_SINE)


func set_enabled_state(enabled: bool) -> void:
	_enabled = enabled
	hit.disabled = not enabled
	modulate = Color(1, 1, 1, 1.0 if enabled else 0.72)


## Long localized titles shrink (down to MIN_TITLE) instead of wrapping or overlapping the arrow.
func _fit_title() -> void:
	if not is_inside_tree() or title_label.size.x <= 0.0:
		return
	var font: Font = title_label.get_theme_font("font")
	var target: float = ArenaPremiumTheme.FONT_GRID_TITLE
	var text: String = tr(title_label.text)
	while target > MIN_TITLE and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			ArenaPremiumTheme.px(target)).x > title_label.size.x:
		target -= 0.5
	if not is_equal_approx(target, _title_size):
		_title_size = target
		title_label.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(target))


func _place_badge() -> void:
	var edge: float = ArenaPremiumTheme.px(20)
	_badge.size = Vector2.ONE * edge
	_badge.position = Vector2(size.x - edge * 0.75, -edge * 0.3)
	badge_label.size = _badge.size
