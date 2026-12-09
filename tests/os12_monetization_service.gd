extends SceneTree

var _failures: int


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var monetization: Node = root.get_node("MonetizationService")
	_check(monetization != null, "monetization autoload starts with the app")
	_check(monetization.ad_provider is DisabledAdProvider, "ads are disabled without an audited native provider")
	_check(monetization.purchase_provider is DisabledPurchaseProvider, "store purchases are disabled without native verification")
	_check(not monetization.can_request_ads(), "ads fail closed until consent and build configuration are ready")
	_check(not monetization.product_purchase_available(), "purchase UI cannot claim store availability without a provider")
	var reply := OnlineHttp.Reply.new()
	reply.status = 200
	reply.code = ""
	reply.data = JSON.parse_string('{"currency_code":"SC","balance":125,"revision":3}')
	_check(monetization.call("_sc_balance", reply) == 125, "an HTTP JSON wallet balance accepts whole numbers")
	reply.data = {"currency_code": "SC", "balance": 1.5}
	_check(monetization.call("_sc_balance", reply) == -1, "fractional currency is rejected")
	reply.data = {"currency_code": "SC", "balance": -1}
	_check(monetization.call("_sc_balance", reply) == -1, "negative currency is rejected")
	reply.data = {"currency_code": "OTHER", "balance": 125}
	_check(monetization.call("_sc_balance", reply) == -1, "other currencies are rejected")
	var cosmetics: Node = root.get_node("CosmeticService")
	var initial: int = cosmetics.wallet_balance()
	# A fresh revision per run: the desktop test profile persists between runs.
	var revision: String = "wallet-sync:fixture:%d" % Time.get_ticks_usec()
	cosmetics.reconcile_server_wallet(initial + 125, revision)
	_check(cosmetics.wallet_balance() == initial + 125, "a verified wallet increase reaches the local counter")
	cosmetics.reconcile_server_wallet(initial + 150, revision)
	_check(cosmetics.wallet_balance() == initial + 125, "a previously imported wallet revision cannot credit again")
	var before_spend: int = cosmetics.wallet_balance()
	var spend_id: String = "fixture-purchase-%d" % Time.get_ticks_usec()
	_check(cosmetics.apply_server_spend(spend_id, 40, "theme_cyberpunk"), "a server-confirmed purchase spends local SC")
	_check(cosmetics.wallet_balance() == before_spend - 40, "the shown SC drops by the server price")
	_check(not cosmetics.apply_server_spend(spend_id, 40, "theme_cyberpunk"), "a replayed purchase id cannot charge twice")
	_check(cosmetics.wallet_balance() == before_spend - 40, "a replayed purchase leaves SC unchanged")
	cosmetics.reconcile_server_wallet(cosmetics.wallet_balance() + 1000, "wallet-sync:fixture-shop:%d" % Time.get_ticks_usec())
	var sc_before_buy: int = cosmetics.wallet_balance()
	var offer: String = "theme_galaxy" if not cosmetics.inventory.owns("theme_galaxy", cosmetics.catalog) else "theme_cyberpunk"
	var bought: Dictionary = await cosmetics.purchase(offer)
	if bought.get("status") == EconomyService.RESULT_SUCCESS:
		_check(cosmetics.wallet_balance() == sc_before_buy - int(bought.get("price_sc", 0)), "a local purchase deducts its SC price")
		_check(cosmetics.inventory.owns(offer, cosmetics.catalog), "a purchased item is owned")
		_check(cosmetics.equip(offer), "a purchased item can be equipped")
	else:
		_check(bought.get("status") == EconomyService.RESULT_ALREADY_OWNED or cosmetics.inventory.owns(offer, cosmetics.catalog),
			"a purchase either succeeds or the item is already owned: %s" % str(bought.get("status")))
		_check(cosmetics.equip(offer), "an owned item can be equipped")
	print("OS-12 monetization service: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)
