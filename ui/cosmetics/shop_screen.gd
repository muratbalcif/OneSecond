extends SafeScreen

enum View { SHOP, CUSTOMIZATION }

@export var page: StringName = &"shop"

var _content_list: GridContainer
var _wallet: Label
var _selected_category: int = -1
var _preview_label: Label
var _dialog: ConfirmationDialog
var _pending_offer: String = ""
var _tab_buttons: Array[Button] = []
var _featured: VBoxContainer
var _store: VBoxContainer
var _banner: VBoxContainer
var _dots: HBoxContainer
var _banner_index: int = 0
var _swipe_from: float = -1.0
var _ad_button: Button
var _ad_status: Label

const CATEGORY_NAMES: Array[String] = ["COS_CATEGORY_FEATURED", "COS_CATEGORY_THEMES", "COS_CATEGORY_SHAPES",
	"COS_CATEGORY_EFFECTS", "COS_CATEGORY_SOUNDS", "COS_CATEGORY_AVATARS", "COS_CATEGORY_FRAMES",
	"COS_CATEGORY_TITLES", "COS_CATEGORY_BADGES", "COS_CATEGORY_BUNDLES"]
const BUNDLES_TAB: int = 9


func _ready() -> void:
	super()
	_build()
	CosmeticService.changed.connect(_refresh)
	CosmeticService.purchase_completed.connect(_purchase_result)
	MonetizationService.availability_changed.connect(_update_ad_offer)
	MonetizationService.ad_provider.ad_event.connect(_on_ad_event)
	MonetizationService.reward_finished.connect(_on_reward_finished)
	_refresh()


func _build() -> void:
	var customization: bool = page == &"customization"
	header("COS_CUSTOMIZATION_TITLE" if customization else "COS_SHOP_TITLE", handle_back)
	var wallet_row := HBoxContainer.new()
	wallet_row.alignment = BoxContainer.ALIGNMENT_END
	content.add_child(wallet_row)
	var chip := WalletChip.new()
	wallet_row.add_child(chip)
	_wallet = chip.amount
	var tabs := ScrollContainer.new()
	tabs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	tabs.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.custom_minimum_size.y = 112
	content.add_child(tabs)
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 16)
	tabs.add_child(tab_row)
	for index: int in CATEGORY_NAMES.size():
		if customization and index == BUNDLES_TAB:
			continue
		var tab := Button.new()
		tab.text = "COS_CATEGORY_ALL" if customization and index == 0 else CATEGORY_NAMES[index]
		tab.custom_minimum_size = Vector2(0, 104)
		tab.add_theme_font_size_override("font_size", DesignTokens.BODY + 2)
		tab.add_theme_font_override("font", _bold(tab))
		tab.pressed.connect(_select_category.bind(index))
		tab_row.add_child(tab)
		_tab_buttons.append(tab)
	_preview_label = Label.new()
	_preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_label.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 4)
	_preview_label.add_theme_color_override("font_color", DesignTokens.PRIMARY)
	_preview_label.visible = false
	content.add_child(_preview_label)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(scroll)
	var page_body := VBoxContainer.new()
	page_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_body.add_theme_constant_override("separation", 24)
	scroll.add_child(page_body)
	_featured = VBoxContainer.new()
	_featured.add_theme_constant_override("separation", 20)
	page_body.add_child(_featured)
	_banner = VBoxContainer.new()
	_featured.add_child(_banner)
	_dots = HBoxContainer.new()
	_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	_dots.add_theme_constant_override("separation", 18)
	_featured.add_child(_dots)
	_featured.add_child(_ad_offer())
	var popular := Label.new()
	popular.text = "COS_POPULAR_ITEMS"
	popular.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	popular.add_theme_font_override("font", _bold(popular))
	_featured.add_child(popular)
	_content_list = GridContainer.new()
	_content_list.columns = 2
	_content_list.add_theme_constant_override("h_separation", 24)
	_content_list.add_theme_constant_override("v_separation", 24)
	_content_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_body.add_child(_content_list)
	_store = VBoxContainer.new()
	_store.add_theme_constant_override("separation", 12)
	page_body.add_child(_store)
	_build_store()
	if customization:
		_add_button(page_body, "COS_RESET", CosmeticService.reset_loadout)
	_dialog = ConfirmationDialog.new()
	_dialog.title = tr("ACTION_CONFIRM")
	_dialog.cancel_button_text = tr("ACTION_CANCEL")
	# Wrap the message so the dialog stays inside narrow phone screens.
	_dialog.dialog_autowrap = true
	_dialog.get_label().add_theme_font_size_override("font_size", DesignTokens.BODY + 4)
	for choice: Button in [_dialog.get_ok_button(), _dialog.get_cancel_button()]:
		choice.custom_minimum_size = Vector2(260, 110)
		choice.add_theme_font_size_override("font_size", DesignTokens.BODY + 2)
	_dialog.confirmed.connect(_confirm_purchase)
	add_child(_dialog)


func _build_store() -> void:
	var store_title := Label.new()
	store_title.text = tr("MONETIZATION_STORE")
	store_title.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	store_title.add_theme_font_override("font", _bold(store_title))
	_store.add_child(store_title)
	for key: String in ["MONETIZATION_STORE_UNAVAILABLE", "COS_EARN_INFO"]:
		var note := Label.new()
		note.text = tr(key)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		note.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 2)
		note.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
		_store.add_child(note)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	_store.add_child(buttons)
	_add_button(buttons, "MONETIZATION_REMOVE_ADS", func() -> void:
		MonetizationService.purchases.begin_purchase("onesecond_remove_ads"))
	_add_button(buttons, "MONETIZATION_RESTORE_PURCHASES", MonetizationService.purchases.restore_purchases)
	for button: Node in buttons.get_children():
		(button as Button).disabled = not MonetizationService.product_purchase_available()


func handle_back() -> void:
	SceneRouter.menu()


func _add_button(parent: Container, key: String, action: Callable) -> void:
	var button := ArcadeButton.new()
	button.text = tr(key)
	button.custom_minimum_size.y = DesignTokens.TOUCH
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.pressed.connect(action)
	parent.add_child(button)


func _select_category(index: int) -> void:
	_selected_category = index
	_refresh()


func _refresh() -> void:
	if not is_instance_valid(_content_list) or CosmeticService.catalog == null:
		return
	var customization: bool = page == &"customization"
	var category: int = maxi(0, _selected_category)
	for index: int in _tab_buttons.size():
		_style_tab(_tab_buttons[index], index == category)
	_wallet.text = tr("HOME_WALLET") % WalletChip.grouped(CosmeticService.wallet_balance())
	for child: Node in _content_list.get_children():
		_content_list.remove_child(child)
		child.queue_free()
	var featured: bool = category == 0 and not customization
	_featured.visible = featured and not CosmeticService.catalog.bundles.is_empty()
	_store.visible = featured
	_content_list.columns = 1 if category == BUNDLES_TAB else 2
	if featured:
		_show_banner()
		_update_ad_offer()
	if category == BUNDLES_TAB:
		for bundle: ShopBundle in CosmeticService.catalog.bundles:
			_content_list.add_child(_bundle_banner(bundle))
		return
	for item: CosmeticDefinition in CosmeticService.catalog.all_items():
		if category >= 1 and item.category != category - 1:
			continue
		if featured and item.unlock_policy != CosmeticDefinition.UnlockPolicy.COIN_PURCHASE:
			continue
		_add_item(item)


## Rewarded-ad card: watch an ad for the shop SC bonus, limited per day by the reward config.
func _ad_offer() -> PanelContainer:
	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#163A33")
	style.border_color = Color(DesignTokens.PRIMARY, 0.7)
	style.set_border_width_all(2)
	style.set_corner_radius_all(32)
	style.set_content_margin_all(24)
	card.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	card.add_child(row)
	var coin := TextureRect.new()
	coin.texture = load("res://assets/home/coin.svg") as Texture2D
	coin.custom_minimum_size = Vector2(88, 88)
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(coin)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(lines)
	var title := Label.new()
	title.text = "AD_FREE_SC"
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_font_override("font", _bold(title))
	lines.add_child(title)
	_ad_status = Label.new()
	_ad_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ad_status.add_theme_font_size_override("font_size", 28)
	_ad_status.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	lines.add_child(_ad_status)
	_ad_button = Button.new()
	_ad_button.icon = ArcadeIcons.texture(&"play")
	_ad_button.add_theme_constant_override("icon_max_width", 40)
	_ad_button.custom_minimum_size = Vector2(250, 112)
	_ad_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ad_button.add_theme_font_size_override("font_size", 34)
	_ad_button.add_theme_font_override("font", _bold(_ad_button))
	var ready := StyleBoxFlat.new()
	ready.bg_color = Color("#5BEBB0")
	ready.set_corner_radius_all(56)
	ready.content_margin_left = 24
	ready.content_margin_right = 28
	var waiting := ready.duplicate() as StyleBoxFlat
	waiting.bg_color = Color("#2A3045")
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
		_ad_button.add_theme_stylebox_override(state, ready)
	_ad_button.add_theme_stylebox_override("disabled", waiting)
	for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
		_ad_button.add_theme_color_override("font%s_color" % state, Color("#0B1F1A"))
	_ad_button.add_theme_color_override("icon_normal_color", Color("#0B1F1A"))
	_ad_button.pressed.connect(_watch_ad)
	row.add_child(_ad_button)
	return card


func _update_ad_offer() -> void:
	if not is_instance_valid(_ad_button):
		return
	var amount: int = int(load(MonetizationService.REWARD_CONFIG_PATH).get("shop_bonus_sc"))
	var remaining: int = MonetizationService.shop_bonus_remaining()
	var ready: bool = MonetizationService.rewarded_ready()
	_ad_button.text = tr("AD_REWARD_AMOUNT") % amount
	_ad_button.disabled = not ready or remaining <= 0
	if remaining <= 0:
		_ad_status.text = tr("AD_LIMIT_REACHED")
	elif ready:
		_ad_status.text = tr("AD_REMAINING_TODAY") % remaining
	else:
		_ad_status.text = tr("AD_LOADING")


func _watch_ad() -> void:
	if not MonetizationService.show_shop_bonus_ad():
		_preview_label.visible = true
		_preview_label.text = tr("AD_UNAVAILABLE")
		_update_ad_offer()


func _on_ad_event(_result: AdResult) -> void:
	_update_ad_offer()


func _on_reward_finished(reward_type: String, granted: bool) -> void:
	if reward_type != RewardedAdService.SHOP_BONUS:
		return
	_preview_label.visible = true
	_preview_label.text = tr("AD_REWARD_GRANTED") % int(load(MonetizationService.REWARD_CONFIG_PATH).get("shop_bonus_sc")) \
		if granted else tr("AD_REWARD_SKIPPED")
	_refresh()


func _style_tab(tab: Button, active: bool) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#173B33") if active else Color("#1A1F33")
	style.border_color = DesignTokens.PRIMARY if active else Color("#39435E")
	style.set_border_width_all(2)
	style.set_corner_radius_all(28)
	style.content_margin_left = 36
	style.content_margin_right = 36
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		tab.add_theme_stylebox_override(state, style)
	for state: String in ["", "_hover", "_pressed", "_hover_pressed"]:
		tab.add_theme_color_override("font%s_color" % state, DesignTokens.PRIMARY if active else DesignTokens.TEXT_PRIMARY)


func _show_banner() -> void:
	var bundles: Array = CosmeticService.catalog.bundles
	if bundles.is_empty():
		return
	_banner_index = posmod(_banner_index, bundles.size())
	for child: Node in _banner.get_children():
		_banner.remove_child(child)
		child.queue_free()
	var card: PanelContainer = _bundle_banner(bundles[_banner_index])
	card.gui_input.connect(_on_banner_input)
	_banner.add_child(card)
	for child: Node in _dots.get_children():
		_dots.remove_child(child)
		child.queue_free()
	for index: int in bundles.size():
		var dot := Button.new()
		dot.custom_minimum_size = Vector2(28, 28)
		dot.accessibility_name = tr(bundles[index].title_key)
		var style := StyleBoxFlat.new()
		style.bg_color = Color.WHITE if index == _banner_index else Color(1, 1, 1, 0.3)
		style.set_corner_radius_all(14)
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			dot.add_theme_stylebox_override(state, style)
		dot.pressed.connect(func() -> void:
			_banner_index = index
			_show_banner())
		_dots.add_child(dot)


func _on_banner_input(event: InputEvent) -> void:
	var pressed: bool
	var x: float
	if event is InputEventScreenTouch:
		pressed = (event as InputEventScreenTouch).pressed
		x = (event as InputEventScreenTouch).position.x
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		pressed = (event as InputEventMouseButton).pressed
		x = (event as InputEventMouseButton).position.x
	else:
		return
	if pressed:
		_swipe_from = x
	elif _swipe_from >= 0.0:
		var distance: float = x - _swipe_from
		_swipe_from = -1.0
		if absf(distance) > 80.0:
			_banner_index += -1 if distance > 0.0 else 1
			_show_banner()


func _bundle_banner(bundle: ShopBundle) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size.y = 440
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var art := StyleBoxTexture.new()
	var theme_name: String = bundle.bundle_id.to_lower().trim_suffix("_collection")
	var path: String = "res://assets/shop/banner_%s.svg" % theme_name
	art.texture = load(path if ResourceLoader.exists(path) else "res://assets/shop/banner_cyber.svg") as Texture2D
	art.set_texture_margin_all(40)
	art.set_content_margin_all(40)
	card.add_theme_stylebox_override("panel", art)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	card.add_child(body)
	var title := Label.new()
	title.text = tr(bundle.title_key)
	title.add_theme_font_size_override("font_size", DesignTokens.TITLE + 6)
	var italic := _bold(title)
	italic.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.22, 1), Vector2.ZERO)
	title.add_theme_font_override("font", italic)
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_outline_color", Color("#0E0A22", 0.6))
	body.add_child(title)
	var kinds := PackedStringArray()
	for id: String in bundle.item_ids:
		var item: CosmeticDefinition = CosmeticService.catalog.get_item(id)
		if item != null:
			kinds.append(tr("COS_KIND_" + item.category_key().to_upper()))
	var contents := Label.new()
	contents.text = " + ".join(kinds)
	contents.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	contents.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 6)
	contents.add_theme_font_override("font", _bold(contents))
	contents.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	contents.custom_minimum_size.x = 420
	body.add_child(contents)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(gap)
	var price: int = bundle.price_for_unowned(CosmeticService.catalog, CosmeticService.inventory.entitlements())
	var buy: Button = _price_pill(price, price <= 0)
	buy.pressed.connect(_ask_purchase.bind(bundle.bundle_id, price))
	body.add_child(buy)
	return card


func _price_pill(price: int, owned: bool) -> Button:
	var buy := Button.new()
	buy.text = tr("HOME_WALLET") % WalletChip.grouped(price) if not owned else tr("COS_OWNED")
	buy.icon = load("res://assets/home/coin.svg") as Texture2D if not owned else ArcadeIcons.texture(&"check")
	buy.add_theme_constant_override("icon_max_width", 48)
	buy.add_theme_constant_override("h_separation", 12)
	buy.add_theme_font_size_override("font_size", DesignTokens.BODY + 4)
	buy.add_theme_font_override("font", _bold(buy))
	buy.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	buy.custom_minimum_size = Vector2(320, 104)
	buy.disabled = owned
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color("#120B2A", 0.85)
	pill.border_color = DesignTokens.REWARD
	pill.set_border_width_all(4)
	pill.set_corner_radius_all(52)
	pill.content_margin_left = 28
	pill.content_margin_right = 32
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		buy.add_theme_stylebox_override(state, pill)
	buy.add_theme_color_override("font_color", Color("#FFF4D0"))
	buy.add_theme_color_override("font_disabled_color", DesignTokens.TEXT_SECONDARY)
	return buy


func _add_item(item: CosmeticDefinition) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#1A1F33")
	panel.border_color = Color("#323A57")
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(28)
	panel.set_content_margin_all(16)
	card.add_theme_stylebox_override("panel", panel)
	_content_list.add_child(card)
	var detail := VBoxContainer.new()
	detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail.add_theme_constant_override("separation", 12)
	card.add_child(detail)
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var backdrop := StyleBoxFlat.new()
	backdrop.bg_color = Color("#0F1222")
	backdrop.set_corner_radius_all(20)
	frame.add_theme_stylebox_override("panel", backdrop)
	frame.custom_minimum_size.y = 260
	detail.add_child(frame)
	var preview := TextureRect.new()
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if ResourceLoader.exists(item.preview_reference):
		preview.texture = load(item.preview_reference) as Texture2D
	frame.add_child(preview)
	var name_label := Label.new()
	name_label.text = tr(item.title_key)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.add_theme_font_size_override("font_size", DesignTokens.BODY + 2)
	name_label.add_theme_font_override("font", _bold(name_label))
	detail.add_child(name_label)
	var owned: bool = CosmeticService.owned(item.cosmetic_id)
	var equipped: bool = _is_equipped(item.cosmetic_id)
	var purchasable: bool = item.unlock_policy == CosmeticDefinition.UnlockPolicy.COIN_PURCHASE and page != &"customization"
	var status := HBoxContainer.new()
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.alignment = BoxContainer.ALIGNMENT_CENTER
	status.add_theme_constant_override("separation", 10)
	detail.add_child(status)
	var status_text := Label.new()
	status_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_text.add_theme_font_size_override("font_size", DesignTokens.BODY)
	var tap: Callable
	if owned:
		status_text.text = tr("COS_EQUIPPED") if equipped else tr("COS_EQUIP")
		status_text.add_theme_color_override("font_color", DesignTokens.PRIMARY if equipped else DesignTokens.TEXT_PRIMARY)
		tap = CosmeticService.equip.bind(item.cosmetic_id)
	elif purchasable:
		var coin := TextureRect.new()
		coin.texture = load("res://assets/home/coin.svg") as Texture2D
		coin.custom_minimum_size = Vector2(40, 40)
		coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		status.add_child(coin)
		status_text.text = tr("HOME_WALLET") % WalletChip.grouped(item.price_sc)
		status_text.add_theme_font_override("font", _bold(status_text))
		tap = _ask_purchase.bind(item.cosmetic_id, item.price_sc)
	else:
		status_text.text = tr("COS_METHOD_" + item.policy_key().to_upper())
		status_text.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
		status_text.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 2)
		status_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		status_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tap = _preview_item.bind(item)
	status.add_child(status_text)
	var select := Button.new()
	select.text = item.title_key
	select.clip_text = true
	select.accessibility_name = tr(item.title_key)
	for state: String in ["", "_hover", "_pressed", "_focus", "_hover_pressed"]:
		select.add_theme_color_override("font%s_color" % state, Color.TRANSPARENT)
	select.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	var glow := StyleBoxFlat.new()
	glow.bg_color = Color(1, 1, 1, 0.06)
	glow.set_corner_radius_all(28)
	for state: StringName in [&"hover", &"pressed", &"hover_pressed"]:
		select.add_theme_stylebox_override(state, glow)
	select.pressed.connect(func() -> void:
		_preview_item(item)
		if tap != Callable() and not (owned and equipped):
			tap.call())
	card.add_child(select)


func _bold(host: Control) -> FontVariation:
	var bold := FontVariation.new()
	bold.base_font = host.get_theme_default_font()
	bold.variation_embolden = 0.8
	return bold


func _is_equipped(id: String) -> bool:
	return id in [CosmeticService.loadout.theme_id, CosmeticService.loadout.shape_pack_id,
		CosmeticService.loadout.effect_pack_id, CosmeticService.loadout.sound_pack_id,
		CosmeticService.loadout.avatar_id, CosmeticService.loadout.frame_id, CosmeticService.loadout.title_id] \
		or CosmeticService.loadout.badge_ids.has(id)


func _preview_item(item: CosmeticDefinition) -> void:
	_preview_label.visible = true
	_preview_label.text = tr("COS_PREVIEWING") % tr(item.title_key)
	var theme_preview: ThemeDefinition = CosmeticService.theme_preview(item.cosmetic_id)
	if theme_preview != null:
		_preview_label.add_theme_color_override("font_color", theme_preview.primary_accent)
	elif item.category == CosmeticDefinition.Category.SOUND:
		AudioService.play_pack_preview(item.cosmetic_id)


func _ask_purchase(offer: String, price: int) -> void:
	if price <= 0:
		_preview_label.visible = true
		_preview_label.text = tr("COS_ALREADY_OWNED")
		return
	_pending_offer = offer
	_dialog.dialog_text = tr("COS_CONFIRM_PURCHASE") % [price, CosmeticService.wallet_balance(), CosmeticService.wallet_balance() - price]
	_dialog.ok_button_text = tr("COS_BUY_FOR") % price
	_dialog.popup_centered(Vector2i(roundi(get_viewport_rect().size.x * 0.86), 400))


func _confirm_purchase() -> void:
	var result: Dictionary = CosmeticService.purchase(_pending_offer)
	_preview_label.visible = true
	if result.get("status") == EconomyService.RESULT_SUCCESS:
		_preview_label.text = tr("COS_PURCHASE_SUCCESS")
	else:
		_preview_label.text = tr("COS_PURCHASE_" + str(result.get("status", "TRANSACTION_FAILED")))
	_refresh()


func _purchase_result(_result: Dictionary) -> void:
	_refresh()


func _exit_tree() -> void:
	AudioService.stop_pack_preview()
