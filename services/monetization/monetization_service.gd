extends Node

signal availability_changed
## Emitted when a rewarded ad closes; granted is true when its SC reward was saved.
signal reward_finished(reward_type: String, granted: bool)
signal banner_reservation_changed(height: int)
signal purchase_flow_changed(state: String, product_id: String)
## An online currency reward was earned and now waits for the server's AdMob SSV grant.
signal reward_pending(reward_type: String)

enum Flow {
	DISABLED,
	CONNECTING,
	LOADING_PRODUCTS,
	READY,
	PURCHASING,
	PENDING,
	VERIFYING,
	GRANT_PENDING,
	COMPLETED,
	FAILED,
}

const AD_CONFIG_PATH: String = "res://data/monetization/ad_config.tres"
const REWARD_CONFIG_PATH: String = "res://data/monetization/reward_config.tres"
const PLACEMENT_GAME_OVER: String = "interstitial_natural_game_over"
const PLACEMENT_SHOP_BONUS: String = "rewarded_shop_bonus"
const PLACEMENT_DAILY_BONUS: String = "rewarded_daily_bonus"
const PLACEMENT_GAME_OVER_CONTINUE: String = "game_over_continue"
const PLACEMENT_GAME_OVER_DOUBLE_SCORE: String = "game_over_double_score"
const MZG_SETTING: String = "online/mzg_purchase_api_base_url"
var _result_finalized_for_interstitial: bool = false

var ad_provider: AdProvider
var purchase_provider: PurchaseProvider
var consent: ConsentService
var frequency: AdFrequencyPolicy
var rewarded_ads: RewardedAdService
var interstitial_ads: InterstitialController
var banner_ads: BannerController
var entitlement_policy: AdEntitlementPolicy
var placement_policy: AdPlacementPolicy
var fullscreen: FullscreenCoordinator
var purchases: PurchaseService
var entitlements: EntitlementService
var ads_enabled: bool
var purchases_enabled: bool
var flow_state: Flow = Flow.DISABLED
var store_products: Dictionary = {} # product_id -> PurchaseResult
var _ad_config: AdConfig
var _music_before_fullscreen: StringName = &""
var _mzg: MzgPurchaseClient
var _mzg_http: OnlineHttp
var _pending_verifications: Array[Dictionary] = []
var _active_product_id: String = ""
var _catalog: MonetizationProductCatalog
var _ranked_session_active: bool = false
var ad_analytics := AdAnalytics.new()
var _ssv_polling: Dictionary = {} # request_id -> true while a status poll runs
var _last_iap_reason: String = "-"
var _pending_retry_running: bool = false


func set_ranked_session_active(active: bool) -> void:
	_ranked_session_active = active
	if active and banner_ads != null:
		banner_ads.hide_banner()
	banner_reservation_changed.emit(banner_reserved_height())


func ranked_session_active() -> bool:
	return _ranked_session_active


func _ready() -> void:
	_ad_config = load(AD_CONFIG_PATH) as AdConfig
	if _ad_config == null:
		_ad_config = AdConfig.new()
	var reward_config: Resource = load(REWARD_CONFIG_PATH)
	_catalog = load("res://data/monetization/product_catalog.tres") as MonetizationProductCatalog
	var admob: AdMobAdProvider = AdMobAdProvider.new() if _ad_config.ads_enabled and AdMobAdProvider.available() else null
	if admob != null:
		admob.load_guard = _provider_load_allowed
		admob.rewards_by_placement = {
			PLACEMENT_SHOP_BONUS: [RewardedAdService.SHOP_BONUS, int(reward_config.get("shop_bonus_sc"))],
			PLACEMENT_DAILY_BONUS: [RewardedAdService.DAILY_BONUS, int(reward_config.get("daily_bonus_sc"))],
			PLACEMENT_GAME_OVER_CONTINUE: [RewardedAdService.GAME_OVER_CONTINUE, 1],
			PLACEMENT_GAME_OVER_DOUBLE_SCORE: [RewardedAdService.GAME_OVER_DOUBLE_SCORE, 1],
		}
		admob.initialization_completed.connect(_on_ads_initialized)
		ad_provider = admob
	else:
		ad_provider = DisabledAdProvider.new()
		ad_provider.initialize(_ad_config)
	var has_singleton: bool = Engine.has_singleton(AndroidPurchaseProvider.SINGLETON)
	if AndroidPurchaseProvider.available():
		purchase_provider = AndroidPurchaseProvider.new()
		_set_flow(Flow.CONNECTING)
	else:
		purchase_provider = DisabledPurchaseProvider.new()
		purchase_provider.last_error = "NO_STORE"
		_set_flow(Flow.DISABLED)
	_log_iap("platform=%s singleton=%s provider=%s" % [OS.get_name(), has_singleton,
		"android" if purchase_provider is AndroidPurchaseProvider else "disabled"])
	consent = ConsentService.new(admob)
	if admob != null:
		admob.consent_result.connect(consent.apply_refresh)
	# The Android bridge always sends child-directed, under-age-of-consent and G-rating signals (Families policy).
	consent.set_audience_classification(_ad_config.audience_classification, _ad_config.audience_classification != "unknown", admob != null)
	var saved: Dictionary = SaveService.store.monetization_payload()
	var raw_frequency: Variant = saved.get("ad_frequency", {})
	frequency = AdFrequencyPolicy.new(_ad_config, raw_frequency if raw_frequency is Dictionary else {})
	fullscreen = FullscreenCoordinator.new()
	entitlement_policy = AdEntitlementPolicy.new()
	placement_policy = AdPlacementPolicy.new()
	interstitial_ads = InterstitialController.new(ad_provider, frequency, _ad_config, fullscreen, CosmeticService.persist_ad_frequency)
	var raw_transactions: Variant = saved.get("reward_transactions", {})
	var reward_store := RewardTransactionStore.new(raw_transactions if raw_transactions is Dictionary else {}, CosmeticService.persist_reward_transactions)
	rewarded_ads = RewardedAdService.new(ad_provider, frequency, reward_store,
		_grant_rewarded_transaction, reward_config,
		CosmeticService.persist_ad_frequency, fullscreen, _reward_request_allowed)
	rewarded_ads.recover_pending()
	ad_provider.ad_event.connect(ad_analytics.on_ad_event)
	ad_analytics.event_logged.connect(_track_reward_result)
	var raw_entitlements: Variant = saved.get("purchase_entitlements", {})
	entitlements = EntitlementService.new(raw_entitlements if raw_entitlements is Dictionary else {}, CosmeticService.persist_purchase_entitlements)
	purchases = PurchaseService.new(purchase_provider, _catalog, entitlements, _verify_purchase, _refresh_verified_entitlements)
	banner_ads = BannerController.new(ad_provider, _ad_config, placement_policy, entitlement_policy, entitlements,
		_banners_may_show, _active_profile_id)
	banner_ads.reservation_changed.connect(func(height: int) -> void: banner_reservation_changed.emit(height))
	_mzg_http = OnlineHttp.new()
	add_child(_mzg_http)
	var mzg_base: String = str(ProjectSettings.get_setting(MZG_SETTING, MzgPurchaseClient.DEFAULT_BASE))
	_mzg = MzgPurchaseClient.new(_mzg_http, mzg_base)
	_load_pending_verifications(saved)
	_update_active_profile()
	OnlineService.changed.connect(_update_active_profile)
	OnlineService.live_ad_policy_changed.connect(_apply_live_ad_policy)
	frequency.apply_live_policy(OnlineService.live_ad_policy())
	ads_enabled = false
	purchases_enabled = false
	consent.changed.connect(_on_consent_changed)
	AppState.foreground_changed.connect(_on_foreground_changed)
	fullscreen.presentation_started.connect(_on_presentation_started)
	fullscreen.presentation_finished.connect(_on_presentation_finished)
	purchases.purchase_state_changed.connect(_on_purchase_state_changed)
	purchases.entitlement_refresh_requested.connect(_on_entitlements_changed)
	purchases.catalog_changed.connect(_on_catalog_changed)
	purchase_provider.readiness_changed.connect(_on_store_readiness_changed)
	# Every listener is connected and the catalog ids are handed over before billing starts connecting.
	purchases.query_catalog()
	purchase_provider.initialize()
	if admob != null:
		consent.refresh.call_deferred()
	_recover_pending.call_deferred()


func _exit_tree() -> void:
	if rewarded_ads != null:
		rewarded_ads.dispose()
	if interstitial_ads != null:
		interstitial_ads.dispose()
	if banner_ads != null:
		banner_ads.dispose()
	if purchases != null:
		purchases.dispose()
	if ad_provider != null:
		ad_provider.dispose()
	if purchase_provider != null:
		purchase_provider.dispose()
	rewarded_ads = null
	interstitial_ads = null
	banner_ads = null
	fullscreen = null
	purchases = null
	entitlements = null
	frequency = null
	consent = null
	entitlement_policy = null
	placement_policy = null
	ad_provider = null
	purchase_provider = null
	_ad_config = null
	_mzg = null
	_catalog = null


func can_request_ads() -> bool:
	return ads_enabled and _ad_config != null and _ad_config.ads_enabled \
		and consent != null and consent.ads_may_be_requested()


func _apply_live_ad_policy() -> void:
	if frequency != null:
		frequency.apply_live_policy(OnlineService.live_ad_policy())
	if banner_ads != null:
		banner_ads.on_entitlements_changed()
	if ad_provider != null and AppState.foreground and can_request_ads() and not _ranked_session_active:
		ad_provider.resume()
	availability_changed.emit()


func _provider_load_allowed(format: String, placement: String) -> bool:
	if not AppState.foreground or not can_request_ads() or _ranked_session_active:
		return false
	if format == "interstitial":
		return _ad_config.interstitial_enabled and _live_interstitial_allowed() and forced_ads_allowed()
	if not _ad_config.rewarded_enabled:
		return false
	if not placement.is_empty():
		return _reward_placement_allowed(placement)
	for key: String in [PLACEMENT_SHOP_BONUS, PLACEMENT_DAILY_BONUS, PLACEMENT_GAME_OVER_CONTINUE, PLACEMENT_GAME_OVER_DOUBLE_SCORE]:
		if _reward_placement_allowed(key):
			return true
	return false


func _live_interstitial_allowed() -> bool:
	return OnlineService.live_ad_allowed("interstitial_enabled", "result_interstitial")


func _reward_placement_allowed(placement: String) -> bool:
	if _ranked_session_active or (frequency != null and frequency.daily_rewarded_remaining(_utc_day()) <= 0) \
			or (OnlineService.has_feature("FEATURE_REWARDED_ADS") and not OnlineService.enabled("FEATURE_REWARDED_ADS")):
		return false
	match placement:
		PLACEMENT_GAME_OVER_CONTINUE:
			return feature_rewarded_continue()
		PLACEMENT_GAME_OVER_DOUBLE_SCORE:
			return feature_rewarded_double_score()
		PLACEMENT_SHOP_BONUS:
			return shop_bonus_remaining() > 0
		PLACEMENT_DAILY_BONUS:
			return daily_bonus_available()
	return false


func _currency_reward_available(placement: String) -> bool:
	return (not OnlineService.has_feature("FEATURE_REWARDED_ADS") or OnlineService.enabled("FEATURE_REWARDED_ADS")) \
		and OnlineService.live_ad_allowed(placement, placement) and (OnlineService.player.is_empty() \
		or not OnlineService.has_feature("FEATURE_ADMOB_SSV") or OnlineService.enabled("FEATURE_ADMOB_SSV"))


func _reward_request_allowed(context: AdRequestContext) -> bool:
	return context != null and can_request_ads() and _ad_config.rewarded_enabled \
		and _reward_placement_allowed(context.placement_id) \
		and context.consent_permits_ads and context.foreground and not context.round_active \
		and not context.purchase_active and not context.fullscreen_active \
		and fullscreen != null and not fullscreen.is_active()


func set_audience_classification(kind: String, confirmed: bool, child_signals_configured: bool) -> void:
	consent.set_audience_classification(kind, confirmed, child_signals_configured)


func refresh_consent() -> void:
	consent.refresh()


func show_privacy_options() -> bool:
	return consent.show_privacy_options()


func privacy_options_available() -> bool:
	return consent != null and consent.privacy_options_available()


func product_purchase_available() -> bool:
	return purchases_enabled and purchase_provider != null and purchase_provider.is_available() \
		and purchase_provider.are_products_ready() and flow_state == Flow.READY \
		and not OnlineService.player.is_empty()


## Why purchases are off, or "" when they are available. Codes: NO_STORE, CONNECTING, LOADING_PRODUCTS,
## SIGNED_OUT, BUSY, or the store's own failure (BILLING_UNAVAILABLE, NO_PRODUCTS, NETWORK_ERROR, ...).
func purchase_unavailable_reason() -> String:
	if product_purchase_available():
		return ""
	if purchase_provider == null or not purchase_provider.supports_store():
		return "NO_STORE"
	if not purchase_provider.is_store_ready():
		return purchase_provider.last_error if not purchase_provider.last_error.is_empty() else "CONNECTING"
	if not purchase_provider.are_products_ready():
		return purchase_provider.last_error if not purchase_provider.last_error.is_empty() else "LOADING_PRODUCTS"
	if OnlineService.player.is_empty() or str(OnlineService.player.get("id", "")).is_empty():
		return "SIGNED_OUT"
	return "BUSY"


## Localized message key for the current unavailable reason ("" when purchases are available).
func store_status_key() -> String:
	var reason: String = purchase_unavailable_reason()
	match reason:
		"":
			return ""
		"CONNECTING", "LOADING_PRODUCTS":
			return "MONETIZATION_LOADING_PRODUCTS"
		"NO_STORE":
			return "IAP_ERR_NO_STORE"
		"SIGNED_OUT":
			return "IAP_ERR_SIGNED_OUT"
		"BILLING_UNAVAILABLE":
			return "IAP_ERR_BILLING_UNAVAILABLE"
		"NO_PRODUCTS", "ITEM_UNAVAILABLE":
			return "IAP_ERR_NO_PRODUCTS"
		"DEVELOPER_ERROR":
			return "IAP_ERR_CONFIG"
		"NETWORK_ERROR", "SERVICE_UNAVAILABLE", "BILLING_DISCONNECTED", "SERVICE_DISCONNECTED", "NOT_CONNECTED", "ERROR":
			return "IAP_ERR_NETWORK"
		"BUSY":
			return "MONETIZATION_PROCESSING"
	return "MONETIZATION_STORE_UNAVAILABLE"


## A manual retry makes sense: the store exists but its connection or catalog failed.
func store_retryable() -> bool:
	var reason: String = purchase_unavailable_reason()
	return not reason in ["", "NO_STORE", "SIGNED_OUT", "BUSY", "CONNECTING", "LOADING_PRODUCTS"]


func retry_store() -> void:
	if purchase_provider == null or not purchase_provider.supports_store():
		return
	_log_iap("manual retry (reason=%s)" % purchase_unavailable_reason())
	purchase_provider.last_error = ""
	purchases.query_catalog()
	purchase_provider.refresh()
	_on_store_readiness_changed()


func store_product(product_id: String) -> PurchaseResult:
	return store_products.get(product_id) as PurchaseResult


func forced_ads_allowed() -> bool:
	if _ads_suppressed_for_onboarding():
		return false
	if entitlement_policy == null:
		return can_request_ads()
	return entitlement_policy.forced_ads_allowed(entitlements, can_request_ads(), _active_profile_id())


func _ads_suppressed_for_onboarding() -> bool:
	if not SaveService.store.onboarding_complete:
		return true
	return SaveService.store.suppress_ads_for_first_run


func _banners_may_show() -> bool:
	# No banners on iOS (product decision); rewarded and interstitial ads still run.
	return not OS.has_feature("ios") and AppState.foreground and can_request_ads() and not _ads_suppressed_for_onboarding() and not _ranked_session_active \
		and OnlineService.live_ad_allowed("banner_enabled", "menu_banner")


func banner_reserved_height() -> int:
	if _ranked_session_active:
		return 0
	return banner_ads.reserved_height() if banner_ads != null else 0


func sync_banner_screen(scene_path: String, page: StringName = &"") -> void:
	if banner_ads == null:
		return
	if _ranked_session_active:
		banner_ads.hide_banner()
		return
	banner_ads.sync_screen(scene_path, page)


func _active_profile_id() -> String:
	var profile_id: Variant = OnlineService.player.get("id")
	return str(profile_id) if profile_id is String and not str(profile_id).is_empty() else "local-profile"


func begin_store_purchase(product_id: String) -> String:
	if not product_purchase_available():
		return ""
	_active_product_id = product_id
	_set_flow(Flow.PURCHASING, product_id)
	var request: String = purchases.begin_purchase(product_id)
	if not request.is_empty():
		OnlineService.track_analytics("purchase", {"stage":"checkout_started"})
	return request


func restore_store_purchases() -> void:
	if purchase_provider != null and purchase_provider.is_available():
		purchases.restore_purchases()


func open_sc_packs_requested() -> void:
	# Shop listens via purchase_flow_changed / dedicated signal; SceneRouter used by PurchaseSheet CTA.
	pass


func _verify_purchase(transaction: PurchaseTransaction) -> void:
	if transaction == null:
		return
	if OnlineService.player.is_empty():
		_queue_pending(transaction)
		_set_flow(Flow.FAILED, transaction.product_id)
		return
	_set_flow(Flow.VERIFYING, transaction.product_id)
	var token: String = await OnlineService.firebase_id_token()
	if token.is_empty():
		_queue_pending(transaction)
		_set_flow(Flow.FAILED, transaction.product_id)
		return
	if transaction.platform == "android" and transaction.purchase_token.is_empty():
		_set_flow(Flow.FAILED, transaction.product_id)
		return
	var reply: OnlineHttp.Reply = await _mzg.verify(token, transaction.platform, transaction.product_id, transaction.purchase_token)
	if not reply.ok() or not reply.data is Dictionary:
		_queue_pending(transaction)
		_set_flow(Flow.FAILED, transaction.product_id)
		return
	var status: String = str(reply.data.get("status", ""))
	var grant_status: String = str(reply.data.get("grantStatus", ""))
	var mzg_tx: String = str(reply.data.get("transactionId", ""))
	if status == "PENDING":
		_queue_pending(transaction, mzg_tx)
		_set_flow(Flow.PENDING, transaction.product_id)
		return
	if status not in ["VERIFIED", "ALREADY_PROCESSED"]:
		_set_flow(Flow.FAILED, transaction.product_id)
		return
	# StoreKit finishes by its own transaction id, not MZG's.
	if not transaction.has_meta("store_transaction_id"):
		transaction.set_meta("store_transaction_id", transaction.transaction_id)
	transaction.transaction_id = mzg_tx if not mzg_tx.is_empty() else transaction.transaction_id
	if grant_status != "GRANTED":
		_set_flow(Flow.GRANT_PENDING, transaction.product_id)
		grant_status = await _poll_grant(token, transaction.transaction_id)
	if grant_status != "GRANTED":
		_queue_pending(transaction, transaction.transaction_id)
		_set_flow(Flow.GRANT_PENDING, transaction.product_id)
		return
	await _apply_granted(transaction)
	_set_flow(Flow.COMPLETED, transaction.product_id)
	_set_flow(Flow.READY, "")


func _poll_grant(id_token: String, transaction_id: String) -> String:
	for _attempt in range(8):
		await get_tree().create_timer(0.75).timeout
		var reply: OnlineHttp.Reply = await _mzg.transaction(id_token, transaction_id)
		if reply.ok() and reply.data is Dictionary:
			var grant_status: String = str(reply.data.get("grantStatus", ""))
			if grant_status == "GRANTED":
				return "GRANTED"
			if grant_status in ["FAILED"]:
				return grant_status
	return "PENDING"


func _apply_granted(transaction: PurchaseTransaction) -> void:
	transaction.state = "VERIFIED"
	transaction.verification_status = "VERIFIED"
	transaction.set_meta("grant_status", "GRANTED")
	var result := PurchaseResult.new()
	result.request_id = transaction.request_id
	result.transaction_id = transaction.transaction_id
	result.product_id = transaction.product_id
	result.status = "VERIFIED"
	result.verification_status = "VERIFIED"
	var product: PurchaseProduct = _catalog.get_product(transaction.product_id) if _catalog != null else null
	if product != null and product.product_type == "CONSUMABLE" and product.coin_amount > 0:
		CosmeticService.apply_iap_credit(transaction.transaction_id, product.coin_amount)
	if purchases.handle_verified(result, transaction):
		_on_entitlements_changed()
	await _refresh_verified_entitlements()
	await _refresh_wallet()
	_remove_pending(transaction.purchase_token)


func refresh_online_economy() -> void:
	## Pull both snapshots after sign-in, without waiting for the store to fetch the wallet.
	_refresh_wallet.call_deferred()
	await _refresh_verified_entitlements()


func _refresh_wallet() -> void:
	if OnlineService.player.is_empty() or not OnlineService.enabled("FEATURE_SOFT_CURRENCY"):
		return
	var profile_id: String = str(OnlineService.player.get("id", ""))
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/economy/wallet")
	if profile_id != str(OnlineService.player.get("id", "")):
		return
	var balance: int = _sc_balance(reply)
	if balance >= 0:
		var revision: int = _wallet_integer(reply.data.get("revision"))
		if revision >= 0:
			CosmeticService.reconcile_server_wallet(balance, "wallet-sync:%s:%d" % [profile_id, revision])


func _sc_balance(reply: OnlineHttp.Reply) -> int:
	if not reply.ok() or not reply.data is Dictionary or reply.data.get("currency_code") != "SC":
		return -1
	return _wallet_integer(reply.data.get("balance"))


func _wallet_integer(balance: Variant) -> int:
	# JSON decoding represents numbers as floats. The API's PostgreSQL Int is bounded.
	if not (balance is float or balance is int):
		return -1
	var amount: float = float(balance)
	if not is_finite(amount) or amount < 0.0 or amount > 2147483647.0 or amount != floorf(amount):
		return -1
	return int(amount)


func _refresh_verified_entitlements() -> void:
	if OnlineService.player.is_empty() or not OnlineService.enabled("FEATURE_PURCHASE_VERIFICATION"):
		return
	var profile_id := str(OnlineService.player.get("id", ""))
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/monetization/entitlements")
	if reply.ok() and reply.data is Dictionary and reply.data.get("entitlements") is Array:
		# Reflex Rush snapshot is authoritative (includes revoke).
		entitlements.apply_server_snapshot(reply.data, profile_id)
		_on_entitlements_changed()
		return
	# Fallback only when RR snapshot is unavailable — never override a successful empty revoke.
	await _refresh_entitlements_from_mzg(profile_id)


func _refresh_entitlements_from_mzg(profile_id: String) -> void:
	if _mzg == null or profile_id.is_empty():
		return
	var token: String = await OnlineService.firebase_id_token()
	if token.is_empty():
		return
	var mzg_reply: OnlineHttp.Reply = await _mzg.entitlements(token)
	if not mzg_reply.ok() or not mzg_reply.data is Dictionary:
		return
	var mapped: Dictionary = _map_mzg_entitlement_snapshot(mzg_reply.data)
	if mapped.get("entitlements") is Array:
		entitlements.apply_server_snapshot(mapped, profile_id)
		_on_entitlements_changed()


func _map_mzg_entitlement_snapshot(payload: Dictionary) -> Dictionary:
	var rows: Array = []
	var raw: Variant = payload.get("entitlements")
	if not raw is Array or _catalog == null:
		return { "entitlements": rows }
	for entry: Variant in raw:
		if not entry is Dictionary:
			continue
		var product_id := str(entry.get("product_id", entry.get("productId", "")))
		var transaction_id := str(entry.get("transaction_id", entry.get("transactionId", "")))
		if product_id.is_empty() or transaction_id.is_empty():
			continue
		var product: PurchaseProduct = _catalog.get_product(product_id)
		if product == null:
			continue
		for entitlement_id in product.entitlement_ids:
			rows.append({
				"entitlementId": entitlement_id,
				"productId": product_id,
				"transactionId": transaction_id,
			})
	return { "entitlements": rows }


func _update_active_profile() -> void:
	if purchases == null:
		return
	var id: Variant = OnlineService.player.get("id")
	purchases.set_current_profile(str(id) if id is String else "")
	if rewarded_ads != null:
		# Same id the reward requests carry (player id online, "local-profile" offline); a mismatch blocked every
		# rewarded ad for signed-in players.
		rewarded_ads.set_current_profile(_active_profile_id())
		if not OnlineService.player.is_empty():
			_poll_ssv_pending.call_deferred()
	_refresh_purchase_readiness()
	_on_entitlements_changed()


func _on_consent_changed() -> void:
	if consent.ads_may_be_requested() and ad_provider is AdMobAdProvider and not ad_provider.is_initialized():
		ad_provider.initialize(_ad_config)
	if banner_ads != null:
		banner_ads.on_entitlements_changed()
	availability_changed.emit()


func _on_ads_initialized() -> void:
	ads_enabled = true
	if interstitial_ads != null and _live_interstitial_allowed():
		interstitial_ads.ensure_loaded(PLACEMENT_GAME_OVER)
	if banner_ads != null:
		banner_ads.on_entitlements_changed()
	availability_changed.emit()


func record_run(game_mode: String, eligible: bool) -> void:
	if SaveService.store.suppress_ads_for_first_run:
		if eligible and game_mode == "classic":
			OnlineService.track_analytics("onboarding", {"stage":"first_game_completed"})
			OnlineService.track_analytics("onboarding", {"stage":"completed"})
		SaveService.store.suppress_ads_for_first_run = false
		SaveService.persist()
		if banner_ads != null:
			banner_ads.on_entitlements_changed()
	if frequency != null:
		var runs: int = frequency.completed_runs()
		frequency.record_completed_run(_utc_day(), game_mode, eligible)
		if frequency.completed_runs() != runs:
			CosmeticService.persist_ad_frequency(frequency.export_data())
	if interstitial_ads != null and _live_interstitial_allowed() and forced_ads_allowed():
		interstitial_ads.ensure_loaded(PLACEMENT_GAME_OVER)


func feature_rewarded_continue() -> bool:
	return OnlineService.live_ad_allowed("rewarded_continue", "result_continue") \
		and _feature_rewarded_gate(_ad_config != null and _ad_config.feature_rewarded_continue, "FEATURE_REWARDED_CONTINUE")


func feature_rewarded_double_score() -> bool:
	return OnlineService.live_ad_allowed("rewarded_double_score", "result_double_score") \
		and _feature_rewarded_gate(_ad_config != null and _ad_config.feature_rewarded_double_score, "FEATURE_REWARDED_DOUBLE_SCORE")


func _feature_rewarded_gate(local_enabled: bool, feature: String) -> bool:
	if not local_enabled or _ad_config == null or not _ad_config.rewarded_enabled:
		return false
	# Only enforce remote flags when the server explicitly published them.
	if OnlineService.configured() and OnlineService.has_feature("FEATURE_REWARDED_ADS") \
			and not OnlineService.enabled("FEATURE_REWARDED_ADS"):
		return false
	if OnlineService.configured() and OnlineService.has_feature(feature) \
			and not OnlineService.enabled(feature):
		return false
	return true


func note_result_finalized(_game_mode: String) -> void:
	_result_finalized_for_interstitial = true
	if interstitial_ads != null and _live_interstitial_allowed() and forced_ads_allowed():
		interstitial_ads.ensure_loaded(PLACEMENT_GAME_OVER)


func show_game_over_interstitial(game_mode: String, natural: bool) -> bool:
	if interstitial_ads == null or _ranked_session_active or not _live_interstitial_allowed() or not forced_ads_allowed():
		return false
	if not _result_finalized_for_interstitial:
		return false
	if placement_policy != null and not placement_policy.allows_interstitial_mode(game_mode):
		return false
	if ad_provider == null or not ad_provider.is_interstitial_ready(PLACEMENT_GAME_OVER):
		interstitial_ads.ensure_loaded(PLACEMENT_GAME_OVER)
		return false
	var context := AdRequestContext.create(PLACEMENT_GAME_OVER, _active_profile_id(), "", game_mode)
	context.foreground = AppState.foreground
	context.result_presented = true
	context.natural_game_over = natural
	context.consent_permits_ads = consent.ads_may_be_requested()
	context.owns_remove_ads = entitlement_policy != null and entitlement_policy.owns_remove_ads(entitlements, _active_profile_id())
	context.ad_ready = true
	context.fullscreen_active = fullscreen.is_active()
	context.round_active = false
	var request_id: String = interstitial_ads.try_show(context, _utc_day(), Time.get_ticks_msec())
	ad_analytics.record("request" if not request_id.is_empty() else "blocked", "interstitial", PLACEMENT_GAME_OVER,
		game_mode if not request_id.is_empty() else "FREQUENCY_OR_COOLDOWN")
	return not request_id.is_empty()


func game_over_rewarded_ready(placement_id: String) -> bool:
	return _reward_placement_allowed(placement_id) and can_request_ads() and _ad_config.rewarded_enabled and ad_provider != null \
		and ad_provider.is_rewarded_ready(placement_id)


func preload_game_over_rewarded() -> void:
	if ad_provider == null or not can_request_ads() or not _ad_config.rewarded_enabled:
		return
	if feature_rewarded_continue():
		ad_provider.load_rewarded(PLACEMENT_GAME_OVER_CONTINUE)
	if feature_rewarded_double_score():
		ad_provider.load_rewarded(PLACEMENT_GAME_OVER_DOUBLE_SCORE)


func show_game_over_continue_ad(session_id: String, game_mode: String) -> bool:
	return _show_game_over_rewarded(PLACEMENT_GAME_OVER_CONTINUE, RewardedAdService.GAME_OVER_CONTINUE,
		session_id, game_mode)


## Lives this run may still get for an ad. 0 outside the solo continue modes, so Ranked, Duels, Quick Match, AI
## Battle, Daily, Marathon and Zen never see the offer.
func revives_left(game_mode: StringName, used: int) -> int:
	if _ad_config == null or _ranked_session_active or game_mode not in ResultSession.CONTINUE_MODES:
		return 0
	return maxi(0, _ad_config.revives_per_run - used)


func revive_wait_seconds() -> float:
	return float(_ad_config.load_timeout_seconds) if _ad_config != null else 10.0


## The ad never opened: the request is closed as failed, so a late callback cannot grant anything.
func cancel_rewarded() -> void:
	if rewarded_ads != null:
		rewarded_ads.cancel_active()


func show_game_over_double_score_ad(session_id: String, game_mode: String, _raw_score: int) -> bool:
	return _show_game_over_rewarded(PLACEMENT_GAME_OVER_DOUBLE_SCORE, RewardedAdService.GAME_OVER_DOUBLE_SCORE,
		session_id, game_mode)


func _show_game_over_rewarded(placement_id: String, reward_type: String, session_id: String, game_mode: String) -> bool:
	ad_analytics.record("request", "rewarded", placement_id, game_mode)
	if rewarded_ads == null or session_id.is_empty():
		return false
	# Revives and score multipliers exist only for local casual modes, never competitive ones.
	if not StringName(game_mode) in ResultSession.CONTINUE_MODES:
		ad_analytics.record("blocked", "rewarded", placement_id, "COMPETITIVE_MODE")
		return false
	if reward_type == RewardedAdService.GAME_OVER_CONTINUE and not feature_rewarded_continue():
		return false
	if reward_type == RewardedAdService.GAME_OVER_DOUBLE_SCORE and not feature_rewarded_double_score():
		return false
	if not game_over_rewarded_ready(placement_id):
		preload_game_over_rewarded()
		return false
	var context := AdRequestContext.create(placement_id, _active_profile_id(), session_id, game_mode)
	context.foreground = AppState.foreground
	context.consent_permits_ads = consent.ads_may_be_requested()
	context.ad_ready = true
	context.fullscreen_active = fullscreen.is_active()
	context.round_active = false
	var started: bool = not rewarded_ads.request_reward(context, reward_type, 1, _utc_day(), Time.get_ticks_msec()).is_empty()
	if started:
		OnlineService.track_analytics("ad_reward", {"stage":"requested"})
	return started


func _grant_rewarded_transaction(transaction: Dictionary) -> bool:
	var reward_type: String = str(transaction.get("reward_type", ""))
	if reward_type in [RewardedAdService.GAME_OVER_CONTINUE, RewardedAdService.GAME_OVER_DOUBLE_SCORE]:
		# Score / continue grants are applied by ResultSessionService after reward_finished.
		ad_analytics.record("reward_granted", "rewarded", str(transaction.get("placement_id", "")), reward_type)
		return true
	if str(transaction.get("local_profile_id", "")) != "local-profile":
		# Online wallet: the server credits SC from Google's signed SSV callback; never grant locally.
		var request_id: String = str(transaction.get("request_id", ""))
		_mark_ssv_pending.call_deferred(request_id)
		return false
	var granted: bool = CosmeticService.grant_monetization_reward(transaction)
	ad_analytics.record("reward_granted" if granted else "reward_refused", "rewarded",
		str(transaction.get("placement_id", "")), reward_type)
	return granted


func _mark_ssv_pending(request_id: String) -> void:
	if rewarded_ads != null and rewarded_ads.mark_ssv_pending(request_id):
		var row: Dictionary = rewarded_ads.transaction(request_id)
		ad_analytics.record("reward_pending", "rewarded", str(row.get("placement_id", "")), str(row.get("reward_type", "")))
		_poll_ssv_reward(request_id)


## Polls the server for an SSV-pending reward (~20 s). Unfinished ones are retried on resume / sign-in.
func _poll_ssv_reward(request_id: String, attempts: int = 10) -> void:
	if _ssv_polling.has(request_id) or OnlineService.player.is_empty():
		return
	_ssv_polling[request_id] = true
	for attempt: int in attempts:
		if attempt > 0:
			await get_tree().create_timer(2.0).timeout
		var reply: OnlineHttp.Reply = await OnlineService.call_api("/monetization/rewards/" + request_id.uri_encode())
		if not reply.ok() or not reply.data is Dictionary:
			continue
		var status: String = str(reply.data.get("status", "PENDING"))
		if status == "PENDING":
			continue
		var row: Dictionary = rewarded_ads.transaction(request_id) if rewarded_ads != null else {}
		var granted: bool = status == "GRANTED"
		if rewarded_ads != null and rewarded_ads.complete_server_grant(request_id, granted):
			ad_analytics.record("reward_granted" if granted else "reward_refused", "rewarded",
				str(row.get("placement_id", "")), status)
			if granted:
				await _refresh_wallet()
			reward_finished.emit(str(row.get("reward_type", "")), granted)
		break
	_ssv_polling.erase(request_id)


func _poll_ssv_pending() -> void:
	if rewarded_ads == null or OnlineService.player.is_empty():
		return
	for row: Dictionary in rewarded_ads.ssv_pending():
		if str(row.get("local_profile_id", "")) == _active_profile_id():
			_poll_ssv_reward(str(row.get("request_id", "")), 1)


func rewarded_ready() -> bool:
	return game_over_rewarded_ready(PLACEMENT_SHOP_BONUS)


func shop_bonus_remaining() -> int:
	if rewarded_ads == null or not _currency_reward_available("shop_bonus"):
		return 0
	var used: int = rewarded_ads.reward_count_today(RewardedAdService.SHOP_BONUS, _utc_day())
	var limit: int = OnlineService.live_reward_cap("shop_bonus", int(load(REWARD_CONFIG_PATH).get("shop_bonus_daily_limit")))
	var own: int = maxi(0, limit - used)
	return mini(own, currency_rewards_remaining())


## Shop + daily bonus share one daily cap (5); the server enforces the same rule on SSV grants.
func currency_rewards_remaining() -> int:
	if rewarded_ads == null:
		return 0
	var limit: Variant = load(REWARD_CONFIG_PATH).get("currency_reward_daily_limit")
	return maxi(0, (int(limit) if limit != null else 5) - rewarded_ads.currency_rewards_today(_utc_day()))


func daily_bonus_available() -> bool:
	return rewarded_ads != null and _currency_reward_available("daily_bonus") and currency_rewards_remaining() > 0 \
		and rewarded_ads.reward_count_today(RewardedAdService.DAILY_BONUS, _utc_day()) < OnlineService.live_reward_cap("daily_bonus", 1)


func show_shop_bonus_ad() -> bool:
	return _show_currency_reward(PLACEMENT_SHOP_BONUS, RewardedAdService.SHOP_BONUS,
		int(load(REWARD_CONFIG_PATH).get("shop_bonus_sc")))


func show_daily_bonus_ad() -> bool:
	if not daily_bonus_available():
		ad_analytics.record("blocked", "rewarded", PLACEMENT_DAILY_BONUS, "DAILY_LIMIT")
		return false
	return _show_currency_reward(PLACEMENT_DAILY_BONUS, RewardedAdService.DAILY_BONUS,
		int(load(REWARD_CONFIG_PATH).get("daily_bonus_sc")))


## "ready", "loading" or "unavailable" for a rewarded placement (drives the localized button states).
func rewarded_state(placement_id: String) -> String:
	if ad_provider == null or not can_request_ads() or not _ad_config.rewarded_enabled or not _reward_placement_allowed(placement_id):
		return "unavailable"
	if ad_provider.is_rewarded_ready(placement_id):
		return "ready"
	return "loading" if ad_provider.is_initialized() else "unavailable"


func retry_rewarded(placement_id: String) -> void:
	if ad_provider != null and can_request_ads() and _reward_placement_allowed(placement_id):
		ad_analytics.record("request", "rewarded", placement_id, "RETRY")
		ad_provider.resume()


func _show_currency_reward(placement_id: String, reward_type: String, amount: int) -> bool:
	if not _reward_placement_allowed(placement_id):
		return false
	ad_analytics.record("request", "rewarded", placement_id)
	if rewarded_ads == null or not can_request_ads() or not _ad_config.rewarded_enabled \
			or not ad_provider.is_rewarded_ready(placement_id):
		ad_analytics.record("blocked", "rewarded", placement_id, "NOT_READY")
		if ad_provider != null and can_request_ads():
			ad_provider.load_rewarded(placement_id)
		return false
	var online: bool = not OnlineService.player.is_empty()
	if online and not ad_provider.supports_ssv():
		# Without SSV the server cannot verify the reward, so an online wallet would never be credited.
		ad_analytics.record("blocked", "rewarded", placement_id, "SSV_UNSUPPORTED")
		return false
	var context := AdRequestContext.create(placement_id, _active_profile_id())
	context.foreground = AppState.foreground
	context.consent_permits_ads = consent.ads_may_be_requested()
	context.ad_ready = true
	context.fullscreen_active = fullscreen.is_active()
	if online:
		ad_provider.prepare_ssv(context.request_id, _active_profile_id(), "v1|%s|%s" % [reward_type, context.request_id])
	var started: bool = not rewarded_ads.request_reward(context, reward_type, amount, _utc_day(),
		Time.get_ticks_msec()).is_empty()
	if not started:
		ad_analytics.record("blocked", "rewarded", placement_id, "LIMIT_OR_COOLDOWN")
	else:
		OnlineService.track_analytics("ad_reward", {"stage":"requested"})
	return started


func _track_reward_result(event: String, params: Dictionary) -> void:
	if event in ["reward_granted","reward_refused","show_failed"] and params.get("format") == "rewarded" and can_request_ads():
		OnlineService.track_analytics("ad_reward", {"stage":"result_shown"})


func _on_presentation_started(kind: String, _request_id: String) -> void:
	if kind != "interstitial" and kind != "rewarded":
		return
	_music_before_fullscreen = AudioService.current_music_state()
	AudioService.set_music_state(&"")


func _on_presentation_finished(kind: String, request_id: String) -> void:
	if kind in ["interstitial", "rewarded"]:
		AudioService.set_music_state(_music_before_fullscreen if not _music_before_fullscreen.is_empty() else &"menu")
		_music_before_fullscreen = &""
	if kind == "interstitial" and interstitial_ads != null:
		interstitial_ads.ensure_loaded(PLACEMENT_GAME_OVER)
	if kind != "rewarded" or rewarded_ads == null:
		return
	var transaction: Dictionary = rewarded_ads.transaction(request_id)
	if transaction.get("state") == "REWARD_PENDING" and transaction.get("local_profile_id") != "local-profile":
		reward_pending.emit(str(transaction.get("reward_type", "")))
		return
	reward_finished.emit(str(transaction.get("reward_type", "")), transaction.get("grant_status") == "GRANTED")


func _on_purchase_state_changed(_request_id: String, status: String) -> void:
	if status == "CANCELLED":
		OnlineService.track_analytics("purchase", {"stage":"result_shown"})
	match status:
		"PENDING":
			_set_flow(Flow.PENDING, _active_product_id)
		"CANCELLED":
			_set_flow(Flow.READY, "")
		"FAILED", "REJECTED":
			_set_flow(Flow.FAILED, _active_product_id)
			_set_flow(Flow.READY, "")
		"VERIFIED":
			_on_entitlements_changed()


func _on_catalog_changed(products: Array = []) -> void:
	# An empty answer clears stale prices too; the provider keeps retrying and reports NO_PRODUCTS.
	store_products.clear()
	for row: Variant in products:
		if row is PurchaseResult and not row.product_id.is_empty():
			store_products[row.product_id] = row
	_on_store_readiness_changed()


## Recomputes the idle flow state from the provider; never interrupts a purchase in progress.
func _on_store_readiness_changed() -> void:
	if purchase_provider == null:
		return
	if flow_state in [Flow.DISABLED, Flow.CONNECTING, Flow.LOADING_PRODUCTS, Flow.READY, Flow.FAILED, Flow.COMPLETED]:
		if not purchase_provider.supports_store():
			_set_flow(Flow.DISABLED)
		elif not purchase_provider.is_store_ready():
			_set_flow(Flow.CONNECTING)
		elif not purchase_provider.are_products_ready():
			_set_flow(Flow.LOADING_PRODUCTS)
		else:
			_set_flow(Flow.READY)
	_refresh_purchase_readiness()


func _refresh_purchase_readiness() -> void:
	purchases_enabled = purchase_provider != null and purchase_provider.supports_store() \
		and purchase_provider.is_store_ready() and purchase_provider.are_products_ready() \
		and not OnlineService.player.is_empty()
	if purchases_enabled and flow_state in [Flow.CONNECTING, Flow.LOADING_PRODUCTS, Flow.DISABLED]:
		_set_flow(Flow.READY)
	elif purchase_provider != null and not purchase_provider.supports_store():
		_set_flow(Flow.DISABLED)
	var reason: String = purchase_unavailable_reason() if purchase_provider != null else "NO_STORE"
	if reason != _last_iap_reason:
		_log_iap("readiness: enabled=%s store=%s products=%d auth=%s reason=%s" % [purchases_enabled,
			purchase_provider != null and purchase_provider.is_store_ready(), store_products.size(),
			not OnlineService.player.is_empty(), reason if not reason.is_empty() else "READY"])
		_last_iap_reason = reason
	availability_changed.emit()


func _log_iap(message: String) -> void:
	print("[IAP] ", message)


func _set_flow(state: Flow, product_id: String = "") -> void:
	if state != flow_state and state in [Flow.COMPLETED, Flow.FAILED]:
		OnlineService.track_analytics("purchase", {"stage":"result_shown"})
	flow_state = state
	if not product_id.is_empty():
		_active_product_id = product_id
	purchase_flow_changed.emit(_flow_name(state), _active_product_id)


func flow_name() -> String:
	return _flow_name(flow_state)


func _flow_name(state: Flow) -> String:
	match state:
		Flow.CONNECTING: return "CONNECTING"
		Flow.LOADING_PRODUCTS: return "LOADING_PRODUCTS"
		Flow.READY: return "READY"
		Flow.PURCHASING: return "PURCHASING"
		Flow.PENDING: return "PENDING"
		Flow.VERIFYING: return "VERIFYING"
		Flow.GRANT_PENDING: return "GRANT_PENDING"
		Flow.COMPLETED: return "COMPLETED"
		Flow.FAILED: return "FAILED"
	return "DISABLED"


func _on_entitlements_changed() -> void:
	if banner_ads != null:
		banner_ads.on_entitlements_changed()
	availability_changed.emit()


func _utc_day() -> String:
	return Time.get_date_string_from_system(true)


func _on_foreground_changed(active: bool) -> void:
	if banner_ads != null:
		banner_ads.on_foreground(active)
	if active:
		_refresh_wallet.call_deferred()
		_recover_pending()
		if purchase_provider != null and not product_purchase_available():
			purchase_provider.refresh()
		if ad_provider != null and can_request_ads():
			ad_provider.resume()
		_poll_ssv_pending()
	if active or ad_provider != null and ad_provider.is_presenting():
		return
	if rewarded_ads != null:
		rewarded_ads.cancel_active()
	if interstitial_ads != null:
		interstitial_ads.cancel()


func _queue_pending(transaction: PurchaseTransaction, mzg_tx: String = "") -> void:
	if transaction == null or transaction.purchase_token.is_empty():
		return
	for row: Dictionary in _pending_verifications:
		if row.get("purchase_token") == transaction.purchase_token:
			return
	_pending_verifications.append({
		"product_id": transaction.product_id,
		"platform": transaction.platform,
		"purchase_token": transaction.purchase_token,
		"transaction_id": mzg_tx if not mzg_tx.is_empty() else transaction.transaction_id,
		"request_id": transaction.request_id,
	})
	_persist_pending()
	_retry_pending_soon()


## A grant that is still pending keeps being retried for a few minutes, so the balance updates on its own
## without waiting for the app to come back to the foreground.
func _retry_pending_soon() -> void:
	if _pending_retry_running or not is_inside_tree():
		return
	_pending_retry_running = true
	for _attempt in range(12):
		await get_tree().create_timer(15.0).timeout
		if _pending_verifications.is_empty():
			break
		if AppState.foreground:
			await _recover_pending()
	_pending_retry_running = false


func _remove_pending(purchase_token: String) -> void:
	_pending_verifications = _pending_verifications.filter(func(row: Dictionary) -> bool:
		return row.get("purchase_token") != purchase_token)
	_persist_pending()


func _persist_pending() -> void:
	var payload: Dictionary = SaveService.store.monetization_payload()
	# Never persist raw tokens longer than needed for recovery; keep hashed-length tokens only in memory path.
	# shortcut: tokens are required to finish verify after kill; clear once granted.
	payload["pending_verifications"] = _pending_verifications.duplicate(true)
	CosmeticService.persist_monetization_section(payload)


func _load_pending_verifications(saved: Dictionary) -> void:
	var rows: Variant = saved.get("pending_verifications", [])
	if rows is Array:
		for row: Variant in rows:
			if row is Dictionary and row.get("purchase_token") is String:
				_pending_verifications.append(row.duplicate(true))


func _recover_pending() -> void:
	if _pending_verifications.is_empty() or OnlineService.player.is_empty():
		return
	for row: Dictionary in _pending_verifications.duplicate():
		var transaction := PurchaseTransaction.new()
		transaction.product_id = str(row.get("product_id", ""))
		transaction.platform = str(row.get("platform", "android"))
		transaction.purchase_token = str(row.get("purchase_token", ""))
		transaction.transaction_id = str(row.get("transaction_id", ""))
		transaction.request_id = str(row.get("request_id", "recover_%d" % Time.get_ticks_usec()))
		transaction.local_profile_id = _active_profile_id()
		transaction.state = "PENDING"
		transaction.verification_status = "PENDING"
		await _verify_purchase(transaction)
