class_name CosmeticProductCard
extends GradientCard

## OS-33 Customize card: product thumbnail left, name / rarity / price-or-state right, then exactly one
## Preview and one Buy / Equip / Equipped action. Unowned items never show Equip.

signal preview_requested
signal action_requested

enum State { EQUIPPED, OWNED, PURCHASABLE, LOCKED }

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const TAP_SLOP := 24.0

var state: State = State.LOCKED
var cosmetic_id: String = ""
var preview_button: NeonButton
var action_button: NeonButton
var _press_position: Vector2 = Vector2.INF
var _rarity: int = -1


static func state_for(item: CosmeticDefinition, owned: bool, equipped: bool) -> State:
	if owned and equipped:
		return State.EQUIPPED
	if owned:
		return State.OWNED
	if item.unlock_policy == CosmeticDefinition.UnlockPolicy.COIN_PURCHASE and item.enabled \
			and item.availability_policy != CosmeticDefinition.AvailabilityPolicy.DISABLED and item.price_sc > 0:
		return State.PURCHASABLE
	return State.LOCKED


static func surface_for(card_state: State) -> Dictionary:
	match card_state:
		State.EQUIPPED:
			return {"radius": 15.0, "border_width": 1.6, "fill_a": Color("#0F3236"), "fill_b": Color("#0E1A2C"),
				"gradient_angle": 1.1, "border_a": Color("#3BF5CF"), "border_b": Color("#21F2CC"),
				"glow_color": Color(T.MINT, 0.40), "glow_size": 7.0, "inner_glow": 0.35,
				"spot_a": Color(T.MINT, 0.12), "spot_a_geo": Vector3(0.1, 0.1, 0.6)}
		State.OWNED:
			return {"radius": 15.0, "border_width": 1.3, "fill_a": Color("#18204A"), "fill_b": Color("#11152F"),
				"gradient_angle": 1.1, "border_a": Color("#478BFF"), "border_b": Color("#8B5CFF"),
				"glow_color": Color(T.BLUE, 0.22), "glow_size": 4.0, "inner_glow": 0.22}
		State.LOCKED:
			return {"radius": 15.0, "border_width": 1.0, "fill_a": Color("#15172E"), "fill_b": Color("#111326"),
				"gradient_angle": 1.1, "border_a": Color("#34375E"), "border_b": Color("#2E3054"), "inner_glow": 0.1}
	return {"radius": 15.0, "border_width": 1.2, "fill_a": Color("#1A1B44"), "fill_b": Color("#121332"),
		"gradient_angle": 1.1, "border_a": Color("#5B4BC4"), "border_b": Color("#7442E8"),
		"glow_color": Color(T.PURPLE, 0.18), "glow_size": 4.0, "inner_glow": 0.2}


func _init(item: CosmeticDefinition = null, owned: bool = false, equipped: bool = false) -> void:
	var card_state: State = state_for(item, owned, equipped) if item != null else State.LOCKED
	super(surface_for(card_state), Vector4(9, 9, 9, 9))
	state = card_state
	# PASS: drags on the card body must still reach the Customize ScrollContainer.
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if item == null:
		return
	cosmetic_id = item.cosmetic_id
	_rarity = item.rarity
	name = "Product_" + item.cosmetic_id
	_compose(item.cosmetic_id, item.title_key, "COS_RARITY_" + item.rarity_key().to_upper(),
		T.TEXT_MUTED if item.rarity == CosmeticDefinition.Rarity.COMMON else ShopDesign.rarity_color(item.rarity),
		_state_pill(item), _action(item))
	if state == State.EQUIPPED:
		# PanelContainer stretches direct children; a plain overlay lets the check sit in the corner.
		var overlay := Control.new()
		overlay.name = "Overlay"
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(overlay)
		var check := T.icon("equipped_check", 20)
		check.name = "EquippedCheck"
		overlay.add_child(check)
		check.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		check.offset_left = -T.px(26)
		check.offset_top = T.px(6)
		check.offset_right = -T.px(6)
		check.offset_bottom = T.px(26)


## SC pack / premium store product in the same card shell: store price pill, one Preview and one Buy.
## Prices are the platform's localized strings; without a store the action stays disabled.
static func store(product_id: String, title_key: String, price_text: String, owned: bool, best_value: bool,
		available: bool) -> CosmeticProductCard:
	var card := CosmeticProductCard.new()
	card.state = State.OWNED if owned else State.PURCHASABLE
	card.surface.apply(surface_for(card.state))
	card.cosmetic_id = product_id
	card.name = "Store_" + product_id
	var pill: StatusPill
	if owned:
		pill = StatusPill.new(TranslationServer.translate("COS_OWNED"), Color("#14275A"), Color("#478BFF"), Color("#CFE0FF"), 10.5)
	elif available:
		pill = StatusPill.new(price_text, Color("#2E2210"), Color("#E9B94A"), Color("#FFD34D"), 11.0)
	else:
		pill = StatusPill.new(price_text, Color("#1C1D36"), Color("#3B3D66"), T.TEXT_MUTED, 10.0)
	pill.name = "Price"
	var action: NeonButton
	if owned:
		action = card._small_button("COS_OWNED", "check", {"fill_a": Color("#1E2238"), "fill_b": Color("#1A1D31"),
			"border_a": Color("#3A3F60"), "border_b": Color("#3A3F60"), "glow_size": 0.0, "top_highlight": 0.0})
		action.disabled = true
	else:
		action = card._small_button("SHOP_BUY", "cart", {"fill_a": Color("#3A2A8E"), "fill_b": Color("#2A1F6A"),
			"border_a": Color("#8B6BFF"), "border_b": Color("#6A4BD8"), "glow_size": 0.0, "top_highlight": 0.1})
		action.disabled = not available
	card._compose(product_id, title_key, "MONETIZATION_BEST_VALUE" if best_value else "", T.GOLD, pill, action)
	return card


func _compose(offer_id: String, title_key: String, rarity_key: String, rarity_color: Color, pill: StatusPill,
		action: NeonButton) -> void:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(8))
	content.add_child(column)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", T.px(8))
	column.add_child(top)
	top.add_child(_thumbnail(offer_id))
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", T.px(3))
	top.add_child(lines)
	if state == State.EQUIPPED:
		var check_room := Control.new()
		check_room.custom_minimum_size.x = T.px(14)
		check_room.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(check_room)
	var title := T.label(self, title_key, 13.5, T.TEXT, 1.0)
	title.name = "Title"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.max_lines_visible = 2
	lines.add_child(title)
	if not rarity_key.is_empty():
		var rarity := T.label(self, rarity_key, 10.0, rarity_color)
		rarity.name = "Rarity"
		lines.add_child(rarity)
	lines.add_child(pill)
	var actions := HBoxContainer.new()
	actions.name = "Actions"
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_theme_constant_override("separation", T.px(6))
	column.add_child(actions)
	preview_button = _small_button("COS_PREVIEW", "preview_eye", {"fill_a": Color("#4A2A9E"),
		"fill_b": Color("#36207A"), "border_a": Color("#9A6BFF"), "border_b": Color("#7442E8"),
		"glow_size": 0.0, "top_highlight": 0.12})
	preview_button.name = "Preview"
	preview_button.pressed.connect(func() -> void: preview_requested.emit())
	actions.add_child(preview_button)
	action_button = action
	action_button.name = "Action"
	action_button.pressed.connect(func() -> void: action_requested.emit())
	actions.add_child(action_button)
	gui_input.connect(_on_gui_input)
	# Each button can change width without the row changing size, so both report their own resizes.
	for button: NeonButton in [preview_button, action_button]:
		button.resized.connect(_fit_buttons)


## Labels never truncate: each action shrinks its own font (12 down to 8.5) until icon + text fit.
func _fit_buttons() -> void:
	for button: NeonButton in [preview_button, action_button]:
		if not is_instance_valid(button) or button.size.x <= 0.0:
			continue
		var font: Font = button.get_theme_font("font")
		var text: String = tr(button.text)
		var room: float = button.size.x - T.px(10) - 2.0
		var with_icon: float = room - T.px(13) - T.px(4)
		var logical: float = 12.0
		while logical > 8.5 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, T.px(logical)).x > with_icon:
			logical -= 0.5
		# Long translations drop the icon before they would ever lose letters.
		var fits: bool = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, T.px(logical)).x <= with_icon
		button.icon = button.get_meta("icon_texture") as Texture2D if fits else null
		if not fits:
			logical = 12.0
			while logical > 8.5 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, T.px(logical)).x > room:
				logical -= 0.5
		button.add_theme_font_size_override("font_size", T.px(logical))


func _thumbnail(offer_id: String) -> Control:
	# Rarity tints the showcase so rare items read as rare before the label is read.
	var tint: Color = ShopDesign.rarity_color(_rarity) if _rarity >= 0 else Color("#2E3463")
	var frame := PremiumSurface.new({"radius": 12.0, "border_width": 1.4, "fill_a": Color(tint.darkened(0.55), 1.0),
		"fill_b": Color("#0A0C1E"), "gradient_angle": 1.57, "border_a": tint.lightened(0.2), "border_b": tint.darkened(0.3),
		"glow_color": Color(tint, 0.35 if _rarity >= 2 else 0.0), "glow_size": 5.0, "inner_glow": 0.3,
		"spot_a": Color(tint, 0.35), "spot_a_geo": Vector3(0.5, 0.35, 0.6)})
	frame.name = "Thumbnail"
	frame.custom_minimum_size = Vector2.ONE * T.px(60)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if offer_id.begins_with("frame_"):
		# Frames are shown around the player's own avatar, the way they will look on the profile.
		var cosmetics: Node = ShopServices.cosmetics()
		var portrait := TextureRect.new()
		portrait.name = "Portrait"
		portrait.texture = ShopProductIcons.texture_for_offer(cosmetics.loadout.avatar_id if cosmetics != null else "avatar_default")
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(portrait)
		portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for side: String in ["left", "top"]:
			portrait.set("offset_" + side, T.px(11))
		for side: String in ["right", "bottom"]:
			portrait.set("offset_" + side, -T.px(11))
	var art := TextureRect.new()
	art.name = "Art"
	# Cached per product id (ShopProductIcons): cards never instantiate a live preview.
	art.texture = ShopProductIcons.texture_for_offer(offer_id)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "top"]:
		art.set("offset_" + side, T.px(4))
	for side: String in ["right", "bottom"]:
		art.set("offset_" + side, -T.px(4))
	if state == State.LOCKED:
		art.modulate = Color(0.55, 0.55, 0.65, 0.8)
		var lock := T.icon("item_lock", 18)
		lock.name = "Lock"
		frame.add_child(lock)
		lock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		lock.offset_left = -T.px(20)
		lock.offset_top = -T.px(20)
		lock.offset_right = -T.px(2)
		lock.offset_bottom = -T.px(2)
	return frame


func _state_pill(item: CosmeticDefinition) -> StatusPill:
	var pill: StatusPill
	match state:
		State.EQUIPPED:
			pill = StatusPill.new(TranslationServer.translate("COS_EQUIPPED"), Color("#0F3A33"), Color("#21F2CC"),
				Color("#8DFFE6"), 10.5)
		State.OWNED:
			pill = StatusPill.new(TranslationServer.translate("COS_OWNED"), Color("#14275A"), Color("#478BFF"),
				Color("#CFE0FF"), 10.5)
		State.PURCHASABLE:
			pill = StatusPill.new(TranslationServer.translate("HOME_WALLET") % WalletChip.grouped(item.price_sc),
				Color("#2E2210"), Color("#E9B94A"), Color("#FFD34D"), 11.0)
			pill.name = "Price"
			var coin := TextureRect.new()
			coin.texture = ShopProductIcons.texture_for("res://assets/home/coin.svg")
			coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			coin.custom_minimum_size = Vector2.ONE * T.px(13)
			coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
			coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pill.label.get_parent().add_child(coin)
			pill.label.get_parent().move_child(coin, 0)
			return pill
		_:
			pill = StatusPill.new(lock_reason(item), Color("#1C1D36"), Color("#3B3D66"), T.TEXT_MUTED, 10.0)
			# Lock reasons are sentences; they wrap inside the pill instead of widening the card.
			pill.label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			pill.label.custom_minimum_size.x = T.px(60)
			pill.size_flags_horizontal = Control.SIZE_FILL
	pill.name = "State"
	return pill


static func lock_reason(item: CosmeticDefinition) -> String:
	if not item.enabled or item.availability_policy == CosmeticDefinition.AvailabilityPolicy.DISABLED:
		return TranslationServer.translate("OS33_UNAVAILABLE")
	if item.unlock_policy == CosmeticDefinition.UnlockPolicy.PLAYER_LEVEL:
		return TranslationServer.translate("OS33_UNLOCK_LEVEL") % item.required_player_level
	return TranslationServer.translate("COS_METHOD_" + item.policy_key().to_upper())


func _action(item: CosmeticDefinition) -> NeonButton:
	match state:
		State.EQUIPPED:
			var equipped := _small_button("COS_EQUIPPED", "check", {"fill_a": Color("#1E2238"),
				"fill_b": Color("#1A1D31"), "border_a": Color("#3A3F60"), "border_b": Color("#3A3F60"),
				"glow_size": 0.0, "top_highlight": 0.0})
			equipped.disabled = true
			return equipped
		State.OWNED:
			return _small_button("COS_EQUIP", "check", {"fill_a": Color("#1F7A6A"), "fill_b": Color("#145B55"),
				"border_a": Color("#3BF5CF"), "border_b": Color("#21C8B8"), "glow_color": Color(T.MINT, 0.25),
				"glow_size": 3.0, "top_highlight": 0.12})
		State.PURCHASABLE:
			return _small_button("SHOP_BUY", "cart", {"fill_a": Color("#3A2A8E"), "fill_b": Color("#2A1F6A"),
				"border_a": Color("#8B6BFF"), "border_b": Color("#6A4BD8"), "glow_size": 0.0, "top_highlight": 0.1})
	var locked := _small_button("OS33_LOCKED", "item_lock", {"fill_a": Color("#1C1D36"), "fill_b": Color("#17182E"),
		"border_a": Color("#33355A"), "border_b": Color("#33355A"), "glow_size": 0.0, "top_highlight": 0.0})
	locked.disabled = true
	locked.tooltip_text = lock_reason(item)
	return locked


func _small_button(key: String, icon_id: String, params: Dictionary) -> NeonButton:
	params["radius"] = 11.0
	var button := NeonButton.new(key, params, 44)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.icon = T.texture(icon_id)
	button.set_meta("icon_texture", button.icon)
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	button.add_theme_constant_override("icon_max_width", T.px(13))
	button.add_theme_constant_override("h_separation", T.px(4))
	for style_state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = T.px(5)
		empty.content_margin_right = T.px(5)
		button.add_theme_stylebox_override(style_state, empty)
	# Minimum width comes from the icon only; _fit_buttons sizes the text so two actions share one row.
	button.custom_minimum_size.x = T.px(40)
	button.ready.connect(func() -> void:
		_fit_buttons.call_deferred()
		var ink: Color = T.TEXT_MUTED if button.disabled else T.TEXT
		button.set_ink(ink), CONNECT_ONE_SHOT)
	return button


func _on_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return
	# Open on release, and only for a tap: a touch-scroll drag must never open the preview.
	if event.pressed:
		_press_position = event.global_position
	elif _press_position.distance_to(event.global_position) <= TAP_SLOP and get_global_rect().has_point(event.global_position):
		preview_requested.emit()
