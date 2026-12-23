class_name PremiumGameModeCard
extends GradientCard

## Game Modes list row: mode icon, title with best score (or Practice), description, accent chevron.
## The whole card is one button whose text is `title` (the mode name key) for tests and accessibility.

const T = preload("res://ui/design_system/arena_premium_theme.gd")

signal chosen(mode: StringName)

const HEIGHT: float = 84.0
const RADIUS: float = 16.0
## List identity per mode; the detail screens keep their own pair in ArenaPremiumTheme.
const ACCENTS: Dictionary[StringName, Array] = {
	&"classic": [Color("#FCD34D"), Color("#A9772B")],
	&"survival": [Color("#F43F6B"), Color("#A83279")],
	&"marathon": [Color("#329DFF"), Color("#3D5BD9")],
	&"zen": [Color("#25E8B5"), Color("#1C8F86")],
	&"extreme": [Color("#FF9F43"), Color("#A855F7")],
	&"category_master": [Color("#A855F7"), Color("#22C8E0")],
}
## Classic shares its stopwatch with Marathon, so the list gives it a crown.
const ICONS: Dictionary[StringName, String] = {&"classic": "icon_classic_crown"}

var mode_id: StringName
var title: String
var description: String
var icon_texture: Texture2D
var accent: Color = T.GM_CYAN
var secondary_accent: Color = T.GM_PURPLE
var best_score: int = 0
var supports_record: bool = true
var is_practice: bool = false
## The mode Home's Play button starts; its card is lit so the player can find it.
var selected: bool = false
var pressed_callback: Callable


static func for_mode(definition: GameModeDefinition, best: int, show_best: bool) -> PremiumGameModeCard:
	var card := PremiumGameModeCard.new()
	var accents: Array = ACCENTS.get(definition.id, T.gm_accents(definition.id))
	card.mode_id = definition.id
	card.title = String(definition.name_key)
	card.description = String(definition.description_key)
	card.icon_texture = T.gm_texture(ICONS.get(definition.id, "icon_" + String(definition.id)))
	card.accent = accents[0]
	card.secondary_accent = accents[1]
	card.best_score = best
	card.supports_record = show_best
	card.is_practice = definition.failure == GameModeDefinition.Failure.PRACTICE
	return card


func _init() -> void:
	super(T.gm_card(T.GM_CYAN, T.GM_PURPLE), Vector4(12, 8, 12, 8))
	name = "PremiumGameModeCard"
	press_scale = 0.98
	press_seconds = 0.12


func _ready() -> void:
	surface.apply(T.gm_card(Color(accent, 1.0 if selected else 0.6), Color(secondary_accent, 1.0 if selected else 0.45), 0.0, RADIUS))
	surface.apply({"border_width": 1.8 if selected else 1.0, "inner_glow": 0.18 if selected else 0.05,
		"fill_a": Color("#171D36").lerp(accent, 0.2 if selected else 0.1), "spot_a": Color(accent, 0.1)})
	custom_minimum_size.y = T.px(HEIGHT)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(12))
	content.add_child(row)
	var art := TextureRect.new()
	art.name = "ModeIcon"
	art.texture = icon_texture
	art.custom_minimum_size = Vector2.ONE * T.px(60)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(art)
	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", T.px(3))
	row.add_child(body)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", T.px(6))
	body.add_child(top)
	var heading: Label = T.label(self, title, 17.0, T.GM_TEXT, 1.0)
	heading.name = "Title"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(heading)
	var detail: Label = T.label(self, description, 13.0, Color("#CDD4EA"))
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.name = "Description"
	body.add_child(detail)
	if is_practice or supports_record:
		var footer := HBoxContainer.new()
		footer.name = "Footer"
		footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		footer.add_theme_constant_override("separation", T.px(4))
		top.add_child(footer)
		var glyph: TextureRect = T.icon("", 13, accent if is_practice else T.GM_GOLD)
		glyph.texture = T.gm_texture("rule_lotus" if is_practice else "rule_trophy")
		footer.add_child(glyph)
		var note: Label = T.label(self, "MODE_PRACTICE_TAG" if is_practice else tr("MODE_BEST_SCORE") % best_score,
			12.0, accent if is_practice else T.GM_GOLD, 0.6)
		note.name = "Best"
		footer.add_child(note)
	var chevron: TextureRect = T.icon("", 18, accent)
	chevron.texture = T.gm_texture("chevron_right")
	row.add_child(chevron)
	make_pressable(title, RADIUS)
	hit.accessibility_name = "%s, %s" % [tr(title), tr("MODE_SELECTED")] if selected else tr(title)
	pressed.connect(_choose)


func _choose() -> void:
	if pressed_callback.is_valid():
		pressed_callback.call(mode_id)
	chosen.emit(mode_id)
