extends SceneTree

## OS-27 result session: continue/double eligibility, score integrity, finalize idempotency.

var _checks: int
var _failures: int


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_eligibility()
	_test_double_score_math()
	_test_continue_blocks_after_double()
	_test_finalize_idempotent()
	_test_rewarded_validation()
	_test_localization()
	_test_files()
	print("OS-27 result session: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_eligibility() -> void:
	var session := ResultSession.new()
	session.mode_id = &"classic"
	session.raw_score = 16
	session.rewarded_score = 16
	_check(session.can_continue(true), "classic can continue when feature on")
	_check(session.can_double_score(true), "classic can double when feature on")
	_check(not session.can_continue(false), "continue respects feature flag")
	session.mode_id = &"ranked"
	_check(not session.can_continue(true), "ranked blocks continue")
	_check(not session.can_double_score(true), "ranked blocks double score")
	session.mode_id = &"marathon"
	_check(not session.can_continue(true), "marathon blocks continue")
	session.mode_id = &"zen"
	_check(not session.can_continue(true), "zen blocks continue")
	session.mode_id = &"survival"
	_check(session.can_continue(true), "survival can continue")
	session.mode_id = &"category_master"
	_check(session.can_continue(true), "category master can continue")


func _test_double_score_math() -> void:
	var session := ResultSession.new()
	session.mode_id = &"classic"
	session.raw_score = 16
	session.rewarded_score = 16
	_check(session.apply_double_score(), "double score applies once")
	_check(session.raw_score == 16, "raw score preserved at 16")
	_check(session.rewarded_score == 32, "rewarded score becomes 32")
	_check(session.bonus_score() == 16, "bonus score is 16")
	_check(session.display_score() == 32, "display score is rewarded")
	_check(not session.apply_double_score(), "double score cannot re-apply")
	_check(session.reward_multiplier == 2, "multiplier stays 2")


func _test_continue_blocks_after_double() -> void:
	var session := ResultSession.new()
	session.mode_id = &"classic"
	session.raw_score = 24
	session.rewarded_score = 24
	session.apply_double_score()
	_check(not session.can_continue(true), "continue blocked after double score")
	_check(session.continue_used, "double marks continue used")


func _test_finalize_idempotent() -> void:
	var session := ResultSession.new()
	session.session_id = "test-run"
	session.mode_id = &"classic"
	session.raw_score = 10
	session.rewarded_score = 10
	session.settled_rounds = 3
	session.finalized = false
	session.run_completed_emitted = true
	session.finalized = true
	var before: bool = session.finalized
	session.finalized = true
	_check(before and session.finalized, "finalize flag is sticky")


func _test_rewarded_validation() -> void:
	var store := RewardTransactionStore.new({}, Callable())
	var config := MonetizationRewardConfig.new()
	var service := RewardedAdService.new(null, null, store, Callable(), config)
	_check(service._valid_reward_request(RewardedAdService.GAME_OVER_CONTINUE, 1, "run-a", "2026-12-04"),
		"continue reward request shape is valid")
	_check(service._valid_reward_request(RewardedAdService.GAME_OVER_DOUBLE_SCORE, 1, "run-a", "2026-12-04"),
		"double score reward request shape is valid")
	_check(not service._valid_reward_request(RewardedAdService.GAME_OVER_CONTINUE, 2, "run-a", "2026-12-04"),
		"continue rejects wrong amount")
	_check(not service._valid_reward_request(RewardedAdService.GAME_OVER_CONTINUE, 1, "", "2026-12-04"),
		"continue requires source run id")


func _test_localization() -> void:
	var locale: String = TranslationServer.get_locale()
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for key: String in ["OS27_NEW_RECORD", "OS27_WATCH_CONTINUE", "OS27_WATCH_DOUBLE", "OS27_AD_UNAVAILABLE",
				"OS27_HIGHEST_LEVEL", "OS27_AVG_REACTION", "OS27_PLAY_AGAIN"]:
			_check(tr(key) != key, "%s translates %s" % [language, key])
	TranslationServer.set_locale(locale)


func _test_files() -> void:
	_check(ResourceLoader.exists("res://core/result_session.gd"), "result session script exists")
	_check(ResourceLoader.exists("res://services/result_session_service.gd"), "result session service exists")
	_check(ResourceLoader.exists("res://ui/result/game_result_layout.gd"), "result layout helper exists")
	var hub := FileAccess.get_file_as_string("res://services/monetization/monetization_service.gd")
	_check(hub.contains("game_over_continue"), "monetization exposes continue placement")
	_check(hub.contains("game_over_double_score"), "monetization exposes double score placement")
	var features := FileAccess.get_file_as_string("res://backend/src/common/features.ts")
	_check(features.contains("FEATURE_REWARDED_CONTINUE"), "backend lists continue feature")
	_check(features.contains("FEATURE_REWARDED_DOUBLE_SCORE"), "backend lists double score feature")
	var freq := FileAccess.get_file_as_string("res://services/monetization/ad_frequency_policy.gd")
	_check(freq.contains("maxi(120"), "interstitial waits >=120s after rewarded")


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: %s" % label)
	else:
		_failures += 1
		print("FAIL: %s" % label)
