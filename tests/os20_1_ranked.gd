extends SceneTree

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check(RankedCatalog.VERSION == 2, "ranked catalog version is 2")
	_check(RankedCatalog.GAMES.size() == 10, "ranked catalog has ten games")
	_check(RankedCatalog.SESSION_DURATION_MS == 3000, "session envelope is 3000ms")
	_check(RankedCatalog.ABANDON_PENALTY_RP == 15, "abandon penalty is 15 RP")
	_check(RankedCatalog.COMPATIBILITY.size() == RankedCatalog.GAMES.size(), "every catalog game has a Classic scene entry")
	_check(ResourceLoader.exists("res://core/online/ranked_catalog.gd"), "ranked catalog script exists")

	var seed := "0123456789abcdef0123456789abcdef"
	var order: Array[String] = RankedCatalog.round_order(seed)
	_check(order.size() == 10, "round order covers ten slots")
	_check(_unique_count(order) == 10, "round order uses distinct games")
	for round_id: int in range(1, 11):
		var challenge: Dictionary = RankedCatalog.challenge(seed, round_id)
		_check(str(challenge.get("microgame_id", "")) == order[round_id - 1], "challenge matches order %d" % round_id)
		_check(str(challenge.get("challenge_digest", "")).length() == 64, "challenge digest length %d" % round_id)
		_check(int(challenge.get("duration_ms", 0)) <= RankedCatalog.SESSION_DURATION_MS, "duration within envelope %d" % round_id)
		var again: Dictionary = RankedCatalog.challenge(seed, round_id)
		_check(str(again.get("challenge_digest", "")) == str(challenge.get("challenge_digest", "")),
			"challenge is deterministic %d" % round_id)

	var locale: String = TranslationServer.get_locale()
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		_check(tr("OS20_LEAVE_MATCH") != "OS20_LEAVE_MATCH", "%s leave match" % language)
		_check(tr("OS20_MATCH_ABANDONED") != "OS20_MATCH_ABANDONED", "%s abandoned" % language)
		_check(tr("CHOOSE_TEXT_COLOR") != "CHOOSE_TEXT_COLOR", "%s color conflict prompt" % language)
	TranslationServer.set_locale(locale)

	print("OS-20.1 ranked: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _unique_count(values: Array[String]) -> int:
	var seen: Dictionary = {}
	for value: String in values:
		seen[value] = true
	return seen.size()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: %s" % label)
	else:
		print("PASS: %s" % label)
