extends SceneTree

var _checks: int
var _failures: int


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var mock_script: Script = load("res://services/monetization/mock_ad_provider.gd")
	var disabled_script: Script = load("res://services/monetization/disabled_ad_provider.gd")
	_check(mock_script != null, "mock ad provider is available")
	_check(disabled_script != null, "disabled ad provider is available")
	if mock_script != null:
		var provider: Object = mock_script.new()
		_check(provider.has_method("initialize"), "provider exposes initialize")
		_check(provider.has_method("load_rewarded"), "provider exposes rewarded loading")
		_check(provider.has_method("show_rewarded"), "provider exposes rewarded show")
		_check(provider.has_method("load_interstitial"), "provider exposes interstitial loading")
		_check(provider.has_method("show_interstitial"), "provider exposes interstitial show")
		_check(provider.has_method("hide_banner"), "provider exposes banner lifecycle")
		_check(provider.has_method("set_privacy_configuration"), "provider exposes privacy configuration")
		_check(provider.has_method("dispose"), "provider exposes disposal")
	if disabled_script != null:
		var disabled: Object = disabled_script.new()
		_check(not disabled.is_initialized(), "disabled provider never reports initialized")
		_check(not disabled.is_rewarded_ready("rewarded_daily_bonus"), "disabled provider never reports a ready ad")
	print("OS-12 ad provider: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)
