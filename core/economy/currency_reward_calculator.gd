class_name CurrencyRewardCalculator
extends RefCounted

var rules: Resource


func _init(configuration: Resource = null) -> void:
	rules = configuration if configuration != null else load("res://data/economy/economy_rules.tres") as Resource


func reward_for(event: StringName) -> int:
	if rules == null:
		return 0
	match event:
		&"initial_profile": return rules.initial_profile_grant
		&"successful_round": return rules.successful_round_reward
		&"completed_competitive_run": return rules.competitive_run_reward
		&"daily_challenge_first_completion": return rules.daily_challenge_reward
		&"weekly_challenge": return rules.weekly_challenge_reward
		&"zen_repeatable": return 0
	return 0


func mission_reward(period: StringName, stable_seed: int) -> int:
	if rules == null:
		return 0
	var minimum: int
	var maximum: int
	match period:
		&"daily":
			minimum = rules.daily_mission_minimum
			maximum = rules.daily_mission_maximum
		&"weekly":
			minimum = rules.weekly_mission_minimum
			maximum = rules.weekly_mission_maximum
		_:
			return 0
	return minimum + posmod(stable_seed, maxi(1, maximum - minimum + 1))
