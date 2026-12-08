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
	cosmetics.reconcile_server_wallet(initial + 125, "wallet-sync:fixture:3")
	_check(cosmetics.wallet_balance() == initial + 125, "a verified wallet increase reaches the local counter")
	cosmetics.reconcile_server_wallet(initial + 150, "wallet-sync:fixture:3")
	_check(cosmetics.wallet_balance() == initial + 125, "a previously imported wallet revision cannot credit again")
	print("OS-12 monetization service: 10 checks, %d failures" % _failures)
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)
