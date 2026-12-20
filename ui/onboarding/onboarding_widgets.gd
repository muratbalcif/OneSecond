class_name OnboardingWidgets
extends RefCounted

## Premium building blocks for the onboarding flow (reference width 390 logical units through
## ArenaPremiumTheme.px): text, art, CTA, animated step dots, speed cards, starter reward card.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const ART: String = "res://assets/onboarding/"
const BG: Color = Color("#0B1020")
const SURFACE: Color = Color("#151B30")
const MINT: Color = Color("#5CF2C2")
const CYAN: Color = Color("#22D3EE")
const PURPLE: Color = Color("#8B5CF6")
const PINK: Color = Color("#FF4D8D")
const GOLD: Color = Color("#FFD166")
const TEXT: Color = Color("#F5F7FF")
const TEXT_SECONDARY: Color = Color("#A8B2CC")
const RELAXED: Color = Color("#4ADE80")
const EXTREME: Color = Color("#FF6A3D")


static func texture(id: String) -> Texture2D:
	return load(ART + id + ".svg") as Texture2D


static func label(parent: Container, text: String, logical_size: float, color: Color = TEXT,
		weight: float = 0.0) -> Label:
	var item: Label = T.label(parent, text, logical_size, color, weight)
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(item)
	return item


static func art(parent: Container, image: Texture2D, logical_height: float, node_name: String = "Art") -> TextureRect:
	var rect := TextureRect.new()
	rect.name = node_name
	rect.texture = image
	rect.custom_minimum_size.y = T.px(logical_height)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	return rect


static func spring(parent: Container, weight: float = 1.0) -> Control:
	var item := Control.new()
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.size_flags_vertical = Control.SIZE_EXPAND_FILL
	item.size_flags_stretch_ratio = weight
	parent.add_child(item)
	return item


## Mint CTA with the arrow after the text (reference "Let's Play →").
static func cta(key: String, run: Callable) -> NeonButton:
	var button: NeonButton = GameModesKit.primary_button(key, 58.0, "chevron_right")
	button.name = "PrimaryButton"
	var glyph := button.find_child("Glyph", true, false) as Control
	if glyph != null:
		glyph.get_parent().move_child(glyph, -1)
	button.pressed.connect(run)
	return button


static func pill(host: Control, text: String, color: Color, logical_size: float = 13.0) -> PanelContainer:
	var item := PanelContainer.new()
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var face := StyleBoxFlat.new()
	face.bg_color = Color(color, 0.18)
	face.border_color = color
	face.set_border_width_all(maxi(2, T.px(1)))
	face.set_corner_radius_all(T.px(14))
	face.content_margin_left = T.px(12)
	face.content_margin_right = T.px(12)
	face.content_margin_top = T.px(3)
	face.content_margin_bottom = T.px(3)
	item.add_theme_stylebox_override("panel", face)
	var text_label: Label = T.label(host, text, logical_size, color.lightened(0.35), 0.8)
	text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.add_child(text_label)
	return item


## Animated step indicator: the active step is a wide mint pill, the others small dots.
static func dots(parent: Container, count: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "StepDots"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(6))
	parent.add_child(row)
	for index: int in count:
		var dot := Panel.new()
		dot.name = "Dot_%d" % index
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.custom_minimum_size = Vector2.ONE * T.px(8)
		row.add_child(dot)
	return row


static func set_step(row: HBoxContainer, step: int, animate: bool) -> void:
	for index: int in row.get_child_count():
		var dot := row.get_child(index) as Panel
		var active: bool = index == step
		var style := StyleBoxFlat.new()
		style.bg_color = MINT if active else Color(TEXT_SECONDARY, 0.35)
		style.set_corner_radius_all(T.px(4))
		if active:
			style.shadow_color = Color(MINT, 0.5)
			style.shadow_size = T.px(4)
		dot.add_theme_stylebox_override("panel", style)
		var width: float = T.px(22 if active else 8)
		if animate:
			dot.create_tween().tween_property(dot, "custom_minimum_size:x", width, 0.22) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			dot.custom_minimum_size.x = width
		dot.set_meta("active", active)


## Tall illustrated speed card: icon, title, duration chip, short description, selected check.
static func speed_card(option: Dictionary, selected: bool, on_select: Callable) -> GradientCard:
	var tone: Color = option["tone"]
	var params: Dictionary = T.gm_card(tone if selected else Color(tone, 0.45),
		tone.darkened(0.35) if selected else Color("#2A3250"), 0.42 if selected else 0.0, 20.0)
	params["fill_a"] = SURFACE.lerp(tone, 0.16 if selected else 0.06)
	params["fill_b"] = BG.lerp(tone, 0.05)
	params["spot_a"] = Color(tone, 0.2 if selected else 0.06)
	params["border_width"] = 2.0 if selected else 1.2
	var card := GradientCard.new(params, Vector4(8, 14, 8, 12))
	card.name = "Speed_%d" % int(option["ms"])
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_meta("selected", selected)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(6))
	card.content.add_child(column)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.alignment = BoxContainer.ALIGNMENT_CENTER
	heading.add_theme_constant_override("separation", T.px(6))
	column.add_child(heading)
	var icon: TextureRect = art(heading, texture(String(option["icon"])), 32.0, "Icon")
	icon.custom_minimum_size = Vector2.ONE * T.px(32)
	icon.modulate = Color.WHITE if selected else Color(1, 1, 1, 0.85)
	var title_key: String = PlayLevel.label_key(option["id"])
	var title: Label = T.label(card, title_key, 18.0, TEXT, 1.0)
	title.name = "Title"
	heading.add_child(title)
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var face := StyleBoxFlat.new()
	face.bg_color = Color(BG, 0.7)
	face.border_color = Color(tone, 0.6)
	face.set_border_width_all(maxi(1, T.px(0.8)))
	face.set_corner_radius_all(T.px(8))
	face.content_margin_left = T.px(8)
	face.content_margin_right = T.px(8)
	face.content_margin_top = T.px(2)
	face.content_margin_bottom = T.px(2)
	chip.add_theme_stylebox_override("panel", face)
	column.add_child(chip)
	var duration: Label = T.label(card, String(RoundDuration.label_key(option["ms"])), 13.5, TEXT, 0.8)
	duration.name = "Duration"
	chip.add_child(duration)
	var body: Label = label(column, String(option["body"]), 12.5, TEXT_SECONDARY)
	body.name = "Body"
	var mark := TextureRect.new()
	mark.name = "Selected"
	mark.texture = load("res://assets/achievements/ach_status_done.svg") as Texture2D
	mark.custom_minimum_size = Vector2.ONE * T.px(20)
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.modulate = tone
	mark.visible = selected
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(mark)
	card.make_pressable(title_key, 20.0)
	card.hit.toggle_mode = true
	card.hit.button_pressed = selected
	card.hit.custom_minimum_size.y = T.px(T.TOUCH_MIN)
	card.pressed.connect(on_select.bind(int(option["ms"])))
	return card


## Gold reward card: SC coin, "+100 SC", caption.
static func reward_card(parent: Container) -> GradientCard:
	var params: Dictionary = T.gm_card(GOLD, Color("#E9A52A"), 0.4, 20.0)
	params["fill_a"] = Color("#2A2418")
	params["fill_b"] = Color("#16182A")
	params["spot_a"] = Color(GOLD, 0.2)
	var card := GradientCard.new(params, Vector4(18, 12, 18, 12))
	card.name = "RewardCard"
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(14))
	card.content.add_child(row)
	var coin: TextureRect = T.icon("", 46)
	coin.texture = load("res://assets/home/coin.svg") as Texture2D
	row.add_child(coin)
	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", 0)
	row.add_child(copy)
	var amount: Label = T.label(card, "ONBOARD_REWARD_AMOUNT", 30.0, GOLD, 1.0)
	amount.name = "RewardAmount"
	amount.add_theme_color_override("font_shadow_color", Color(GOLD, 0.45))
	amount.add_theme_constant_override("shadow_outline_size", T.px(4))
	copy.add_child(amount)
	var caption: Label = T.label(card, "ONBOARD_REWARD_CAPTION", 14.0, TEXT_SECONDARY)
	copy.add_child(caption)
	return card
