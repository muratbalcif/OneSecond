extends Node

signal availability_changed

const AD_CONFIG_PATH: String = "res://data/monetization/ad_config.tres"
const REWARD_CONFIG_PATH: String = "res://data/monetization/reward_config.tres"

var ad_provider: AdProvider
var purchase_provider: PurchaseProvider
var consent: ConsentService
var frequency: AdFrequencyPolicy
var rewarded_ads: RewardedAdService
var interstitial_ads: AdService
var fullscreen: FullscreenCoordinator
var purchases: PurchaseService
var entitlements: EntitlementService
var ads_enabled: bool
var purchases_enabled: bool
var _ad_config: AdConfig


func _ready() -> void:
	_ad_config = load(AD_CONFIG_PATH) as AdConfig
	if _ad_config == null:
		_ad_config = AdConfig.new()
	ad_provider = DisabledAdProvider.new()
	ad_provider.initialize(_ad_config)
	purchase_provider = DisabledPurchaseProvider.new()
	purchase_provider.initialize()
	consent = ConsentService.new()
	consent.set_audience_classification("unknown", false, false)
	var saved: Dictionary = SaveService.store.monetization_payload()
	var raw_frequency: Variant = saved.get("ad_frequency", {})
	frequency = AdFrequencyPolicy.new(_ad_config, raw_frequency if raw_frequency is Dictionary else {})
	fullscreen = FullscreenCoordinator.new()
	interstitial_ads = AdService.new(ad_provider, frequency, _ad_config, fullscreen, CosmeticService.persist_ad_frequency)
	var raw_transactions: Variant = saved.get("reward_transactions", {})
	var reward_store := RewardTransactionStore.new(raw_transactions if raw_transactions is Dictionary else {}, CosmeticService.persist_reward_transactions)
	rewarded_ads = RewardedAdService.new(ad_provider, frequency, reward_store,
		CosmeticService.grant_monetization_reward, load(REWARD_CONFIG_PATH) as Resource,
		CosmeticService.persist_ad_frequency, fullscreen, _reward_request_allowed)
	rewarded_ads.recover_pending()
	var raw_entitlements: Variant = saved.get("purchase_entitlements", {})
	entitlements = EntitlementService.new(raw_entitlements if raw_entitlements is Dictionary else {}, CosmeticService.persist_purchase_entitlements)
	purchases = PurchaseService.new(purchase_provider, load("res://data/monetization/product_catalog.tres") as MonetizationProductCatalog,
		entitlements, _verify_purchase, _refresh_verified_entitlements)
	_update_active_profile()
	OnlineService.changed.connect(_update_active_profile)
	ads_enabled = false
	purchases_enabled = false
	consent.changed.connect(_on_consent_changed)
	AppState.foreground_changed.connect(_on_foreground_changed)


func _exit_tree() -> void:
	if rewarded_ads != null:
		rewarded_ads.dispose()
	if interstitial_ads != null:
		interstitial_ads.dispose()
	if purchases != null:
		purchases.dispose()
	if ad_provider != null:
		ad_provider.dispose()
	if purchase_provider != null:
		purchase_provider.dispose()
	rewarded_ads = null
	interstitial_ads = null
	fullscreen = null
	purchases = null
	entitlements = null
	frequency = null
	consent = null
	ad_provider = null
	purchase_provider = null
	_ad_config = null


func can_request_ads() -> bool:
	return ads_enabled and _ad_config != null and _ad_config.ads_enabled \
		and consent != null and consent.ads_may_be_requested()


func _reward_request_allowed(context: AdRequestContext) -> bool:
	return context != null and can_request_ads() and _ad_config.rewarded_enabled \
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
	return purchases_enabled and purchase_provider != null and purchase_provider.is_available()


func forced_ads_allowed() -> bool:
	var profile_id: Variant = OnlineService.player.get("id")
	return can_request_ads() and not entitlements.has_entitlement("entitlement_remove_ads", str(profile_id) if profile_id is String else "")


func _verify_purchase(transaction: PurchaseTransaction) -> void:
	if transaction == null or OnlineService.player.is_empty():
		return
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/monetization/purchases/verify", HTTPClient.METHOD_POST,
		transaction.export_verification_data())
	if not reply.ok() or not reply.data is Dictionary or reply.data.get("status") != "VERIFIED":
		return
	transaction.state = "VERIFIED"
	transaction.verification_status = "VERIFIED"
	var result := PurchaseResult.new()
	result.request_id = transaction.request_id
	result.transaction_id = transaction.transaction_id
	result.product_id = transaction.product_id
	result.status = "VERIFIED"
	result.verification_status = "VERIFIED"
	purchases.handle_verified(result, transaction)


func _refresh_verified_entitlements() -> void:
	if OnlineService.player.is_empty() or not OnlineService.enabled("FEATURE_PURCHASE_VERIFICATION"):
		return
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/monetization/entitlements")
	if reply.ok() and reply.data is Dictionary and reply.data.get("entitlements") is Array:
		entitlements.apply_server_snapshot(reply.data, str(OnlineService.player.get("id", "")))


func _update_active_profile() -> void:
	if purchases == null:
		return
	var id: Variant = OnlineService.player.get("id")
	purchases.set_current_profile(str(id) if id is String else "")
	if rewarded_ads != null:
		rewarded_ads.set_current_profile("" if not OnlineService.player.is_empty() else "local-profile")


func _on_consent_changed() -> void:
	availability_changed.emit()


func _on_foreground_changed(active: bool) -> void:
	if active:
		return
	if rewarded_ads != null:
		rewarded_ads.cancel_active()
	if interstitial_ads != null:
		interstitial_ads.cancel()
