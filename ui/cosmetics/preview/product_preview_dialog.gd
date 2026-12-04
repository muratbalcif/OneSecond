class_name ProductPreviewDialog
extends CanvasLayer

signal buy_sc(offer_id: String, price: int)
signal buy_iap(product_id: String)
signal equip_requested(cosmetic_id: String)
signal closed

var _dim: ColorRect
var _sheet: PanelContainer
var _scroll: ScrollContainer
var _body: VBoxContainer
var _preview_host: VBoxContainer
var _title: Label
var _desc: Label
var _meta: Label
var _action: ArcadeButton
var _secondary: ArcadeButton
var _close: ArcadeButton
var _kind: StringName = &""
var _offer_id: String = ""
var _price_sc: int = 0
var _active_renderer: Node = null


func _ready() -> void:
	layer = 40
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.72)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close())
	add_child(_dim)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_sheet = PanelContainer.new()
	_sheet.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_sheet.anchor_top = 0.18
	_sheet.offset_left = 16
	_sheet.offset_right = -16
	_sheet.offset_bottom = -16
	_sheet.add_theme_stylebox_override("panel", ShopDesign.panel(ShopDesign.SURFACE, ShopDesign.BORDER, 32, 20))
	root.add_child(_sheet)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 16)
	_sheet.add_child(outer)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 14)
	_scroll.add_child(_body)
	# Container host: tall renderers grow the sheet instead of overlapping the title.
	_preview_host = VBoxContainer.new()
	_preview_host.custom_minimum_size = Vector2(0, 420)
	_preview_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(_preview_host)
	_title = Label.new()
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	_title.add_theme_color_override("font_color", ShopDesign.TEXT_PRIMARY)
	_body.add_child(_title)
	_meta = Label.new()
	_meta.add_theme_font_size_override("font_size", DesignTokens.CAPTION)
	_meta.add_theme_color_override("font_color", ShopDesign.CYAN)
	_body.add_child(_meta)
	_desc = Label.new()
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.add_theme_font_size_override("font_size", DesignTokens.BODY)
	_desc.add_theme_color_override("font_color", ShopDesign.TEXT_SECONDARY)
	_body.add_child(_desc)
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	outer.add_child(actions)
	_secondary = ArcadeButton.new()
	_secondary.custom_minimum_size.y = DesignTokens.TOUCH
	_secondary.visible = false
	actions.add_child(_secondary)
	_action = ArcadeButton.new()
	_action.custom_minimum_size.y = DesignTokens.TOUCH
	actions.add_child(_action)
	_close = ArcadeButton.new()
	_close.text = tr("SHOP_CLOSE")
	_close.custom_minimum_size.y = DesignTokens.TOUCH
	_close.pressed.connect(close)
	actions.add_child(_close)
	visible = false


func open_cosmetic(item: CosmeticDefinition, owned: bool, equipped: bool, purchasable: bool) -> void:
	_cleanup_renderer()
	_kind = &"cosmetic"
	_offer_id = item.cosmetic_id
	_price_sc = item.price_sc
	_title.text = tr(item.title_key)
	_desc.text = tr(item.description_key)
	_meta.text = "%s · %s" % [tr("COS_RARITY_" + item.rarity_key().to_upper()), tr("COS_OWNED") if owned else tr("SHOP_NOT_OWNED")]
	_meta.add_theme_color_override("font_color", ShopDesign.rarity_color(item.rarity))
	_secondary.visible = false
	_mount_cosmetic_renderer(item)
	_wire_cosmetic_actions(item, owned, equipped, purchasable)
	_show()


func open_bundle(bundle: ShopBundle, price: int) -> void:
	_cleanup_renderer()
	_kind = &"bundle"
	_offer_id = bundle.bundle_id
	_price_sc = price
	_title.text = tr(bundle.title_key)
	_desc.text = tr(bundle.description_key)
	_meta.text = tr("SHOP_INCLUDED_ITEMS")
	var renderer := BundlePreviewRenderer.new()
	renderer.configure(bundle)
	renderer.item_pressed.connect(func(cosmetic_id: String) -> void:
		var item: CosmeticDefinition = ShopServices.cosmetics().catalog.get_item(cosmetic_id)
		if item != null:
			_open_bundle_item(item, bundle, price))
	_attach_renderer(renderer)
	_secondary.visible = false
	_clear_action()
	_action.text = tr("COS_BUY_FOR") % price if price > 0 else tr("COS_OWNED")
	_action.disabled = price <= 0
	if price > 0:
		_action.pressed.connect(func() -> void: buy_sc.emit(bundle.bundle_id, price))
	_show()


func _open_bundle_item(item: CosmeticDefinition, bundle: ShopBundle, price: int) -> void:
	var cosmetics: Node = ShopServices.cosmetics()
	var owned: bool = cosmetics.owned(item.cosmetic_id)
	var loadout: Dictionary = cosmetics.loadout.to_dictionary()
	open_cosmetic(item, owned, owned and _loadout_has(loadout, item.cosmetic_id), false)
	_secondary.visible = true
	_secondary.text = tr("SHOP_BACK_TO_BUNDLE")
	_clear_secondary()
	_secondary.pressed.connect(open_bundle.bind(bundle, price))


func _loadout_has(loadout: Dictionary, cosmetic_id: String) -> bool:
	for value: Variant in loadout.values():
		if value is String and value == cosmetic_id:
			return true
		if (value is Array or value is PackedStringArray) and cosmetic_id in value:
			return true
	return false


func open_iap(product_id: String) -> void:
	_cleanup_renderer()
	_kind = &"iap"
	_offer_id = product_id
	_price_sc = 0
	var catalog: MonetizationProductCatalog = load("res://data/monetization/product_catalog.tres")
	var definition: PurchaseProduct = catalog.get_product(product_id) if catalog != null else null
	_title.text = tr(definition.display_name_key) if definition != null else product_id
	_desc.text = tr(definition.description_key) if definition != null else ""
	_meta.text = tr("MONETIZATION_SECTION_SC") if product_id.begins_with("onesecond_coins_") else tr("MONETIZATION_SECTION_PREMIUM")
	if product_id.begins_with("onesecond_coins_"):
		var coins := CoinPackPreviewRenderer.new()
		coins.configure(product_id)
		_attach_renderer(coins)
	else:
		var premium := PremiumPreviewRenderer.new()
		premium.configure(product_id)
		_attach_renderer(premium)
	_secondary.visible = false
	_clear_action()
	var monetization: Node = ShopServices.monetization()
	var store_row: PurchaseResult = monetization.store_product(product_id) if monetization != null else null
	var player_id := ""
	var online: Node = ShopServices.online()
	if online != null and online.get("player") is Dictionary:
		player_id = str((online.player as Dictionary).get("id", ""))
	var owned: bool = definition != null and definition.product_type == "NON_CONSUMABLE" \
		and definition.entitlement_ids.size() > 0 and monetization != null and monetization.entitlements != null \
		and monetization.entitlements.has_entitlement(definition.entitlement_ids[0], player_id)
	if owned:
		_action.text = tr("COS_OWNED")
		_action.disabled = true
	elif store_row == null or store_row.localized_price.is_empty() or store_row.status != "AVAILABLE":
		_action.text = tr("MONETIZATION_PRICE_UNAVAILABLE")
		_action.disabled = true
	else:
		_action.text = store_row.localized_price
		_action.disabled = monetization == null or not monetization.product_purchase_available()
		_action.pressed.connect(func() -> void: buy_iap.emit(product_id))
	_show()


func close() -> void:
	_cleanup_renderer()
	visible = false
	closed.emit()


func _show() -> void:
	visible = true
	_scroll.scroll_vertical = 0


func _mount_cosmetic_renderer(item: CosmeticDefinition) -> void:
	match item.category:
		CosmeticDefinition.Category.THEME:
			var theme_def: ThemeDefinition = ShopServices.cosmetics().theme_preview(item.cosmetic_id)
			var renderer := ThemePreviewRenderer.new()
			renderer.configure(theme_def)
			_attach_renderer(renderer)
			_secondary.visible = true
			_secondary.text = tr("SHOP_REPLAY")
			_clear_secondary()
			_secondary.pressed.connect(renderer.toggle_outcome)
		CosmeticDefinition.Category.SHAPE:
			var skin: ShapeSkinDefinition = ShopServices.cosmetics().shape_skin_preview(item.cosmetic_id)
			var renderer := ShapePreviewRenderer.new()
			renderer.configure(skin)
			_attach_renderer(renderer)
		CosmeticDefinition.Category.EFFECT:
			var pack: EffectPackDefinition = ShopServices.cosmetics().effect_pack_preview(item.cosmetic_id)
			var renderer := EffectPreviewRenderer.new()
			renderer.configure(pack)
			_attach_renderer(renderer)
			_secondary.visible = true
			_secondary.text = tr("SHOP_TRY_EFFECT")
			_clear_secondary()
			_secondary.pressed.connect(renderer.replay)
		CosmeticDefinition.Category.SOUND:
			var renderer := SoundPreviewRenderer.new()
			renderer.configure(item.cosmetic_id)
			_attach_renderer(renderer)
		CosmeticDefinition.Category.AVATAR:
			var renderer := AvatarPreviewRenderer.new()
			renderer.configure(item.cosmetic_id)
			_attach_renderer(renderer)
		CosmeticDefinition.Category.FRAME:
			var renderer := FramePreviewRenderer.new()
			renderer.configure(item.cosmetic_id)
			_attach_renderer(renderer)
		CosmeticDefinition.Category.TITLE:
			var renderer := TitlePreviewRenderer.new()
			renderer.configure(item.cosmetic_id)
			_attach_renderer(renderer)
		CosmeticDefinition.Category.BADGE:
			var renderer := BadgePreviewRenderer.new()
			renderer.configure(item.cosmetic_id)
			_attach_renderer(renderer)
		_:
			var fallback := TextureRect.new()
			fallback.texture = ShopProductIcons.texture_for_offer(item.cosmetic_id)
			fallback.custom_minimum_size = Vector2(0, 160)
			fallback.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			fallback.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_attach_renderer(fallback)


func _wire_cosmetic_actions(item: CosmeticDefinition, owned: bool, equipped: bool, purchasable: bool) -> void:
	_clear_action()
	if owned:
		if equipped:
			_action.text = tr("COS_EQUIPPED")
			_action.disabled = true
		else:
			_action.text = tr("COS_EQUIP")
			_action.disabled = false
			_action.pressed.connect(func() -> void: equip_requested.emit(item.cosmetic_id))
	elif purchasable:
		_action.text = tr("COS_BUY_FOR") % item.price_sc
		_action.disabled = false
		_action.pressed.connect(func() -> void: buy_sc.emit(item.cosmetic_id, item.price_sc))
	else:
		_action.text = tr("COS_METHOD_" + item.policy_key().to_upper())
		_action.disabled = true


func _attach_renderer(node: Node) -> void:
	_cleanup_renderer()
	_active_renderer = node
	_preview_host.add_child(node)
	if node is Control:
		(node as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(node as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL


func _cleanup_renderer() -> void:
	var audio: Node = ShopServices.audio()
	if audio != null:
		audio.stop_pack_preview()
	if _active_renderer != null and is_instance_valid(_active_renderer):
		if _active_renderer.has_method("cleanup"):
			_active_renderer.call("cleanup")
		_preview_host.remove_child(_active_renderer)
		_active_renderer.queue_free()
	_active_renderer = null
	for child: Node in _preview_host.get_children():
		_preview_host.remove_child(child)
		child.queue_free()


func _clear_action() -> void:
	for connection: Dictionary in _action.pressed.get_connections():
		_action.pressed.disconnect(connection["callable"])
	_action.disabled = false


func _clear_secondary() -> void:
	for connection: Dictionary in _secondary.pressed.get_connections():
		_secondary.pressed.disconnect(connection["callable"])
