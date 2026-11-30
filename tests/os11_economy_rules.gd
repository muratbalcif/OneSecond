extends SceneTree


func _initialize() -> void:
	var script: Script = load("res://core/economy/currency_reward_calculator.gd")
	if script == null:
		printerr("OS-11 economy rules: calculator source is missing")
		quit(1)
		return
	var calculator: Object = script.new(load("res://data/economy/economy_rules.tres"))
	var failures: int = 0
	var rules: Resource = load("res://data/economy/economy_rules.tres")
	if rules == null:
		failures += 1
	if rules != null and rules.get("initial_profile_grant") != 200:
		failures += 1
	if rules != null and rules.get("daily_repeatable_limit") != 250:
		failures += 1
	if calculator.reward_for("successful_round") != 1:
		failures += 1
	if calculator.reward_for("completed_competitive_run") != 5:
		failures += 1
	if calculator.reward_for("daily_challenge_first_completion") != 75:
		failures += 1
	if calculator.reward_for("zen_repeatable") != 0:
		failures += 1
	if calculator.mission_reward("daily", 100) < 10 or calculator.mission_reward("daily", 100) > 30:
		failures += 1
	if calculator.mission_reward("weekly", 100) < 30 or calculator.mission_reward("weekly", 100) > 100:
		failures += 1
	print("OS-11 economy rules: 8 checks, %d failures" % failures)
	quit(1 if failures > 0 else 0)
