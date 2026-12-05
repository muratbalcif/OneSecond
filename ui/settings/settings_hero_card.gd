class_name SettingsHeroCard
extends GradientCard

## Hero banner: small neon icon + title + short description on the left, a dedicated 2.5D illustration
## on the right (about 30% of the width, never under the text). Optionally one big button with a chevron.

const T = preload("res://ui/design_system/arena_premium_theme.gd")

var title: Label
var description: Label
var art: IllustratedIcon
var chevron: TextureRect
var _row: HBoxContainer


func _init(icon_id: String = "gear", title_key: String = "", description_key: String = "",
		art_id: String = "gear_hero", pressable: bool = false) -> void:
	super(T.settings_hero(), Vector4(14, 10, 8, 10))
	name = "Hero"
	custom_minimum_size.y = T.px(96)
	_row = HBoxContainer.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("separation", T.px(6))
	content.add_child(_row)
	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_stretch_ratio = 2.4
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", T.px(4))
	_row.add_child(text)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", T.px(9))
	text.add_child(heading)
	var badge := T.icon(icon_id, 28)
	heading.add_child(badge)
	title = T.label(self, title_key, 20, T.TEXT)
	title.name = "Title"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_child(title)
	description = T.label(self, description_key, 13, T.TEXT_SECONDARY)
	description.name = "Description"
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(description)
	# Art scale >1 lets the illustration's own glow bleed past its slot, as in the reference.
	art = IllustratedIcon.new(art_id, 84, {}, 1.3)
	art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art.size_flags_stretch_ratio = 1.0
	art.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art.custom_minimum_size = Vector2(T.px(76), T.px(76))
	_row.add_child(art)
	if pressable:
		chevron = T.icon("chevron", 16)
		chevron.name = "Chevron"
		_row.add_child(chevron)
		make_pressable(title_key, 16.0)


func _ready() -> void:
	title.add_theme_font_override("font", T.font(self, 1.0))
	art.pulse()
	resized.connect(_fit_title)
	_fit_title.call_deferred()


## Long titles (e.g. "Account & Security" next to a chevron) shrink to stay on one line, never below 16.
func _fit_title() -> void:
	var font: Font = title.get_theme_font("font")
	var room: float = title.size.x
	if room <= 0.0:
		return
	var logical: float = 20.0
	while logical > 16.0 and font.get_string_size(tr(title.text), HORIZONTAL_ALIGNMENT_LEFT, -1,
			T.px(logical)).x > room:
		logical -= 0.5
	title.add_theme_font_size_override("font_size", T.px(logical))
