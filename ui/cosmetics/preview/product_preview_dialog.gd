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


const T = preload("res://ui/design_system/arena_premium_theme.gd")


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
	_sheet.name = "PreviewSheet"
	# Grows upward from the bottom to fit its content; _show caps the scroll height.
	_sheet.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_sheet.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_sheet.offset_left = T.px(12)
	_sheet.offset_right = -T.px(12)
	_sheet.offset_bottom = -T.px(12)
	var surface := _box(Color("#170F3D"), Color("#8A5BFF"), 24, 2, 16)
	surface.shadow_color = Color("#8A4DFF", 0.4)
	surface.shadow_size = T.px(10)
	_sheet.add_theme_stylebox_override("panel", surface)
	root.add_child(_sheet)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", T.px(12))
	_sheet.add_child(outer)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	outer.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", T.px(8))
	_scroll.add_child(_body)
	# Wrapped text only knows its height once the body has its final width.
	_body.resized.connect(_fit_sheet)
	var stage := PanelContainer.new()
	stage.name = "PreviewStage"
	stage.add_theme_stylebox_override("panel", _box(Color("#0B0C22"), Color("#3A2F7A"), 16, 1, 6))
	_body.add_child(stage)
	# Container host: tall renderers grow the sheet instead of overlapping the title.
	_preview_host = VBoxContainer.new()
	_preview_host.custom_minimum_size = Vector2(0, T.px(170))
	_preview_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.add_child(_preview_host)
	_title = T.label(_body, "", 20.0, T.TEXT, 1.0)
	_title.name = "Title"
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_title)
	_meta = T.label(_body, "", 12.0, T.CYAN, 0.9)
	_meta.name = "Meta"
	_body.add_child(_meta)
	_desc = T.label(_body, "", 13.0, T.TEXT_MUTED)
	_desc.name = "Description"
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_desc)
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", T.px(8))
	outer.add_child(actions)
	_action = _button(true)
	_action.name = "Action"
	actions.add_child(_action)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", T.px(8))
	actions.add_child(row)
	_secondary = _button(false)
	_secondary.name = "Secondary"
	_secondary.visible = false
	row.add_child(_secondary)
	_close = _button(false)
	_close.name = "Close"
	_close.text = tr("SHOP_CLOSE")
	_close.pressed.connect(close)
	row.add_child(_close)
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
	elif monetization != null and monetization.purchase_unavailable_reason() == "SIGNED_OUT":
		# Purchases are verified against the player's account, so the button leads to sign-in instead of looking dead.
		_action.text = tr("IAP_SIGN_IN_TO_BUY") % store_row.localized_price
		_action.disabled = false
		_action.pressed.connect(func() -> void:
			close()
			var router: Node = get_node_or_null("/root/SceneRouter")
			if router != null:
				router.auth())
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
	_fit_sheet.call_deferred()


## Content-sized sheet, capped so the actions always stay on screen.
func _fit_sheet() -> void:
	if not visible or not is_instance_valid(_body):
		return
	var cap: float = (_sheet.get_parent() as Control).size.y * 0.62
	_scroll.custom_minimum_size.y = minf(_body.get_combined_minimum_size().y, cap)


func _box(fill: Color, border: Color, radius: float, border_width: int, margin: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(T.px(radius))
	box.set_content_margin_all(T.px(margin))
	box.anti_aliasing = true
	return box


func _button(primary: bool) -> ArcadeButton:
	var button := ArcadeButton.new()
	button.custom_minimum_size.y = T.px(48)
	button.ready.connect(func() -> void:
		var fill: Color = Color("#6A3BE0") if primary else Color("#241B52")
		var border: Color = Color("#B08CFF") if primary else Color("#4A3D8C")
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var box := _box(fill.lightened(0.08 if state.begins_with("hover") else 0.0), border, 14, 1, 10)
			if primary:
				box.shadow_color = Color("#8A4DFF", 0.35)
				box.shadow_size = T.px(6)
			button.add_theme_stylebox_override(state, box)
		button.add_theme_stylebox_override("disabled", _box(Color("#1C1D36"), Color("#33355A"), 14, 1, 10))
		button.add_theme_font_override("font", T.font(button, 0.9))
		button.add_theme_font_size_override("font_size", T.px(14))
		for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
			button.add_theme_color_override("font%s_color" % state, T.TEXT)
		button.add_theme_color_override("font_disabled_color", T.TEXT_MUTED), CONNECT_ONE_SHOT)
	return button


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
