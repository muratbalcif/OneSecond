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
	print("OS-12 monetization service: 4 checks, %d failures" % _failures)
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)
