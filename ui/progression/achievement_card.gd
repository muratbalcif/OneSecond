class_name AchievementCard
extends PanelContainer

## Achievement card (reference layout): own badge in a rarity ring, title, description, rarity and XP pills,
## rarity-coloured progress bar with counter, green check (unlocked) or lock (locked). Unlocked cards glow in the
## rarity colour; locked cards are muted but keep their badge recognisable. Values come from the definition
## returned by PlayerProgression.achievements(). Sizes are logical points through ArenaPremiumTheme.px.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const ART_DIR: String = "res://assets/achievements/"
const RARITY_COLORS: Dictionary[String, Color] = {
	"common": Color("#A8B2CC"), "rare": Color("#38BDF8"), "epic": Color("#C084FC"), "legendary": Color("#FFD166"),
}
const CARD_FILL: Color = Color("#151B30")
const LOCKED_INK: Color = Color("#6B7390")
const DONE: Color = Color("#5CF2C2")
const TEXT: Color = Color("#F5F7FF")
const TEXT_SECONDARY: Color = Color("#A8B2CC")
const XP_GOLD: Color = Color("#FFD166")

signal inspected(definition: Dictionary)


static func art(id: String) -> Texture2D:
	var path: String = ART_DIR + id + ".svg"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## "ACH_017" -> its own badge art.
static func badge_texture(definition: Dictionary) -> Texture2D:
	return art(String(definition.get("id", "")).to_lower())


static func tone(rarity: String) -> Color:
	return RARITY_COLORS.get(rarity, TEXT_SECONDARY)


## Circular badge: rarity ring and soft fill around the tinted glyph (muted when locked).
static func badge(definition: Dictionary, edge: float, unlocked: bool) -> PanelContainer:
	var color: Color = tone(String(definition["rarity"]))
	var holder := PanelContainer.new()
	holder.name = "Badge"
	holder.custom_minimum_size = Vector2.ONE * T.px(edge)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var circle := StyleBoxFlat.new()
	circle.bg_color = Color(color, 0.16).blend(Color(CARD_FILL, 0.5)) if unlocked else Color("#1B2135")
	circle.border_color = color if unlocked else Color("#3A4260")
	circle.set_border_width_all(maxi(2, T.px(1.6)))
	circle.set_corner_radius_all(T.px(edge * 0.5))
	if unlocked:
		circle.shadow_color = Color(color, 0.45)
		circle.shadow_size = T.px(5)
	holder.add_theme_stylebox_override("panel", circle)
	var glyph := TextureRect.new()
	glyph.name = "Glyph"
	glyph.texture = badge_texture(definition)
	glyph.custom_minimum_size = Vector2.ONE * T.px(edge * 0.66)
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	glyph.modulate = color.lightened(0.15) if unlocked else LOCKED_INK
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(glyph)
	return holder


static func pill(host: Control, text: String, color: Color, active: bool = true) -> PanelContainer:
	var item := PanelContainer.new()
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := StyleBoxFlat.new()
	face.bg_color = Color(color, 0.16 if active else 0.08)
	face.border_color = Color(color, 0.85 if active else 0.4)
	face.set_border_width_all(maxi(2, T.px(0.8)))
	face.set_corner_radius_all(T.px(8))
	face.content_margin_left = T.px(7)
	face.content_margin_right = T.px(7)
	face.content_margin_top = T.px(1)
	face.content_margin_bottom = T.px(1)
	item.add_theme_stylebox_override("panel", face)
	var label: Label = T.label(host, text, 12.0, color.lightened(0.1) if active else Color(color, 0.7), 0.6)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	item.add_child(label)
	return item


static func meter(value: int, maximum: int, color: Color, logical_height: float = 6.0) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.name = "Meter"
	bar.show_percentage = false
	bar.max_value = maxi(1, maximum)
	bar.value = clampi(value, 0, maxi(1, maximum))
	bar.custom_minimum_size.y = T.px(logical_height)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#262D47")
	track.set_corner_radius_all(T.px(logical_height * 0.5))
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(T.px(logical_height * 0.5))
	fill.shadow_color = Color(color, 0.4)
	fill.shadow_size = T.px(3)
	bar.add_theme_stylebox_override("background", track)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func configure(definition: Dictionary, detail: bool = false) -> void:
	name = "Achievement_" + String(definition["id"])
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var unlocked: bool = int(definition["unlocked_at"]) > 0
	var target: int = int(definition["target"])
	var progress: int = mini(target, int(definition["progress"]))
	var rarity: String = String(definition["rarity"])
	var color: Color = tone(rarity)
	set_meta("unlocked", unlocked)
	var params: Dictionary = T.gm_card(color if unlocked else Color("#2C3452"),
		color.darkened(0.35) if unlocked else Color("#232A44"), 0.28 if unlocked else 0.0, 18.0)
	params["fill_a"] = CARD_FILL.lerp(color, 0.07) if unlocked else Color("#141A2C")
	params["fill_b"] = CARD_FILL.darkened(0.12) if unlocked else Color("#11162A")
	params["spot_a"] = Color(color, 0.12 if unlocked else 0.0)
	var card := GradientCard.new(params, Vector4(14, 10, 14, 10))
	card.name = "Card"
	add_child(card)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(12))
	card.content.add_child(row)
	row.add_child(badge(definition, 68.0 if detail else 54.0, unlocked))

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(2))
	row.add_child(column)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", T.px(8))
	column.add_child(heading)
	var title: Label = T.label(self, tr(definition["title_key"]), 22.0 if detail else 18.0,
		TEXT if unlocked else Color(TEXT, 0.82), 1.0)
	title.name = "Title"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_child(title)
	var status := TextureRect.new()
	status.name = "Done" if unlocked else "Locked"
	status.texture = art("ach_status_done" if unlocked else "ach_status_locked")
	status.custom_minimum_size = Vector2.ONE * T.px(20 if unlocked else 17)
	status.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	status.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	status.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	status.modulate = DONE if unlocked else LOCKED_INK.lightened(0.15)
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(status)
	var description: Label = T.label(self, tr(definition["description_key"]), 14.0,
		TEXT_SECONDARY if unlocked else Color(TEXT_SECONDARY, 0.75))
	description.name = "Description"
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(description)
	var pills := HBoxContainer.new()
	pills.name = "Pills"
	pills.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pills.add_theme_constant_override("separation", T.px(6))
	column.add_child(pills)
	pills.add_child(pill(self, tr("PROG_RARITY_" + rarity.to_upper()), color, unlocked))
	pills.add_child(pill(self, tr("PROG_XP_REWARD") % int(definition["xp"]), XP_GOLD, unlocked))
	var bar := HBoxContainer.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_constant_override("separation", T.px(10))
	column.add_child(bar)
	bar.add_child(meter(progress, target, color if unlocked else Color(color, 0.55)))
	var counter: Label = T.label(self, tr("PROG_COUNTER") % [progress, target], 13.0,
		TEXT if unlocked else TEXT_SECONDARY, 0.6)
	counter.name = "Counter"
	counter.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	ArcadeTypography.use_tabular(counter)
	bar.add_child(counter)
	if detail and unlocked:
		var date: Label = T.label(self, tr("PROG_UNLOCK_DATE") % Time.get_datetime_string_from_unix_time(
			int(definition["unlocked_at"]), true), 13.0, TEXT_SECONDARY)
		date.name = "UnlockDate"
		date.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(date)
	if not detail:
		card.make_pressable(tr(definition["title_key"]), 18.0)
		card.pressed.connect(func() -> void: inspected.emit(definition))
