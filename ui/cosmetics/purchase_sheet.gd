class_name PurchaseSheet
extends Control

## In-app purchase confirmation: dimmed backdrop, centred neon card, price and balance, buy/cancel.

signal confirmed
signal get_more_sc_pressed
signal closed

const INK: Color = Color("#0B1F1A")

var _title: Label
var _price: Label
var _balance: Label
var buy_button: Button
var cancel_button: Button
var get_more_button: Button
var _return_offer: String = ""
var _return_price: int = 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 10
	hide()
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#1A1F38")
	style.border_color = Color(DesignTokens.REWARD, 0.6)
	style.set_border_width_all(3)
	style.set_corner_radius_all(48)
	style.set_content_margin_all(40)
	style.shadow_color = Color(DesignTokens.REWARD, 0.18)
	style.shadow_size = 36
	card.add_theme_stylebox_override("panel", style)
	card.custom_minimum_size.x = 880
	center.add_child(card)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	card.add_child(body)
	var heading := Label.new()
	heading.text = "ACTION_CONFIRM"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 34)
	heading.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	body.add_child(heading)
	_title = _bold_label(body, 56, DesignTokens.TEXT_PRIMARY)
	var price_row := HBoxContainer.new()
	price_row.alignment = BoxContainer.ALIGNMENT_CENTER
	price_row.add_theme_constant_override("separation", 16)
	body.add_child(price_row)
	var coin := TextureRect.new()
	coin.texture = load("res://assets/home/coin.svg") as Texture2D
	coin.custom_minimum_size = Vector2(80, 80)
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	price_row.add_child(coin)
	_price = _bold_label(price_row, 84, DesignTokens.REWARD)
	_price.autowrap_mode = TextServer.AUTOWRAP_OFF
	_balance = Label.new()
	_balance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_balance.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_balance.add_theme_font_size_override("font_size", 32)
	_balance.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	body.add_child(_balance)
	buy_button = _button(body, true)
	buy_button.pressed.connect(func() -> void:
		hide()
		confirmed.emit())
	get_more_button = _button(body, true)
	get_more_button.text = "MONETIZATION_GET_MORE_SC"
	get_more_button.visible = false
	get_more_button.pressed.connect(func() -> void:
		hide()
		get_more_sc_pressed.emit())
	cancel_button = _button(body, false)
	cancel_button.text = "ACTION_CANCEL"
	cancel_button.pressed.connect(func() -> void:
		hide()
		closed.emit())


func open(item_name: String, price: int, balance: int, offer_id: String = "") -> void:
	_title.text = item_name
	_price.text = WalletChip.grouped(price) + " SC"
	_return_offer = offer_id
	_return_price = price
	var affordable: bool = balance >= price
	var missing: int = maxi(0, price - balance)
	if affordable:
		_balance.text = tr("COS_CONFIRM_PURCHASE") % [price, balance, balance - price]
		_balance.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
		buy_button.visible = true
		buy_button.disabled = false
		buy_button.text = tr("COS_BUY_FOR") % price
		get_more_button.visible = false
	else:
		_balance.text = tr("MONETIZATION_INSUFFICIENT_DETAIL") % [balance, price, missing]
		_balance.add_theme_color_override("font_color", DesignTokens.ERROR)
		buy_button.visible = false
		get_more_button.visible = true
		get_more_button.disabled = false
	show()


func return_offer() -> String:
	return _return_offer


func return_price() -> int:
	return _return_price


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.07, 0.75))


func _bold_label(parent: Container, font_size: int, color: Color) -> Label:
	var item := Label.new()
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", color)
	item.add_theme_font_override("font", _bold(item))
	parent.add_child(item)
	return item


func _button(parent: Container, primary: bool) -> Button:
	var item := Button.new()
	item.custom_minimum_size.y = 156 if primary else 124
	item.add_theme_font_size_override("font_size", 44 if primary else 36)
	item.add_theme_font_override("font", _bold(item))
	var ink: Color = INK if primary else DesignTokens.TEXT_PRIMARY
	for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
		item.add_theme_color_override("font%s_color" % state, ink)
	item.add_theme_color_override("font_disabled_color", DesignTokens.TEXT_SECONDARY)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var face := StyleBoxFlat.new()
		face.bg_color = (Color("#5BEBB0") if primary else Color("#252B47")).darkened(
			0.12 if state in [&"pressed", &"hover_pressed"] else 0.0)
		if state == &"disabled":
			face.bg_color = Color("#2A3045")
		face.border_color = Color("#B6FFE2") if primary else Color("#3A4366")
		face.set_border_width_all(3)
		face.set_corner_radius_all(78 if primary else 36)
		item.add_theme_stylebox_override(state, face)
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = DesignTokens.ACCENT
	ring.set_border_width_all(4)
	ring.set_corner_radius_all(78 if primary else 36)
	ring.set_expand_margin_all(4)
	item.add_theme_stylebox_override("focus", ring)
	parent.add_child(item)
	return item


func _bold(host: Control) -> FontVariation:
	var bold := FontVariation.new()
	bold.base_font = host.get_theme_default_font()
	bold.variation_embolden = 0.8
	return bold
