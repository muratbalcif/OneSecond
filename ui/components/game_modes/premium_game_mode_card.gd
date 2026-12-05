class_name PremiumGameModeCard
extends GradientCard

## OS-39 Game Modes list row: glowing mode icon, title, description, best score (or Practice), accent chevron.
## The whole card is one button whose text is `title` (the mode name key) for tests and accessibility.

const T = preload("res://ui/design_system/arena_premium_theme.gd")

signal chosen(mode: StringName)

var mode_id: StringName
var title: String
var description: String
var icon_texture: Texture2D
var accent: Color = T.GM_CYAN
var secondary_accent: Color = T.GM_PURPLE
var best_score: int = 0
var supports_record: bool = true
var is_practice: bool = false
var pressed_callback: Callable


static func for_mode(definition: GameModeDefinition, best: int, show_best: bool) -> PremiumGameModeCard:
	var card := PremiumGameModeCard.new()
	var accents: Array = T.gm_accents(definition.id)
	card.mode_id = definition.id
	card.title = String(definition.name_key)
	card.description = String(definition.description_key)
	card.icon_texture = T.gm_texture("icon_" + String(definition.id))
	card.accent = accents[0]
	card.secondary_accent = accents[1]
	card.best_score = best
	card.supports_record = show_best
	card.is_practice = definition.failure == GameModeDefinition.Failure.PRACTICE
	return card


func _init() -> void:
	super(T.gm_card(T.GM_CYAN, T.GM_PURPLE), Vector4(14, 14, 12, 14))
	name = "PremiumGameModeCard"
	press_scale = 0.98
	press_seconds = 0.12


func _ready() -> void:
	surface.apply(T.gm_card(accent, secondary_accent, 0.22))
	custom_minimum_size.y = T.px(102)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(14))
	content.add_child(row)
	var art := TextureRect.new()
	art.name = "ModeIcon"
	art.texture = icon_texture
	art.custom_minimum_size = Vector2.ONE * T.px(64)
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
	var heading: Label = GameModesKit.text(self, title, "card_title", T.GM_TEXT, 1.0)
	heading.name = "Title"
	body.add_child(heading)
	var detail: Label = GameModesKit.text(self, description, "description", T.GM_TEXT_SECONDARY)
	detail.name = "Description"
	body.add_child(detail)
	if is_practice or supports_record:
		var footer := HBoxContainer.new()
		footer.name = "Footer"
		footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		footer.add_theme_constant_override("separation", T.px(6))
		body.add_child(footer)
		var glyph: TextureRect = T.icon("", 15, accent if is_practice else T.GM_GOLD)
		glyph.texture = T.gm_texture("rule_lotus" if is_practice else "rule_trophy")
		footer.add_child(glyph)
		var note: Label = GameModesKit.text(self, "MODE_PRACTICE_TAG" if is_practice else tr("MODE_BEST_SCORE") % best_score,
			"secondary", accent if is_practice else T.GM_GOLD, 0.6)
		note.name = "Best"
		note.autowrap_mode = TextServer.AUTOWRAP_OFF
		footer.add_child(note)
	var chevron: TextureRect = T.icon("", 20, accent)
	chevron.texture = T.gm_texture("chevron_right")
	row.add_child(chevron)
	make_pressable(title, T.GM_CARD_RADIUS)
	hit.accessibility_name = tr(title)
	pressed.connect(_choose)


func _choose() -> void:
	if pressed_callback.is_valid():
		pressed_callback.call(mode_id)
	chosen.emit(mode_id)
