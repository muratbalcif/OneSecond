extends SceneTree

var _checks: int
var _failures: int


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var consent_script: Script = load("res://services/monetization/consent_service.gd")
	var fullscreen_script: Script = load("res://services/monetization/fullscreen_coordinator.gd")
	_check(consent_script != null, "consent service is available")
	_check(fullscreen_script != null, "fullscreen presentation coordinator is available")
	if consent_script != null:
		var consent: Object = consent_script.new()
		_check(not consent.ads_may_be_requested(), "unknown consent blocks ad requests")
		consent.set_audience_classification("adult", true, true)
		_check(not consent.ads_may_be_requested(), "unrefreshed consent blocks ad requests")
		consent.apply_refresh("OBTAINED", true, true)
		_check(consent.ads_may_be_requested(), "refreshed consent and audience config permit ads")
		consent.set_att_authorization("DENIED")
		_check(consent.ads_may_be_requested(), "ATT denial stays separate from consent and permits non-tracking ads")
		consent.apply_refresh("UNAVAILABLE", false, false)
		_check(not consent.ads_may_be_requested(), "consent refresh failure disables ads")
		consent.set_audience_classification("unknown", false, false)
		consent.apply_refresh("NOT_REQUIRED", true, false)
		_check(not consent.ads_may_be_requested(), "unknown audience classification disables ads")
		consent.set_audience_classification("child", true, false)
		consent.apply_refresh("NOT_REQUIRED", true, false)
		_check(not consent.ads_may_be_requested(), "child audience stays disabled without configured protections")
	if fullscreen_script != null:
		var fullscreen: Object = fullscreen_script.new()
		_check(fullscreen.begin("rewarded", "request-a", true, true, false, false), "eligible fullscreen request begins")
		_check(not fullscreen.begin("interstitial", "request-b", true, true, false, false), "concurrent fullscreen request is denied")
		_check(not fullscreen.finish("request-b"), "stale fullscreen completion is ignored")
		_check(fullscreen.finish("request-a"), "matching fullscreen completion releases coordinator")
		_check(not fullscreen.begin("interstitial", "request-c", false, true, false, false), "background app cannot present fullscreen")
		_check(not fullscreen.begin("purchase", "request-d", true, true, true, false), "purchase and ad presentation cannot overlap")
	print("OS-12 consent: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)
