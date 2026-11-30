extends SafeScreen

enum View { SHOP, CUSTOMIZATION }

@export var page: StringName = &"shop"

var _content_list: VBoxContainer
var _wallet: Label
var _selected_category: int = -1
var _preview_label: Label
var _dialog: ConfirmationDialog
var _pending_offer: String = ""

const CATEGORY_NAMES: Array[String] = ["COS_CATEGORY_FEATURED", "COS_CATEGORY_THEMES", "COS_CATEGORY_SHAPES",
	"COS_CATEGORY_EFFECTS", "COS_CATEGORY_SOUNDS", "COS_CATEGORY_AVATARS", "COS_CATEGORY_FRAMES",
	"COS_CATEGORY_TITLES", "COS_CATEGORY_BADGES", "COS_CATEGORY_BUNDLES"]


func _ready() -> void:
	super()
	_build()
	CosmeticService.changed.connect(_refresh)
	CosmeticService.purchase_completed.connect(_purchase_result)
	_refresh()


func _build() -> void:
	var top := HBoxContainer.new()
	content.add_child(top)
	var title := Label.new()
	title.text = tr("COS_CUSTOMIZATION_TITLE" if page == &"customization" else "COS_SHOP_TITLE")
	title.add_theme_font_size_override("font_size", DesignTokens.TITLE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_wallet = Label.new()
	_wallet.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	_wallet.add_theme_color_override("font_color", DesignTokens.REWARD)
	top.add_child(_wallet)
	var info := Label.new()
	info.text = tr("COS_EARN_INFO")
	info.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	content.add_child(info)
	var store := VBoxContainer.new()
	store.add_theme_constant_override("separation", 8)
	content.add_child(store)
	var store_title := Label.new()
	store_title.text = tr("MONETIZATION_STORE")
	store_title.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	store.add_child(store_title)
	var store_status := Label.new()
	store_status.text = tr("MONETIZATION_STORE_UNAVAILABLE")
	store_status.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	store.add_child(store_status)
	var remove_ads := Button.new()
	remove_ads.text = tr("MONETIZATION_REMOVE_ADS")
	remove_ads.custom_minimum_size.y = DesignTokens.TOUCH
	remove_ads.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	remove_ads.disabled = not MonetizationService.product_purchase_available()
	remove_ads.pressed.connect(func() -> void:
		MonetizationService.purchases.begin_purchase("onesecond_remove_ads"))
	store.add_child(remove_ads)
	var restore := Button.new()
	restore.text = tr("MONETIZATION_RESTORE_PURCHASES")
	restore.custom_minimum_size.y = DesignTokens.TOUCH
	restore.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restore.disabled = not MonetizationService.product_purchase_available()
	restore.pressed.connect(MonetizationService.purchases.restore_purchases)
	store.add_child(restore)
	var tabs := ScrollContainer.new()
	tabs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	tabs.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.custom_minimum_size.y = DesignTokens.TOUCH
	content.add_child(tabs)
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	tabs.add_child(tab_row)
	for index: int in CATEGORY_NAMES.size():
		var button := Button.new()
		button.text = tr(CATEGORY_NAMES[index])
		button.custom_minimum_size = Vector2(220, DesignTokens.TOUCH)
		button.pressed.connect(_select_category.bind(index))
		tab_row.add_child(button)
	_preview_label = Label.new()
	_preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_label.add_theme_font_size_override("font_size", DesignTokens.BODY)
	content.add_child(_preview_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(scroll)
	_content_list = VBoxContainer.new()
	_content_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_list.add_theme_constant_override("separation", 12)
	scroll.add_child(_content_list)
	_dialog = ConfirmationDialog.new()
	_dialog.confirmed.connect(_confirm_purchase)
	add_child(_dialog)
	var footer := HBoxContainer.new()
	content.add_child(footer)
	if page == &"customization":
		_add_button(footer, "COS_RESET", CosmeticService.reset_loadout)
		_add_button(footer, "COS_GO_TO_SHOP", SceneRouter.shop)
	_add_button(footer, "ACTION_MENU", SceneRouter.menu)


func _add_button(parent: Container, key: String, action: Callable) -> void:
	var button := Button.new()
	button.text = tr(key)
	button.custom_minimum_size.y = DesignTokens.TOUCH
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)


func _select_category(index: int) -> void:
	_selected_category = index
	_refresh()


func _refresh() -> void:
	if not is_instance_valid(_content_list) or CosmeticService.catalog == null:
		return
	_wallet.text = tr("OS11_WALLET_BALANCE") % CosmeticService.wallet_balance()
	for child: Node in _content_list.get_children():
		child.queue_free()
	var customization: bool = page == &"customization"
	if not customization and (_selected_category == -1 or _selected_category == 9):
		for bundle: ShopBundle in CosmeticService.catalog.bundles:
			_add_bundle(bundle)
	if _selected_category == 9:
		return
	if not customization and _selected_category == 0:
		_selected_category = -1
	for item: CosmeticDefinition in CosmeticService.catalog.all_items():
		if _selected_category >= 1 and _selected_category <= 8 and item.category != _selected_category - 1:
			continue
		if customization and _selected_category >= 1 and item.category != _selected_category - 1:
			continue
		_add_item(item)


func _add_bundle(bundle: ShopBundle) -> void:
	var card := PanelContainer.new()
	_content_list.add_child(card)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	card.add_child(body)
	var name := Label.new()
	name.text = tr(bundle.title_key)
	name.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	body.add_child(name)
	var included := PackedStringArray()
	for id: String in bundle.item_ids:
		var item: CosmeticDefinition = CosmeticService.catalog.get_item(id)
		if item != null:
			included.append(tr(item.title_key) + (" ✓" if CosmeticService.owned(id) else ""))
	var details := Label.new()
	details.text = ", ".join(included)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(details)
	var button := Button.new()
	button.text = tr("COS_BUY_FOR") % bundle.price_for_unowned(CosmeticService.catalog, CosmeticService.inventory.entitlements())
	button.custom_minimum_size.y = DesignTokens.TOUCH
	button.pressed.connect(_ask_purchase.bind(bundle.bundle_id, bundle.price_for_unowned(CosmeticService.catalog, CosmeticService.inventory.entitlements())))
	button.disabled = bundle.price_for_unowned(CosmeticService.catalog, CosmeticService.inventory.entitlements()) <= 0
	body.add_child(button)


func _add_item(item: CosmeticDefinition) -> void:
	var card := PanelContainer.new()
	card.custom_minimum_size.y = 192
	_content_list.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	var preview := TextureRect.new()
	preview.custom_minimum_size = Vector2(144, 144)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if ResourceLoader.exists(item.preview_reference):
		preview.texture = load(item.preview_reference) as Texture2D
	row.add_child(preview)
	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(detail)
	var name := Label.new()
	name.text = tr(item.title_key)
	name.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	detail.add_child(name)
	var description := Label.new()
	description.text = tr(item.description_key)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	detail.add_child(description)
	var owned: bool = CosmeticService.owned(item.cosmetic_id)
	var equipped: bool = _is_equipped(item.cosmetic_id)
	var preview_button := Button.new()
	preview_button.text = tr("COS_PREVIEW")
	preview_button.custom_minimum_size = Vector2(200, DesignTokens.TOUCH)
	preview_button.pressed.connect(_preview_item.bind(item))
	detail.add_child(preview_button)
	var action := Button.new()
	if owned:
		action.text = tr("COS_EQUIPPED") if equipped else tr("COS_EQUIP")
		action.pressed.connect(CosmeticService.equip.bind(item.cosmetic_id))
	elif item.unlock_policy == CosmeticDefinition.UnlockPolicy.COIN_PURCHASE and page != &"customization":
		action.text = tr("COS_BUY_FOR") % item.price_sc
		action.pressed.connect(_ask_purchase.bind(item.cosmetic_id, item.price_sc))
	else:
		action.text = tr("COS_METHOD_" + item.policy_key().to_upper())
		action.pressed.connect(_preview_item.bind(item))
	action.custom_minimum_size = Vector2(260, DesignTokens.TOUCH)
	detail.add_child(action)


func _is_equipped(id: String) -> bool:
	return id in [CosmeticService.loadout.theme_id, CosmeticService.loadout.shape_pack_id,
		CosmeticService.loadout.effect_pack_id, CosmeticService.loadout.sound_pack_id,
		CosmeticService.loadout.avatar_id, CosmeticService.loadout.frame_id, CosmeticService.loadout.title_id] \
		or CosmeticService.loadout.badge_ids.has(id)


func _preview_item(item: CosmeticDefinition) -> void:
	_preview_label.text = tr("COS_PREVIEWING") % tr(item.title_key)
	var theme_preview: ThemeDefinition = CosmeticService.theme_preview(item.cosmetic_id)
	if theme_preview != null:
		_preview_label.add_theme_color_override("font_color", theme_preview.primary_accent)
	elif item.category == CosmeticDefinition.Category.SOUND:
		AudioService.play_pack_preview(item.cosmetic_id)


func _ask_purchase(offer: String, price: int) -> void:
	if price <= 0:
		_preview_label.text = tr("COS_ALREADY_OWNED")
		return
	_pending_offer = offer
	_dialog.dialog_text = tr("COS_CONFIRM_PURCHASE") % [price, CosmeticService.wallet_balance(), CosmeticService.wallet_balance() - price]
	_dialog.popup_centered()


func _confirm_purchase() -> void:
	var result: Dictionary = CosmeticService.purchase(_pending_offer)
	if result.get("status") == EconomyService.RESULT_SUCCESS:
		_preview_label.text = tr("COS_PURCHASE_SUCCESS")
	else:
		_preview_label.text = tr("COS_PURCHASE_" + str(result.get("status", "TRANSACTION_FAILED")))
	_refresh()


func _purchase_result(_result: Dictionary) -> void:
	_refresh()


func _exit_tree() -> void:
	AudioService.stop_pack_preview()
