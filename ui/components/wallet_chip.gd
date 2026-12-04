class_name WalletChip
extends Button

var amount: Label


func _ready() -> void:
	custom_minimum_size.y = 96
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var chip := StyleBoxFlat.new()
	chip.bg_color = Color("#151A2E")
	chip.border_color = Color("#2E3654")
	chip.set_border_width_all(2)
	chip.set_corner_radius_all(48)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		add_theme_stylebox_override(state, chip)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon(row, "coin", 56)
	amount = Label.new()
	amount.add_theme_font_size_override("font_size", DesignTokens.BODY)
	var bold := FontVariation.new()
	bold.base_font = amount.get_theme_default_font()
	bold.variation_embolden = 0.8
	amount.add_theme_font_override("font", bold)
	row.add_child(amount)
	_icon(row, "plus", 36)
	pressed.connect(SceneRouter.shop_sc)
	CosmeticService.changed.connect(refresh)
	refresh()


func refresh() -> void:
	amount.text = tr("HOME_WALLET") % grouped(CosmeticService.wallet_balance())
	accessibility_name = amount.text
	custom_minimum_size.x = amount.get_combined_minimum_size().x + 56 + 36 + 24 + 48


static func grouped(value: int) -> String:
	var digits: String = str(absi(value))
	var separator: String = "." if TranslationServer.get_locale().begins_with("tr") else ","
	var index: int = digits.length() - 3
	while index > 0:
		digits = digits.insert(index, separator)
		index -= 3
	return ("-" if value < 0 else "") + digits


func _icon(parent: HBoxContainer, art: String, edge: int) -> void:
	var icon := TextureRect.new()
	icon.texture = load("res://assets/home/%s.svg" % art) as Texture2D
	icon.custom_minimum_size = Vector2(edge, edge)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
