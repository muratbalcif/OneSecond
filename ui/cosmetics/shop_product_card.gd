class_name ShopProductCard
extends PanelContainer

signal preview_requested
signal action_requested

var _thumb: TextureRect
var _name: Label
var _rarity: Label
var _status: Label
var _action: Button
var _built: bool = false
var _press_position: Vector2 = Vector2.INF

const TAP_SLOP := 24.0


func _init() -> void:
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	# PASS: drags on the card body must still reach the shop ScrollContainer.
	mouse_filter = Control.MOUSE_FILTER_PASS
	add_theme_stylebox_override("panel", ShopDesign.panel(ShopDesign.SURFACE, ShopDesign.BORDER, 28, 14))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var detail := VBoxContainer.new()
	detail.add_theme_constant_override("separation", 10)
	add_child(detail)
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", ShopDesign.panel(ShopDesign.BACKGROUND, ShopDesign.BORDER, 20, 8))
	frame.custom_minimum_size.y = 220
	detail.add_child(frame)
	_thumb = TextureRect.new()
	_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_thumb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.add_child(_thumb)
	_name = Label.new()
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name.add_theme_font_size_override("font_size", DesignTokens.BODY + 2)
	_name.add_theme_color_override("font_color", ShopDesign.TEXT_PRIMARY)
	detail.add_child(_name)
	_rarity = Label.new()
	_rarity.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rarity.add_theme_font_size_override("font_size", DesignTokens.CAPTION)
	detail.add_child(_rarity)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 2)
	detail.add_child(_status)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	detail.add_child(row)
	var preview := ArcadeButton.new()
	preview.text = tr("COS_PREVIEW")
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.custom_minimum_size.y = 88
	preview.pressed.connect(func() -> void: preview_requested.emit())
	row.add_child(preview)
	_action = ArcadeButton.new()
	_action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action.custom_minimum_size.y = 88
	_action.pressed.connect(func() -> void: action_requested.emit())
	row.add_child(_action)
	gui_input.connect(_on_gui_input)


func configure_cosmetic(item: CosmeticDefinition, owned: bool, equipped: bool, purchasable: bool) -> void:
	_thumb.texture = ShopProductIcons.texture_for_offer(item.cosmetic_id)
	_name.text = tr(item.title_key)
	_rarity.text = tr("COS_RARITY_" + item.rarity_key().to_upper())
	_rarity.add_theme_color_override("font_color", ShopDesign.rarity_color(item.rarity))
	if owned and equipped:
		_status.text = tr("COS_EQUIPPED")
		_status.add_theme_color_override("font_color", ShopDesign.PRIMARY)
		_action.text = tr("COS_EQUIPPED")
		_action.disabled = true
	elif owned:
		_status.text = tr("COS_OWNED")
		_status.add_theme_color_override("font_color", ShopDesign.PRIMARY)
		_action.text = tr("COS_EQUIP")
		_action.disabled = false
	elif purchasable:
		_status.text = tr("HOME_WALLET") % _grouped(item.price_sc)
		_status.add_theme_color_override("font_color", ShopDesign.GOLD)
		_action.text = tr("SHOP_BUY")
		_action.disabled = false
	else:
		_status.text = tr("COS_METHOD_" + item.policy_key().to_upper())
		_status.add_theme_color_override("font_color", ShopDesign.TEXT_SECONDARY)
		_action.text = tr("COS_PREVIEW")
		_action.disabled = false


func configure_iap(product_id: String, title_key: String, price_text: String, owned: bool, best_value: bool) -> void:
	_thumb.texture = ShopProductIcons.texture_for_offer(product_id)
	_name.text = tr(title_key)
	_rarity.text = tr("MONETIZATION_BEST_VALUE") if best_value else ""
	_rarity.add_theme_color_override("font_color", ShopDesign.GOLD)
	_rarity.visible = best_value
	if owned:
		_status.text = tr("COS_OWNED")
		_action.text = tr("COS_OWNED")
		_action.disabled = true
	else:
		var unavailable: bool = price_text == tr("MONETIZATION_PRICE_UNAVAILABLE")
		_status.text = price_text
		_action.text = price_text if unavailable else tr("SHOP_BUY")
		_action.disabled = unavailable


func _on_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return
	# Open on release, and only for a tap: a touch-scroll drag must never open the preview.
	if event.pressed:
		_press_position = event.global_position
	elif _press_position.distance_to(event.global_position) <= TAP_SLOP and get_global_rect().has_point(event.global_position):
		preview_requested.emit()


func _grouped(amount: int) -> String:
	var raw := str(amount)
	var out := ""
	var count: int = 0
	for i: int in range(raw.length() - 1, -1, -1):
		if count == 3:
			out = "," + out
			count = 0
		out = raw[i] + out
		count += 1
	return out
