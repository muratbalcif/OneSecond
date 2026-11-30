extends SceneTree

var _checks: int
var _failures: int


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var mock_script: Script = load("res://services/monetization/mock_purchase_provider.gd")
	var disabled_script: Script = load("res://services/monetization/disabled_purchase_provider.gd")
	_check(mock_script != null, "mock purchase provider is available")
	_check(disabled_script != null, "disabled purchase provider is available")
	if mock_script != null:
		var provider: Object = mock_script.new()
		_check(provider.has_method("initialize"), "provider exposes initialization")
		_check(provider.has_method("query_products"), "provider exposes store product query")
		_check(provider.has_method("purchase"), "provider exposes purchase")
		_check(provider.has_method("restore_purchases"), "provider exposes restore")
		_check(provider.has_method("query_owned_purchases"), "provider exposes owned purchase query")
		_check(provider.has_method("finish_verified_transaction"), "provider finishes only after verification")
	if disabled_script != null:
		var disabled: Object = disabled_script.new()
		_check(not disabled.is_available(), "disabled store provider is unavailable")
		_check(disabled.query_products(PackedStringArray()).is_empty(), "disabled provider does not invent localized prices")
	print("OS-12 purchase provider: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)
