extends RefCounted

## IAP availability regression: a fake OneSecondMonetization bridge drives AndroidPurchaseProvider through
## connect → product query → empty answer → retry → priced answer → disconnect, and MonetizationService
## turns each state into a precise reason, a localized message and a retry offer. Before the fix the catalog
## ids never reached the provider (query_catalog ran before billing connected), so no product query ran.

const MS = preload("res://services/monetization/monetization_service.gd")
const CATALOG_PATH: String = "res://data/monetization/product_catalog.tres"
const BACKEND_REGISTRY: String = "res://backend/src/monetization/product-registry.ts"
const KEYS: Array[String] = ["IAP_RETRY", "IAP_ERR_NO_STORE", "IAP_ERR_SIGNED_OUT", "IAP_ERR_BILLING_UNAVAILABLE",
	"IAP_ERR_NO_PRODUCTS", "IAP_ERR_CONFIG", "IAP_ERR_NETWORK"]


class FakeBridge extends Object:
	signal billing_connected
	signal billing_disconnected
	signal billing_error(code: String, message: String)
	signal products_loaded(payload: String)
	signal product_query_failed(code: String)
	signal purchase_started(request_id: String, product_id: String)
	signal purchase_pending(payload: String)
	signal purchase_cancelled(request_id: String, product_id: String, code: String)
	signal purchase_failed(request_id: String, product_id: String, code: String, message: String)
	signal purchase_received(payload: String)
	signal restore_completed(payload: String)

	var connected: bool = false
	var connects: int = 0
	var queries: Array[String] = []
	var purchases: Array[String] = []

	func supportsStore() -> bool:
		return true

	func isBillingConnected() -> bool:
		return connected

	func startBillingConnection() -> void:
		connects += 1

	func queryStoreProducts(csv: String) -> void:
		queries.append(csv)

	func purchaseProduct(product_id: String, _request_id: String) -> void:
		purchases.append(product_id)

	func restoreStorePurchases() -> void:
		pass

	func queryOwnedStorePurchases() -> void:
		pass

	func finishVerifiedStoreTransaction(_transaction_id: String) -> void:
		pass


var _check: Callable
var _runner: Node


func run(runner: Node, check: Callable, _directory: String) -> void:
	_runner = runner
	_check = check
	_catalog_matches_backend()
	_translations()
	await _provider_lifecycle()
	await _service_reasons()


func _frames(count: int = 2) -> void:
	for _i: int in count:
		await _runner.get_tree().process_frame


func _catalog_matches_backend() -> void:
	var catalog := load(CATALOG_PATH) as MonetizationProductCatalog
	var registry: String = FileAccess.get_file_as_string(BACKEND_REGISTRY)
	var missing: Array[String] = []
	for product_id: String in catalog.product_ids:
		if catalog.get_product(product_id) == null or (not registry.is_empty() and not registry.contains(product_id + ":")):
			missing.append(product_id)
	_check.call(catalog.product_ids.size() == 8 and missing.is_empty(),
		"IAP catalog ids are defined and match the server product registry (%s)" % ", ".join(missing))


func _translations() -> void:
	var missing: Array[String] = []
	for locale: String in ["en", "tr"]:
		TranslationServer.set_locale(locale)
		for key: String in KEYS:
			if TranslationServer.translate(key) == key:
				missing.append("%s:%s" % [locale, key])
	TranslationServer.set_locale("en")
	_check.call(missing.is_empty(), "IAP error and retry messages exist in EN and TR (%s)" % ", ".join(missing))


func _provider_lifecycle() -> void:
	var bridge := FakeBridge.new()
	var provider := AndroidPurchaseProvider.new(bridge)
	var catalog := load(CATALOG_PATH) as MonetizationProductCatalog
	var service := PurchaseService.new(provider, catalog, EntitlementService.new({}, Callable()), func(_t: PurchaseTransaction) -> void: pass)
	var readiness: Array[int] = [0]
	provider.readiness_changed.connect(func() -> void: readiness[0] += 1)
	# Same order as MonetizationService._ready: catalog handed over, then billing starts.
	service.query_catalog()
	provider.initialize()
	_check.call(bridge.connects == 1 and bridge.queries.is_empty(),
		"billing connection starts once and no product query runs before it connects")
	bridge.connected = true
	bridge.billing_connected.emit()
	await _frames()
	_check.call(provider.is_store_ready() and bridge.queries.size() == 1 \
		and bridge.queries[0].split(",").size() == catalog.product_ids.size(),
		"billing connect queries every catalog product (regression: ids were dropped before connect)")
	_check.call(readiness[0] >= 1, "billing connect emits readiness_changed")
	bridge.products_loaded.emit("[]")
	await _frames()
	_check.call(not provider.are_products_ready() and provider.last_error == "NO_PRODUCTS",
		"an empty product answer is reported as NO_PRODUCTS, not a silent dead end")
	await _runner.get_tree().create_timer(1.3).timeout
	await _frames()
	_check.call(bridge.queries.size() == 2, "an empty product answer is retried automatically")
	bridge.products_loaded.emit(JSON.stringify([
		{"product_id": "onesecond_coins_500", "status": "AVAILABLE", "localized_price": "₺49,99",
			"currency_code": "TRY", "price_amount_micros": 49990000},
		{"product_id": "onesecond_remove_ads", "status": "UNAVAILABLE", "localized_price": ""},
	]))
	await _frames()
	_check.call(provider.are_products_ready() and provider.is_available() and provider.last_error.is_empty(),
		"a priced Google Play product makes the store available")
	bridge.connected = false
	bridge.billing_disconnected.emit()
	await _frames()
	_check.call(not provider.is_store_ready() and not provider.are_products_ready() \
		and provider.last_error == "BILLING_DISCONNECTED", "a disconnect clears readiness")
	bridge.billing_error.emit("BILLING_UNAVAILABLE", "test")
	await _frames()
	var before: int = bridge.connects
	await _runner.get_tree().create_timer(1.3).timeout
	await _frames()
	_check.call(provider.last_error == "BILLING_UNAVAILABLE" and bridge.connects == before + 1,
		"a failed billing setup keeps its exact code and reconnects with backoff")
	before = bridge.connects
	provider.refresh()
	_check.call(bridge.connects == before + 1, "refresh (resume / manual retry) reconnects billing")
	bridge.connected = true
	bridge.billing_connected.emit()
	await _frames()
	_check.call(provider.is_store_ready() and bridge.queries.size() == 3, "a reconnect re-queries the products")
	service.dispose()
	provider.dispose()
	bridge.free()


func _service_reasons() -> void:
	var monetization: Node = MonetizationService
	var saved_provider: PurchaseProvider = monetization.purchase_provider
	var saved_flow: int = monetization.flow_state
	var saved_player: Dictionary = OnlineService.player.duplicate()
	_check.call(monetization.purchase_unavailable_reason() == "NO_STORE" \
		and monetization.store_status_key() == "IAP_ERR_NO_STORE" and not monetization.store_retryable(),
		"desktop/no singleton reports NO_STORE without a retry offer")
	var bridge := FakeBridge.new()
	var provider := AndroidPurchaseProvider.new(bridge)
	provider.initialize()
	monetization.purchase_provider = provider
	monetization.flow_state = MS.Flow.CONNECTING
	OnlineService.player = {}
	monetization._on_store_readiness_changed()
	_check.call(monetization.purchase_unavailable_reason() == "CONNECTING" \
		and monetization.store_status_key() == "MONETIZATION_LOADING_PRODUCTS" and not monetization.store_retryable(),
		"connecting shows the loading message")
	bridge.billing_error.emit("BILLING_UNAVAILABLE", "")
	await _frames()
	monetization._on_store_readiness_changed()
	_check.call(monetization.purchase_unavailable_reason() == "BILLING_UNAVAILABLE" \
		and monetization.store_status_key() == "IAP_ERR_BILLING_UNAVAILABLE" and monetization.store_retryable(),
		"billing unavailable gets its own message and a retry offer")
	provider.store_ready = true
	provider.last_error = ""
	monetization._on_store_readiness_changed()
	_check.call(monetization.flow_name() == "LOADING_PRODUCTS", "connected without products is LOADING_PRODUCTS")
	provider.products_ready = true
	monetization._on_store_readiness_changed()
	_check.call(monetization.flow_name() == "READY" and monetization.purchase_unavailable_reason() == "SIGNED_OUT" \
		and monetization.store_status_key() == "IAP_ERR_SIGNED_OUT" and not monetization.purchases_enabled,
		"store ready but signed out asks to sign in (purchases stay disabled)")
	OnlineService.player = {"id": "iap-test-player"}
	monetization._refresh_purchase_readiness()
	_check.call(monetization.purchases_enabled and monetization.product_purchase_available() \
		and monetization.purchase_unavailable_reason().is_empty() and monetization.store_status_key().is_empty(),
		"username auth with a player id makes purchases available")
	monetization.flow_state = MS.Flow.PURCHASING
	provider.products_ready = false
	monetization._on_store_readiness_changed()
	_check.call(monetization.flow_name() == "PURCHASING", "a readiness change never interrupts a purchase in progress")
	OnlineService.player = saved_player
	monetization.purchase_provider = saved_provider
	monetization.flow_state = saved_flow
	monetization._refresh_purchase_readiness()
	provider.dispose()
	bridge.free()
