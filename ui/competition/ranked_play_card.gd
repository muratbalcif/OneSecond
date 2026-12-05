class_name RankedPlayCard
extends GradientCard

## Full-width Play Ranked entry: golden crown on an illuminated green tile, teal neon card.

signal activated

var _badge: StatusPill
var _arrow: TextureRect
var _enabled: bool = true


func _init() -> void:
	super(ArenaPremiumTheme.ranked_teal(), Vector4(10, 8, 14, 8))
	name = "RankedPlayCard"
	custom_minimum_size.y = ArenaPremiumTheme.px(64)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", ArenaPremiumTheme.px(12))
	content.add_child(row)
	row.add_child(IllustratedIcon.new("ranked_crown", 48,
		ArenaPremiumTheme.icon_tile(Color("#133A2F"), Color(ArenaPremiumTheme.MINT, 0.22)), 0.8))
	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", 0)
	row.add_child(copy)
	var title := ArenaPremiumTheme.label(self, "OS30_PLAY_RANKED", ArenaPremiumTheme.FONT_PRIMARY_TITLE)
	title.name = "Title"
	copy.add_child(title)
	var body := ArenaPremiumTheme.label(self, "ARENA_RANKED_DESC", ArenaPremiumTheme.FONT_BODY, Color("#D3E9EC"))
	body.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	copy.add_child(body)
	_badge = StatusPill.new("OS19_COMING_SOON", Color("#18463C"), Color("#2E7D68"), Color("#A7F3D0"), 10.0)
	_badge.name = "ComingSoon"
	_badge.visible = false
	_badge.z_index = 1
	# Corner overlay so the description keeps its full width.
	surface.add_child(_badge)
	_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE)
	_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_badge.offset_top = -ArenaPremiumTheme.px(9)
	_badge.offset_right = -ArenaPremiumTheme.px(12)
	_badge.offset_left = _badge.offset_right - _badge.get_combined_minimum_size().x
	_arrow = ArenaPremiumTheme.icon("arrow_right", 18, Color("#BFF8FF"))
	row.add_child(_arrow)
	make_pressable("OS19_PLAY_RANKED")
	pressed.connect(func() -> void: activated.emit())


func _ready() -> void:
	(content.find_child("Title", true, false) as Label).add_theme_font_override("font",
		ArenaPremiumTheme.font(self, 1.0))


func configure(enabled: bool, coming_soon: bool) -> void:
	_enabled = enabled and not coming_soon
	# Stays tappable when coming soon so the hub can surface status copy.
	hit.disabled = false
	_badge.visible = coming_soon or not enabled
	_arrow.visible = not _badge.visible
