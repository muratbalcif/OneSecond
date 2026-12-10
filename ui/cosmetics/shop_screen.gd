extends SafeScreen

enum View { SHOP, CUSTOMIZATION }

@export var page: StringName = &"shop"
## Customize opened from Profile returns there; from the Shop tab it returns Home.
var from_profile: bool = false

var _content_list: GridContainer
var _wallet: Label
var _selected_category: int = -1
var _preview_label: Label
var _dialog: PurchaseSheet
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
var _daily_button: Button
var _daily_status: Label
## Reward types whose SC is waiting for the server's AdMob SSV grant.
var _verifying: Dictionary = {}
var _sc_packs: Container
var _sc_page: VBoxContainer
var _premium: Container
var _store_status: Label
var _sc_status: Label
var _return_after_sc: bool = false
var _page_scroll: ScrollContainer
var _page_body: VBoxContainer
var _swipe_origin: Vector2 = Vector2(-1, -1)
var _preview_dialog: ProductPreviewDialog
var _backdrop: PremiumBackdrop
var _wallet_pill: PremiumWalletPill
var _tab_strip: ScrollContainer
## Product cards by cosmetic id, reused across category switches while owned/equipped state is unchanged.
var _card_cache: Dictionary = {}
var _fill_queue: Array[CosmeticDefinition] = []
var _last_flow: String = ""

const CATEGORY_NAMES: Array[String] = ["COS_CATEGORY_FEATURED", "COS_CATEGORY_THEMES", "COS_CATEGORY_SHAPES",
	"COS_CATEGORY_EFFECTS", "COS_CATEGORY_SOUNDS", "COS_CATEGORY_AVATARS", "COS_CATEGORY_FRAMES",
	"COS_CATEGORY_TITLES", "COS_CATEGORY_BADGES", "COS_CATEGORY_BUNDLES"]
## Customize chips: All + every cosmetic category + bundles (index matches CATEGORY_NAMES / BUNDLES_TAB).
const CUSTOMIZE_CATEGORY_ICONS: Array[String] = ["cat_all", "cat_themes", "cat_shapes", "cat_effects", "cat_sounds",
	"cat_avatars", "cat_frames", "cat_titles", "cat_badges", "cat_bundles"]
const BUNDLES_TAB: int = 9
const SC_TAB: int = 10
const SC_PACKS: PackedStringArray = ["onesecond_coins_500", "onesecond_coins_1500", "onesecond_coins_4000", "onesecond_coins_10000"]
const PREMIUM_PACKS: PackedStringArray = ["onesecond_remove_ads", "onesecond_premium_themes", "onesecond_premium_cosmetics", "onesecond_supporter_pack"]
## Cards built in the same frame as navigation (covers the first screen); the rest are added per frame.
const FIRST_BATCH: int = 6
const BATCH: int = 12


func _ready() -> void:
	super()
	OnlineService.track_analytics("economy", {"stage":"wallet_viewed"})
	_build()
	CosmeticService.changed.connect(_refresh)
	CosmeticService.purchase_completed.connect(_purchase_result)
	MonetizationService.availability_changed.connect(_update_ad_offer)
	MonetizationService.availability_changed.connect(_rebuild_iap)
	MonetizationService.purchase_flow_changed.connect(_on_purchase_flow)
	MonetizationService.ad_provider.ad_event.connect(_on_ad_event)
	MonetizationService.reward_finished.connect(_on_reward_finished)
	MonetizationService.reward_pending.connect(_on_reward_pending)
	_refresh()
	if page == &"sc":
		_open_sc_packs.call_deferred()


func _build() -> void:
	var customization: bool = page == &"customization"
	if customization:
		_build_customization()
	elif page == &"sc":
		_build_sc_store()
	else:
		_build_shop()
	_dialog = PurchaseSheet.new()
	_dialog.confirmed.connect(_confirm_purchase)
	_dialog.get_more_sc_pressed.connect(_open_sc_packs)
	_dialog.closed.connect(func() -> void: _return_after_sc = false)
	add_child(_dialog)
	_preview_dialog = ProductPreviewDialog.new()
	# The confirmation sheet lives on the shop's canvas layer, under the preview: close the preview first.
	_preview_dialog.buy_sc.connect(func(offer: String, price: int) -> void:
		_preview_dialog.close()
		_ask_purchase(offer, price))
	_preview_dialog.buy_iap.connect(func(product_id: String) -> void:
		MonetizationService.begin_store_purchase(product_id))
	_preview_dialog.equip_requested.connect(func(cosmetic_id: String) -> void:
		_equip(cosmetic_id)
		var equipped_item: CosmeticDefinition = CosmeticService.catalog.get_item(cosmetic_id)
		if equipped_item != null:
			_preview_dialog.open_cosmetic(equipped_item, true, _is_equipped(cosmetic_id), false))
	add_child(_preview_dialog)
	_fit_page_width.call_deferred()
	get_viewport().size_changed.connect(_fit_page_width)


## OS-33 Customize: header with wallet, Personalize hero, icon category chips, two-column product grid.
func _build_customization() -> void:
	_premium_header("COS_CUSTOMIZATION_TITLE")
	var hero := SettingsHeroCard.new("cat_themes", "OS33_PERSONALIZE", "OS33_PERSONALIZE_BODY", "palette_hero")
	hero.name = "CustomizeHero"
	hero.custom_minimum_size.y = ArenaPremiumTheme.px(84)
	content.add_child(hero)
	var tabs := ScrollContainer.new()
	tabs.name = "Categories"
	tabs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	tabs.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.custom_minimum_size.y = ArenaPremiumTheme.px(46)
	tabs.mouse_filter = Control.MOUSE_FILTER_STOP
	content.add_child(tabs)
	_tab_strip = tabs
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", ArenaPremiumTheme.px(7))
	tabs.add_child(tab_row)
	for index: int in CUSTOMIZE_CATEGORY_ICONS.size():
		_add_chip(tab_row, "COS_CATEGORY_ALL" if index == 0 else CATEGORY_NAMES[index], index)
	_preview_label = ArenaPremiumTheme.label(content, "", 12.5, ArenaPremiumTheme.MINT, 0.7)
	_preview_label.name = "Status"
	_preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_label.visible = false
	content.add_child(_preview_label)
	_page_scroll = ScrollContainer.new()
	_page_scroll.name = "ProductScroll"
	_page_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_page_scroll.follow_focus = true
	_page_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(_page_scroll)
	# Inner room so the cards' neon glow is not cut by the scroll clip.
	var room := MarginContainer.new()
	room.name = "GlowRoom"
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for edge: String in ["left", "right", "top", "bottom"]:
		room.add_theme_constant_override("margin_" + edge, ArenaPremiumTheme.px(4))
	_page_scroll.add_child(room)
	_page_body = VBoxContainer.new()
	_page_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_body.add_theme_constant_override("separation", ArenaPremiumTheme.px(12))
	room.add_child(_page_body)
	_content_list = GridContainer.new()
	_content_list.name = "ProductGrid"
	_content_list.columns = 2
	_content_list.add_theme_constant_override("h_separation", ArenaPremiumTheme.px(10))
	_content_list.add_theme_constant_override("v_separation", ArenaPremiumTheme.px(10))
	_content_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_body.add_child(_content_list)
	var reset := NeonButton.new("COS_RESET", {"fill_a": Color("#1A1F3D"), "fill_b": Color("#161A36"),
		"border_a": Color("#5A63A8"), "border_b": Color("#3D4385"), "glow_size": 0.0, "top_highlight": 0.0}, 44)
	reset.name = "ResetLoadout"
	reset.pressed.connect(func() -> void:
		CosmeticService.reset_loadout()
		_refresh())
	_page_body.add_child(reset)


## Premium page header shared by Customize and SC packs: backdrop, back, centered title, wallet pill.
func _premium_header(title_key: String) -> void:
	_backdrop = PremiumBackdrop.new(&"progression")
	add_child(_backdrop)
	move_child(_backdrop, _background.get_index() + 1)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.minimum_size_changed.connect(_snap_page, CONNECT_DEFERRED)
	_backdrop.visible = not SettingsService.high_contrast
	content.add_theme_constant_override("separation", ArenaPremiumTheme.px(9))
	var top := HBoxContainer.new()
	top.name = "PageHeader"
	top.custom_minimum_size.y = ArenaPremiumTheme.px(46)
	top.add_theme_constant_override("separation", ArenaPremiumTheme.px(6))
	content.add_child(top)
	top.add_child(ProfileView.circle_button("Back", ArcadeIcons.texture(&"back"), "ACTION_BACK", handle_back, 16))
	var title := ArenaPremiumTheme.label(top, title_key, 22.0, ArenaPremiumTheme.TEXT, 1.0)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(title)
	var pill := PremiumWalletPill.new()
	pill.add_pressed.connect(_open_sc_packs)
	top.add_child(pill)
	_wallet = pill.amount
	_wallet_pill = pill


## SC packs in the Customize design: same header and hero, rewarded-ad bonus, store cards, premium packs.
## Prices come from the platform store; nothing is granted here without a verified purchase.
func _build_sc_store() -> void:
	_premium_header("MONETIZATION_SECTION_SC")
	var hero := SettingsHeroCard.new("sc_coin", "MONETIZATION_SECTION_SC", "MONETIZATION_GET_MORE_SC", "sc_hero")
	hero.name = "ScHero"
	hero.custom_minimum_size.y = ArenaPremiumTheme.px(84)
	content.add_child(hero)
	_preview_label = ArenaPremiumTheme.label(content, "", 12.5, ArenaPremiumTheme.MINT, 0.7)
	_preview_label.name = "Status"
	_preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_label.visible = false
	content.add_child(_preview_label)
	_page_scroll = ScrollContainer.new()
	_page_scroll.name = "ProductScroll"
	_page_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_page_scroll.follow_focus = true
	_page_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(_page_scroll)
	var room := MarginContainer.new()
	room.name = "GlowRoom"
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for edge: String in ["left", "right", "top", "bottom"]:
		room.add_theme_constant_override("margin_" + edge, ArenaPremiumTheme.px(4))
	_page_scroll.add_child(room)
	_page_body = VBoxContainer.new()
	_page_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_body.add_theme_constant_override("separation", ArenaPremiumTheme.px(10))
	room.add_child(_page_body)
	_page_body.add_child(_premium_ad_offer())
	_page_body.add_child(_premium_ad_offer(true))
	_sc_status = ArenaPremiumTheme.label(_page_body, "", 12.0, ArenaPremiumTheme.TEXT_MUTED, 0.6)
	_sc_status.name = "StoreStatus"
	_sc_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_page_body.add_child(_sc_status)
	_sc_packs = _store_grid("ScPacks")
	_page_body.add_child(_sc_packs)
	var premium_title := ArenaPremiumTheme.label(_page_body, "MONETIZATION_SECTION_PREMIUM", 17.0, ArenaPremiumTheme.TEXT, 1.0)
	premium_title.name = "PremiumTitle"
	_page_body.add_child(premium_title)
	_premium = _store_grid("PremiumPacks")
	_page_body.add_child(_premium)
	var restore := NeonButton.new("MONETIZATION_RESTORE_PURCHASES", {"fill_a": Color("#1A1F3D"), "fill_b": Color("#161A36"),
		"border_a": Color("#5A63A8"), "border_b": Color("#3D4385"), "glow_size": 0.0, "top_highlight": 0.0}, 44)
	restore.name = "RestorePurchases"
	restore.pressed.connect(MonetizationService.restore_store_purchases)
	restore.set_meta("iap_restore", true)
	_page_body.add_child(restore)
	_sc_page = _page_body
	_rebuild_iap()


func _store_grid(node_name: String) -> GridContainer:
	var grid := GridContainer.new()
	grid.name = node_name
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", ArenaPremiumTheme.px(10))
	grid.add_theme_constant_override("v_separation", ArenaPremiumTheme.px(10))
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return grid


## Rewarded-ad SC bonus as a premium card; limits and readiness still come from MonetizationService.
func _premium_ad_offer(daily: bool = false) -> GradientCard:
	if MonetizationService.can_request_ads():
		OnlineService.track_analytics("ad_reward", {"stage":"offer_viewed"})
	var card := GradientCard.new({"radius": 15.0, "border_width": 1.4, "fill_a": Color("#0F3236"), "fill_b": Color("#0E1A2C"),
		"gradient_angle": 1.1, "border_a": Color("#3BF5CF"), "border_b": Color("#22E6EF"),
		"glow_color": Color(ArenaPremiumTheme.MINT, 0.30), "glow_size": 5.0, "inner_glow": 0.3}, Vector4(10, 9, 10, 9))
	card.name = "DailyBonusOffer" if daily else "AdOffer"
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", ArenaPremiumTheme.px(9))
	card.content.add_child(row)
	row.add_child(ArenaPremiumTheme.icon("sc_coin", 40))
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(lines)
	lines.add_child(ArenaPremiumTheme.label(card, "ADS_DAILY_BONUS" if daily else "AD_FREE_SC", 15.0, ArenaPremiumTheme.TEXT, 1.0))
	var status: Label = ArenaPremiumTheme.label(card, "", 11.5, ArenaPremiumTheme.TEXT_SECONDARY)
	status.name = "AdStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(status)
	var button := NeonButton.new("", {"radius": 12.0, "fill_a": Color("#2BF5C8"), "fill_b": Color("#1ECFE0"),
		"border_a": Color("#9AFFE8"), "border_b": Color("#22E6EF"), "glow_color": Color(ArenaPremiumTheme.MINT, 0.35),
		"glow_size": 4.0, "top_highlight": 0.25}, 44)
	button.name = "WatchDailyAd" if daily else "WatchAd"
	button.icon = ArenaPremiumTheme.texture("play_dark")
	button.add_theme_constant_override("icon_max_width", ArenaPremiumTheme.px(13))
	button.custom_minimum_size.x = ArenaPremiumTheme.px(96)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.ready.connect(func() -> void: button.set_ink(Color("#0B1F1A")), CONNECT_ONE_SHOT)
	button.pressed.connect(_watch_daily_ad if daily else _watch_ad)
	row.add_child(button)
	if daily:
		_daily_button = button
		_daily_status = status
	else:
		_ad_button = button
		_ad_status = status
	return card


func _apply_safe_rect(safe: Rect2, bounds: Rect2) -> void:
	super(safe, bounds)
	if page not in [&"customization", &"sc"]:
		return
	var edge: int = ArenaPremiumTheme.px(ArenaPremiumTheme.PAD_H - 4.0)
	_margin.add_theme_constant_override("margin_left", edge + ceili(maxf(0, safe.position.x)))
	_margin.add_theme_constant_override("margin_right", edge + ceili(maxf(0, bounds.end.x - safe.end.x)))
	_margin.add_theme_constant_override("margin_top", ArenaPremiumTheme.px(6) + ceili(maxf(0, safe.position.y)))
	_margin.add_theme_constant_override("margin_bottom", ArenaPremiumTheme.px(6) + ceili(maxf(0, bounds.end.y - safe.end.y)))


func _add_chip(parent: Container, key: String, index: int) -> void:
	var chip := Button.new()
	chip.name = "Category_%d" % index
	chip.text = key
	chip.icon = ArenaPremiumTheme.texture(CUSTOMIZE_CATEGORY_ICONS[index])
	chip.focus_mode = Control.FOCUS_ALL
	chip.custom_minimum_size = Vector2.ONE * ArenaPremiumTheme.px(ArenaPremiumTheme.TOUCH_MIN)
	chip.add_theme_constant_override("icon_max_width", ArenaPremiumTheme.px(16))
	chip.add_theme_constant_override("h_separation", ArenaPremiumTheme.px(6))
	chip.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(13))
	chip.add_theme_font_override("font", ArenaPremiumTheme.font(chip, 0.8))
	chip.pressed.connect(_select_category.bind(index))
	parent.add_child(chip)
	_tab_buttons.append(chip)
	chip.set_meta("shop_tab_index", index)


func _build_shop() -> void:
	header("COS_SHOP_TITLE", handle_back)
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
	tabs.mouse_filter = Control.MOUSE_FILTER_STOP
	content.add_child(tabs)
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 16)
	tabs.add_child(tab_row)
	for index: int in CATEGORY_NAMES.size():
		_add_tab(tab_row, CATEGORY_NAMES[index], index)
	_add_tab(tab_row, "MONETIZATION_SECTION_SC", SC_TAB)
	_preview_label = Label.new()
	_preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_label.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 4)
	_preview_label.add_theme_color_override("font_color", DesignTokens.PRIMARY)
	_preview_label.visible = false
	content.add_child(_preview_label)
	_page_scroll = ScrollContainer.new()
	_page_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_page_scroll.follow_focus = true
	_page_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(_page_scroll)
	_page_body = VBoxContainer.new()
	_page_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_body.add_theme_constant_override("separation", 24)
	_page_scroll.add_child(_page_body)
	_featured = VBoxContainer.new()
	_featured.add_theme_constant_override("separation", 20)
	_page_body.add_child(_featured)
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
	_page_body.add_child(_content_list)
	_store = VBoxContainer.new()
	_store.add_theme_constant_override("separation", 12)
	_page_body.add_child(_store)
	_sc_page = VBoxContainer.new()
	_sc_page.add_theme_constant_override("separation", 16)
	_sc_page.visible = false
	_page_body.add_child(_sc_page)
	_build_store()
	_build_sc_page()


func _add_tab(parent: Container, key: String, index: int) -> void:
	var tab := Button.new()
	tab.text = key
	tab.custom_minimum_size = Vector2(0, 104)
	tab.add_theme_font_size_override("font_size", DesignTokens.BODY + 2)
	tab.add_theme_font_override("font", _bold(tab))
	tab.pressed.connect(_select_category.bind(index))
	parent.add_child(tab)
	_tab_buttons.append(tab)
	tab.set_meta("shop_tab_index", index)


func _build_store() -> void:
	var earn := Label.new()
	earn.text = tr("COS_EARN_INFO")
	earn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	earn.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 2)
	earn.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	_store.add_child(earn)
	_store_status = Label.new()
	_store_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_store_status.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 2)
	_store_status.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	_store.add_child(_store_status)
	_premium = VBoxContainer.new()
	_premium.add_theme_constant_override("separation", 12)
	_store.add_child(_premium)
	var restore := ArcadeButton.new()
	restore.text = tr("MONETIZATION_RESTORE_PURCHASES")
	restore.custom_minimum_size.y = DesignTokens.TOUCH
	restore.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restore.pressed.connect(MonetizationService.restore_store_purchases)
	restore.disabled = not MonetizationService.product_purchase_available()
	restore.set_meta("iap_restore", true)
	_store.add_child(_iap_retry_button())
	_store.add_child(restore)
	_rebuild_iap()


func _build_sc_page() -> void:
	var title := Label.new()
	title.text = tr("MONETIZATION_SECTION_SC")
	title.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	title.add_theme_font_override("font", _bold(title))
	_sc_page.add_child(title)
	var hint := Label.new()
	hint.text = tr("MONETIZATION_GET_MORE_SC")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 2)
	hint.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	_sc_page.add_child(hint)
	_sc_status = Label.new()
	_sc_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sc_status.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 2)
	_sc_status.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	_sc_page.add_child(_sc_status)
	_sc_packs = VBoxContainer.new()
	_sc_packs.add_theme_constant_override("separation", 12)
	_sc_page.add_child(_sc_packs)
	var restore := ArcadeButton.new()
	restore.text = tr("MONETIZATION_RESTORE_PURCHASES")
	restore.custom_minimum_size.y = DesignTokens.TOUCH
	restore.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restore.pressed.connect(MonetizationService.restore_store_purchases)
	restore.disabled = not MonetizationService.product_purchase_available()
	restore.set_meta("iap_restore", true)
	_sc_page.add_child(_iap_retry_button())
	_sc_page.add_child(restore)
	_rebuild_iap()


func _iap_retry_button() -> Button:
	var retry := ArcadeButton.new()
	retry.name = "IapRetry"
	retry.text = tr("IAP_RETRY")
	retry.custom_minimum_size.y = DesignTokens.TOUCH
	retry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	retry.pressed.connect(MonetizationService.retry_store)
	retry.set_meta("iap_retry", true)
	retry.visible = MonetizationService.store_retryable()
	return retry


func _fit_page_width() -> void:
	if not is_instance_valid(_page_body) or not is_instance_valid(_page_scroll):
		return
	if page == &"sc":
		_page_body.custom_minimum_size.x = 0
		var store_room: float = size.x - float(_margin.get_theme_constant("margin_left") * 2) - ArenaPremiumTheme.px(8)
		for grid: Control in [_sc_packs, _premium]:
			if grid is GridContainer:
				(grid as GridContainer).columns = clampi(floori(store_room / ArenaPremiumTheme.px(240)), 2, 4)
		_snap_page.call_deferred()
		return
	if page == &"customization":
		# The scroll already fits its child's width; a min width here would feed back into the scroll size.
		_page_body.custom_minimum_size.x = 0
		if is_instance_valid(_content_list):
			var room: float = size.x - float(_margin.get_theme_constant("margin_left") * 2) - ArenaPremiumTheme.px(8)
			_content_list.columns = 1 if _selected_category == BUNDLES_TAB else clampi(floori(room / ArenaPremiumTheme.px(240)), 2, 4)
		_snap_page.call_deferred()
		return
	var width: float = maxf(0.0, _page_scroll.size.x)
	if width <= 1.0:
		width = maxf(0.0, size.x - float(DesignTokens.INSET * 2))
	_page_body.custom_minimum_size.x = width


## Controls grow when their minimum grows but never shrink back on their own; a wide first layout pass
## (cards before their labels wrap) would otherwise leave the page wider than the screen.
func _snap_page() -> void:
	if is_instance_valid(_margin) and _margin.size.x > size.x + 0.5:
		_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _rebuild_iap(_arg: Variant = null) -> void:
	if is_instance_valid(_sc_packs):
		for child: Node in _sc_packs.get_children():
			_sc_packs.remove_child(child)
			child.queue_free()
		var best_id: String = _best_value_pack()
		for product_id: String in SC_PACKS:
			_sc_packs.add_child(_iap_row(product_id, product_id == best_id))
	if is_instance_valid(_premium):
		for child: Node in _premium.get_children():
			_premium.remove_child(child)
			child.queue_free()
		if page != &"sc":
			var premium_title := Label.new()
			premium_title.text = tr("MONETIZATION_SECTION_PREMIUM")
			premium_title.add_theme_font_size_override("font_size", DesignTokens.HEADING)
			premium_title.add_theme_font_override("font", _bold(premium_title))
			_premium.add_child(premium_title)
		for product_id: String in PREMIUM_PACKS:
			_premium.add_child(_iap_row(product_id, false))
	var status_key: String = MonetizationService.store_status_key()
	if status_key.is_empty() and MonetizationService.flow_name() == "GRANT_PENDING":
		status_key = "MONETIZATION_PROCESSING"
	var status_text: String = tr(status_key) if not status_key.is_empty() else ""
	if _store_status != null:
		_store_status.text = status_text
	if _sc_status != null:
		_sc_status.text = status_text
	for root: Node in [_store, _sc_page]:
		if not is_instance_valid(root):
			continue
		for child: Node in root.get_children():
			if child is Button and child.has_meta("iap_restore"):
				(child as Button).disabled = not MonetizationService.product_purchase_available()
			elif child is Button and child.has_meta("iap_retry"):
				(child as Button).visible = MonetizationService.store_retryable()
	_prepare_scrolling.call_deferred(_page_scroll)

func _iap_row(product_id: String, best_value: bool) -> Control:
	var catalog: MonetizationProductCatalog = load("res://data/monetization/product_catalog.tres")
	var definition: PurchaseProduct = catalog.get_product(product_id) if catalog != null else null
	var store_row: PurchaseResult = MonetizationService.store_product(product_id)
	var owned: bool = definition != null and definition.product_type == "NON_CONSUMABLE" \
		and definition.entitlement_ids.size() > 0 \
		and MonetizationService.entitlements != null \
		and MonetizationService.entitlements.has_entitlement(definition.entitlement_ids[0], str(OnlineService.player.get("id", "")))
	var price_text: String = tr("MONETIZATION_PRICE_UNAVAILABLE")
	if owned:
		price_text = tr("COS_OWNED")
	elif store_row != null and not store_row.localized_price.is_empty() and store_row.status == "AVAILABLE":
		price_text = store_row.localized_price
	if page == &"sc":
		var available: bool = not owned and price_text != tr("MONETIZATION_PRICE_UNAVAILABLE")
		var premium := CosmeticProductCard.store(product_id, String(definition.display_name_key) if definition != null else product_id,
			price_text, owned, best_value, available)
		premium.preview_requested.connect(func() -> void: _preview_dialog.open_iap(product_id))
		premium.action_requested.connect(func() -> void: _preview_dialog.open_iap(product_id))
		return premium
	var card := ShopProductCard.new()
	card.configure_iap(product_id, String(definition.display_name_key) if definition != null else product_id, price_text, owned, best_value)
	card.preview_requested.connect(func() -> void:
		_preview_dialog.open_iap(product_id))
	card.action_requested.connect(func() -> void:
		_preview_dialog.open_iap(product_id))
	return card


func _best_value_pack() -> String:
	# Best Value only when XL unit price beats every smaller pack using real store micros.
	var xl: PurchaseResult = MonetizationService.store_product("onesecond_coins_10000")
	if xl == null or xl.price_amount_micros <= 0:
		return ""
	var xl_unit: float = float(xl.price_amount_micros) / 10000.0
	var packs := {"onesecond_coins_500": 500, "onesecond_coins_1500": 1500, "onesecond_coins_4000": 4000}
	for product_id: String in packs.keys():
		var row: PurchaseResult = MonetizationService.store_product(product_id)
		var coins: int = int(packs[product_id])
		if row == null or row.price_amount_micros <= 0:
			return ""
		if float(row.price_amount_micros) / float(coins) <= xl_unit:
			return ""
	return "onesecond_coins_10000"


func _open_sc_packs() -> void:
	OnlineService.track_analytics("purchase", {"stage":"offer_viewed"})
	if page == &"customization":
		# Coin packs live on the Shop page; nothing is granted here.
		SceneRouter.shop_sc()
		return
	_return_after_sc = true
	_selected_category = SC_TAB
	_refresh()
	await get_tree().process_frame
	if is_instance_valid(_page_scroll):
		_page_scroll.scroll_vertical = 0
		# On the SC page the packs are the page itself, so it simply opens at the top.
		if is_instance_valid(_sc_page) and page != &"sc":
			_page_scroll.ensure_control_visible(_sc_page)


func _on_purchase_flow(state: String, _product_id: String) -> void:
	# The service re-emits its current state on every online update: only a real change re-renders.
	if state == _last_flow:
		return
	_last_flow = state
	_rebuild_iap()
	if state == "COMPLETED" and _return_after_sc and not _dialog.return_offer().is_empty():
		_return_after_sc = false
		_ask_purchase(_dialog.return_offer(), _dialog.return_price())
	elif state == "GRANT_PENDING":
		_preview_label.visible = true
		_preview_label.text = tr("MONETIZATION_PROCESSING")
	_refresh()


func handle_back() -> void:
	if is_instance_valid(_preview_dialog) and _preview_dialog.visible:
		_preview_dialog.close()
	elif is_instance_valid(_dialog) and _dialog.visible:
		_dialog.hide()
		_dialog.closed.emit()
	elif page == &"customization" and from_profile:
		SceneRouter.progression(&"profile")
	elif page == &"sc":
		SceneRouter.shop()
	else:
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
	if is_instance_valid(_page_scroll):
		_page_scroll.scroll_vertical = 0
	_refresh()


func _refresh() -> void:
	if page == &"sc":
		if is_instance_valid(_wallet_pill):
			_wallet_pill.set_balance(CosmeticService.wallet_balance())
		_update_ad_offer()
		return
	if not is_instance_valid(_content_list) or CosmeticService.catalog == null:
		return
	var customization: bool = page == &"customization"
	var category: int = maxi(0, _selected_category)
	for tab: Button in _tab_buttons:
		var tab_index: int = int(tab.get_meta("shop_tab_index", -1))
		_style_tab(tab, tab_index == category)
	if is_instance_valid(_wallet_pill):
		_wallet_pill.set_balance(CosmeticService.wallet_balance())
	else:
		_wallet.text = tr("HOME_WALLET") % WalletChip.grouped(CosmeticService.wallet_balance())
	_fill_queue.clear()
	for child: Node in _content_list.get_children():
		_content_list.remove_child(child)
		if not child.has_meta("state_key"):
			child.queue_free()
	var sc_view: bool = category == SC_TAB and not customization
	var featured: bool = category == 0 and not customization
	if is_instance_valid(_sc_page):
		_sc_page.visible = sc_view
	if is_instance_valid(_featured):
		_featured.visible = featured
	if is_instance_valid(_store):
		_store.visible = featured
	_content_list.visible = not sc_view
	_content_list.columns = 1 if category == BUNDLES_TAB else 2
	_fit_page_width()
	if sc_view:
		_prepare_scrolling.call_deferred(_page_scroll)
		return
	if featured:
		_show_banner()
		_update_ad_offer()
	if category == BUNDLES_TAB:
		for bundle: ShopBundle in CosmeticService.catalog.bundles:
			_content_list.add_child(_bundle_banner(bundle))
		_prepare_scrolling.call_deferred(_page_scroll)
		return
	var items: Array[CosmeticDefinition] = []
	for item: CosmeticDefinition in CosmeticService.catalog.all_items():
		if category >= 1 and item.category != category - 1:
			continue
		if featured and item.unlock_policy != CosmeticDefinition.UnlockPolicy.COIN_PURCHASE:
			continue
		items.append(item)
	for index: int in mini(FIRST_BATCH, items.size()):
		_add_item(items[index])
	_fill_queue = items.slice(FIRST_BATCH)
	set_process(not _fill_queue.is_empty())
	_prepare_scrolling.call_deferred(_page_scroll)
	if is_instance_valid(_tab_strip):
		_reveal_selected_chip.call_deferred()


func _reveal_selected_chip() -> void:
	if not is_instance_valid(_tab_strip):
		return
	for chip: Button in _tab_buttons:
		if int(chip.get_meta("shop_tab_index", -1)) != maxi(0, _selected_category):
			continue
		# Chip position is relative to the strip's row, so it maps straight onto scroll_horizontal.
		var left: int = int(chip.position.x)
		var right: int = int(chip.position.x + chip.size.x - _tab_strip.size.x)
		_tab_strip.scroll_horizontal = clampi(_tab_strip.scroll_horizontal, right, left)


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
	if is_instance_valid(_ad_button) and is_instance_valid(_ad_status):
		var remaining: int = MonetizationService.shop_bonus_remaining()
		_apply_ad_state(_ad_button, _ad_status, RewardedAdService.SHOP_BONUS, "shop_bonus_sc", remaining > 0,
			tr("AD_REMAINING_TODAY") % remaining, tr("AD_LIMIT_REACHED"))
	if is_instance_valid(_daily_button) and is_instance_valid(_daily_status):
		_apply_ad_state(_daily_button, _daily_status, RewardedAdService.DAILY_BONUS, "daily_bonus_sc",
			MonetizationService.daily_bonus_available(), tr("ADS_DAILY_BONUS_READY"),
			tr("ADS_DAILY_BONUS_CLAIMED") if MonetizationService.currency_rewards_remaining() > 0 else tr("AD_LIMIT_REACHED"))


## Localized states: verifying (SSV pending), limit reached, ready, loading, or unavailable with a retry tap.
func _apply_ad_state(button: Button, status: Label, reward_type: String, amount_key: String, allowed: bool,
		ready_text: String, done_text: String) -> void:
	var amount: int = int(load(MonetizationService.REWARD_CONFIG_PATH).get(amount_key))
	var state: String = MonetizationService.rewarded_state(MonetizationService.PLACEMENT_SHOP_BONUS)
	button.set_meta("ad_state", state)
	button.text = tr("AD_REWARD_AMOUNT") % amount
	if _verifying.has(reward_type):
		status.text = tr("ADS_VERIFYING_REWARD")
		button.disabled = true
	elif not allowed:
		status.text = done_text
		button.disabled = true
	elif state == "ready":
		status.text = ready_text
		button.disabled = false
	elif state == "loading":
		status.text = tr("AD_LOADING")
		button.disabled = true
	else:
		status.text = tr("ADS_UNAVAILABLE_RETRY")
		button.text = tr("ADS_RETRY")
		button.disabled = false


func _watch_ad() -> void:
	_watch(_ad_button, MonetizationService.show_shop_bonus_ad)


func _watch_daily_ad() -> void:
	_watch(_daily_button, MonetizationService.show_daily_bonus_ad)


func _watch(button: Button, show: Callable) -> void:
	if is_instance_valid(button) and button.get_meta("ad_state", "") == "unavailable":
		MonetizationService.retry_rewarded(MonetizationService.PLACEMENT_SHOP_BONUS)
		_update_ad_offer()
		return
	if not bool(show.call()):
		_preview_label.visible = true
		_preview_label.text = tr("AD_UNAVAILABLE")
		_update_ad_offer()


func _on_ad_event(_result: AdResult) -> void:
	_update_ad_offer()


func _on_reward_finished(reward_type: String, granted: bool) -> void:
	if not reward_type in [RewardedAdService.SHOP_BONUS, RewardedAdService.DAILY_BONUS]:
		return
	var verified: bool = _verifying.has(reward_type)
	_verifying.erase(reward_type)
	var amount_key: String = "daily_bonus_sc" if reward_type == RewardedAdService.DAILY_BONUS else "shop_bonus_sc"
	_preview_label.visible = true
	if granted:
		_preview_label.text = tr("AD_REWARD_GRANTED") % int(load(MonetizationService.REWARD_CONFIG_PATH).get(amount_key))
	else:
		# A server refusal after verification is a limit, not a skipped ad.
		_preview_label.text = tr("AD_LIMIT_REACHED") if verified else tr("AD_REWARD_SKIPPED")
	_update_ad_offer()
	_refresh()


func _on_reward_pending(reward_type: String) -> void:
	if not reward_type in [RewardedAdService.SHOP_BONUS, RewardedAdService.DAILY_BONUS]:
		return
	_verifying[reward_type] = true
	_preview_label.visible = true
	_preview_label.text = tr("ADS_VERIFYING_REWARD")
	_update_ad_offer()


func _style_tab(tab: Button, active: bool) -> void:
	if page == &"customization":
		_style_chip(tab, active)
		return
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


## Selected: dark teal, cyan border, cyan ink, soft glow. Unselected: navy, thin purple border, white ink.
func _style_chip(chip: Button, active: bool) -> void:
	var tint: Color = ArenaPremiumTheme.CYAN if active else Color("#C9C3EC")
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
		var face := StyleBoxFlat.new()
		face.bg_color = Color("#0F3138") if active else Color("#161838")
		face.border_color = ArenaPremiumTheme.CYAN if active or state == &"focus" else Color("#3D347A")
		face.set_border_width_all(maxi(2, ArenaPremiumTheme.px(0.9)))
		face.set_corner_radius_all(ArenaPremiumTheme.px(12))
		face.content_margin_left = ArenaPremiumTheme.px(11)
		face.content_margin_right = ArenaPremiumTheme.px(12)
		if active:
			face.shadow_color = Color(ArenaPremiumTheme.CYAN, 0.32)
			face.shadow_size = ArenaPremiumTheme.px(4)
		chip.add_theme_stylebox_override(state, face)
	for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
		chip.add_theme_color_override("font%s_color" % state, ArenaPremiumTheme.CYAN if active else ArenaPremiumTheme.TEXT)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		chip.add_theme_color_override("icon_%s_color" % state, tint)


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
	# Horizontal carousel only; vertical drag must keep scrolling the shop page.
	if get_viewport().gui_get_hovered_control() is BaseButton:
		_swipe_origin = Vector2(-1, -1)
		_swipe_from = -1.0
		return
	var pressed: bool
	var point := Vector2.ZERO
	if event is InputEventScreenTouch:
		pressed = (event as InputEventScreenTouch).pressed
		point = (event as InputEventScreenTouch).position
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		pressed = (event as InputEventMouseButton).pressed
		point = (event as InputEventMouseButton).position
	else:
		return
	if pressed:
		_swipe_origin = point
		_swipe_from = point.x
	elif _swipe_origin.x >= 0.0:
		var delta: Vector2 = point - _swipe_origin
		_swipe_origin = Vector2(-1, -1)
		_swipe_from = -1.0
		if absf(delta.x) > 80.0 and absf(delta.x) > absf(delta.y) * 1.25:
			_banner_index += -1 if delta.x > 0.0 else 1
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
	body.add_child(_bundle_showcase(bundle))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(gap)
	var price: int = bundle.price_for_unowned(CosmeticService.catalog, CosmeticService.inventory.entitlements())
	var savings: HBoxContainer = _bundle_savings(bundle, price)
	if savings != null:
		body.add_child(savings)
	var buy: Button = _price_pill(price, price <= 0)
	buy.pressed.connect(func() -> void:
		_preview_dialog.open_bundle(bundle, price))
	var preview_btn := ArcadeButton.new()
	preview_btn.text = tr("COS_PREVIEW")
	preview_btn.custom_minimum_size = Vector2(240, 88)
	preview_btn.pressed.connect(func() -> void:
		_preview_dialog.open_bundle(bundle, price))
	# Bottom row keeps the banner's middle free, so vertical drags there still scroll the page.
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 16)
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_child(buy)
	actions.add_child(preview_btn)
	body.add_child(actions)
	return card


## The four real items of the bundle, each on a glowing tile tinted by its rarity.
func _bundle_showcase(bundle: ShopBundle) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "BundleItems"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	var owned: Dictionary = CosmeticService.inventory.entitlements()
	for id: String in bundle.item_ids:
		var item: CosmeticDefinition = CosmeticService.catalog.get_item(id)
		var tint: Color = ShopDesign.rarity_color(item.rarity) if item != null else ShopDesign.BORDER
		var tile := PremiumSurface.new({"radius": 14.0, "border_width": 1.6, "fill_a": tint.darkened(0.5),
			"fill_b": Color("#0A0C1E"), "gradient_angle": 1.57, "border_a": tint.lightened(0.25),
			"border_b": tint.darkened(0.2), "glow_color": Color(tint, 0.4), "glow_size": 6.0, "inner_glow": 0.3})
		tile.custom_minimum_size = Vector2(0, 150)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.size_flags_stretch_ratio = 1.0
		row.add_child(tile)
		var art := TextureRect.new()
		art.texture = ShopProductIcons.texture_for_offer(id)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(art)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
		if owned.has(id):
			art.modulate = Color(1, 1, 1, 0.45)
			var check := TextureRect.new()
			check.texture = ArcadeIcons.texture(&"check")
			check.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			check.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tile.add_child(check)
			check.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			check.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 44)
	return row


## "worth" price struck through plus the discount, only when buying the bundle really saves coins.
func _bundle_savings(bundle: ShopBundle, price: int) -> HBoxContainer:
	var owned: Dictionary = CosmeticService.inventory.entitlements()
	var full: int = 0
	for id: String in bundle.item_ids:
		var item: CosmeticDefinition = CosmeticService.catalog.get_item(id)
		if item != null and not owned.has(id) and item.unlock_policy in [CosmeticDefinition.UnlockPolicy.COIN_PURCHASE,
				CosmeticDefinition.UnlockPolicy.BUNDLE]:
			full += item.price_sc
	if price <= 0 or full <= price:
		return null
	var row := HBoxContainer.new()
	row.name = "BundleSavings"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 18)
	var worth := Label.new()
	worth.text = tr("HOME_WALLET") % WalletChip.grouped(full)
	worth.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 8)
	worth.add_theme_color_override("font_color", Color("#FFFFFF", 0.6))
	row.add_child(worth)
	var strike := ColorRect.new()
	strike.color = Color("#FF4D6D")
	strike.mouse_filter = Control.MOUSE_FILTER_IGNORE
	worth.add_child(strike)
	strike.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	strike.offset_top = -2
	strike.offset_bottom = 2
	var discount := Label.new()
	discount.text = "-%d%%" % roundi(100.0 * (full - price) / full)
	discount.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 10)
	discount.add_theme_font_override("font", _bold(discount))
	discount.add_theme_color_override("font_color", Color("#1A0B00"))
	var badge := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = DesignTokens.REWARD
	style.set_corner_radius_all(24)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	badge.add_theme_stylebox_override("panel", style)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(discount)
	row.add_child(badge)
	return row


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


## Adds the cards below the first screen a batch per frame (driven by _process, so nothing resumes after the
## screen is freed); a newer refresh replaces the queue.
func _process(_delta: float) -> void:
	if _fill_queue.is_empty() or not is_instance_valid(_content_list):
		_fill_queue.clear()
		set_process(false)
		return
	for item: CosmeticDefinition in _fill_queue.slice(0, BATCH):
		_add_item(item)
	_fill_queue = _fill_queue.slice(BATCH)


func _add_item(item: CosmeticDefinition) -> void:
	var owned: bool = CosmeticService.owned(item.cosmetic_id)
	var equipped: bool = _is_equipped(item.cosmetic_id)
	var purchasable: bool = item.unlock_policy == CosmeticDefinition.UnlockPolicy.COIN_PURCHASE
	var state_key: String = "%s|%s|%s" % [owned, equipped, TranslationServer.get_locale()]
	var cached: Control = _card_cache.get(item.cosmetic_id) as Control
	if is_instance_valid(cached) and cached.get_meta("state_key", "") == state_key:
		_content_list.add_child(cached)
		return
	if is_instance_valid(cached) and not cached.is_inside_tree():
		# Deferred: this refresh may run inside the card's own signal (equip / buy).
		cached.queue_free()
	var before: int = _content_list.get_child_count()
	_build_item(item, owned, equipped, purchasable)
	if _content_list.get_child_count() > before:
		var card: Control = _content_list.get_child(before) as Control
		card.set_meta("state_key", state_key)
		_card_cache[item.cosmetic_id] = card


func _build_item(item: CosmeticDefinition, owned: bool, equipped: bool, purchasable: bool) -> void:
	if page == &"customization":
		var product := CosmeticProductCard.new(item, owned, equipped)
		product.preview_requested.connect(func() -> void:
			_open_product_preview(item, owned, equipped, purchasable))
		product.action_requested.connect(func() -> void:
			if product.state == CosmeticProductCard.State.OWNED:
				_equip(item.cosmetic_id)
			elif product.state == CosmeticProductCard.State.PURCHASABLE:
				_ask_purchase(item.cosmetic_id, item.price_sc))
		_content_list.add_child(product)
		return
	var card := ShopProductCard.new()
	card.configure_cosmetic(item, owned, equipped, purchasable)
	card.preview_requested.connect(func() -> void:
		_open_product_preview(item, owned, equipped, purchasable))
	card.action_requested.connect(func() -> void:
		if owned and not equipped:
			_equip(item.cosmetic_id)
		elif purchasable and not owned:
			_ask_purchase(item.cosmetic_id, item.price_sc)
		else:
			_open_product_preview(item, owned, equipped, purchasable))
	_content_list.add_child(card)


func _equip(cosmetic_id: String) -> void:
	var done: bool = CosmeticService.equip(cosmetic_id)
	_refresh()
	if done and page == &"customization" and is_instance_valid(_preview_label):
		_preview_label.visible = true
		_preview_label.text = tr("OS33_EQUIP_DONE") % _offer_name(cosmetic_id)
		if not ArenaPremiumTheme.reduced_motion():
			_preview_label.modulate.a = 0.0
			_preview_label.create_tween().tween_property(_preview_label, "modulate:a", 1.0, 0.18)


func _open_product_preview(item: CosmeticDefinition, owned: bool, equipped: bool, purchasable: bool) -> void:
	_preview_item(item)
	_preview_dialog.open_cosmetic(item, owned, equipped, purchasable)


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


func _ask_purchase(offer: String, price: int) -> void:
	if price <= 0:
		_preview_label.visible = true
		_preview_label.text = tr("COS_ALREADY_OWNED")
		return
	_pending_offer = offer
	_dialog.open(_offer_name(offer), price, CosmeticService.wallet_balance(), offer)


func _offer_name(offer: String) -> String:
	var item: CosmeticDefinition = CosmeticService.catalog.get_item(offer)
	if item != null:
		return tr(item.title_key)
	for bundle: ShopBundle in CosmeticService.catalog.bundles:
		if bundle.bundle_id == offer:
			return tr(bundle.title_key)
	return offer


func _confirm_purchase() -> void:
	var result: Dictionary = await CosmeticService.purchase(_pending_offer)
	_preview_label.visible = true
	if result.get("status") == EconomyService.RESULT_SUCCESS:
		OnlineService.track_analytics("economy", {"stage":"spend_shown"})
		_preview_label.text = tr("COS_PURCHASE_SUCCESS")
	else:
		_preview_label.text = tr("COS_PURCHASE_" + str(result.get("status", "TRANSACTION_FAILED")))
	_refresh()


func _purchase_result(_result: Dictionary) -> void:
	_refresh()


func _exit_tree() -> void:
	_fill_queue.clear()
	# Cached cards outside the grid are orphans: free them with the screen.
	for card: Variant in _card_cache.values():
		if is_instance_valid(card) and not (card as Node).is_inside_tree():
			(card as Node).queue_free()
	_card_cache.clear()
	if is_instance_valid(_preview_dialog):
		_preview_dialog.close()
	AudioService.stop_pack_preview()
