class_name PremiumWalletPill
extends PanelContainer

## Header wallet: navy pill, purple outline, gold coin, bold balance, mint plus that opens the coin packs.
## Shows the local wallet as CosmeticService reports it; it never grants or changes currency.

signal add_pressed

const T = preload("res://ui/design_system/arena_premium_theme.gd")

var amount: Label
var add_button: Button
var _balance: int = -1


func _init() -> void:
	name = "WalletPill"
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shell := StyleBoxFlat.new()
	shell.bg_color = Color("#111433", 0.92)
	shell.border_color = Color("#6A4BD8")
	shell.set_border_width_all(maxi(2, T.px(0.9)))
	shell.set_corner_radius_all(T.px(20))
	shell.content_margin_left = T.px(7)
	shell.content_margin_right = T.px(2)
	shell.shadow_color = Color(T.PURPLE, 0.25)
	shell.shadow_size = T.px(3)
	add_theme_stylebox_override("panel", shell)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(5))
	add_child(row)
	var coin := TextureRect.new()
	coin.name = "Coin"
	coin.texture = ShopProductIcons.texture_for("res://assets/home/coin.svg")
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.custom_minimum_size = Vector2.ONE * T.px(20)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(coin)
	amount = Label.new()
	amount.name = "Balance"
	amount.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	amount.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	amount.add_theme_font_size_override("font_size", T.px(14.5))
	amount.add_theme_color_override("font_color", T.TEXT)
	row.add_child(amount)
	add_button = Button.new()
	add_button.name = "AddCoins"
	add_button.flat = true
	add_button.focus_mode = Control.FOCUS_ALL
	add_button.icon = T.texture("plus")
	add_button.expand_icon = true
	add_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_button.custom_minimum_size = Vector2.ONE * T.px(T.TOUCH_MIN)
	add_button.add_theme_constant_override("icon_max_width", T.px(15))
	add_button.tooltip_text = "OS33_WALLET_ADD"
	add_button.accessibility_name = TranslationServer.translate("OS33_WALLET_ADD")
	add_button.pressed.connect(func() -> void: add_pressed.emit())
	row.add_child(add_button)


func _ready() -> void:
	amount.add_theme_font_override("font", T.font(self, 1.0))


## A short brightness pulse marks a changed balance (skipped with reduced motion).
func set_balance(value: int) -> void:
	amount.text = TranslationServer.translate("HOME_WALLET") % WalletChip.grouped(value)
	if _balance >= 0 and value != _balance and is_inside_tree() and not T.reduced_motion():
		amount.modulate = Color(1.4, 1.3, 0.8)
		amount.create_tween().tween_property(amount, "modulate", Color.WHITE, 0.22)
	_balance = value
