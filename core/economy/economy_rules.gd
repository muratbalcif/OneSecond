class_name EconomyRules
extends Resource

@export_range(0, 100000, 1) var initial_profile_grant: int = 200
@export_range(0, 100000, 1) var successful_round_reward: int = 1
@export_range(0, 100000, 1) var competitive_run_reward: int = 5
@export_range(0, 100000, 1) var daily_challenge_reward: int = 75
@export_range(0, 100000, 1) var daily_mission_minimum: int = 10
@export_range(0, 100000, 1) var daily_mission_maximum: int = 30
@export_range(0, 100000, 1) var weekly_mission_minimum: int = 30
@export_range(0, 100000, 1) var weekly_mission_maximum: int = 100
@export_range(0, 100000, 1) var weekly_challenge_reward: int = 250
@export_range(0, 100000, 1) var achievement_minimum: int = 10
@export_range(0, 100000, 1) var achievement_maximum: int = 100
@export_range(0, 100000, 1) var daily_repeatable_limit: int = 250


func validate_rules() -> PackedStringArray:
	var errors := PackedStringArray()
	if initial_profile_grant <= 0:
		errors.append("initial profile grant must be positive")
	if daily_repeatable_limit != 250:
		errors.append("daily repeatable limit must remain 250 SC")
	if daily_mission_minimum > daily_mission_maximum or weekly_mission_minimum > weekly_mission_maximum:
		errors.append("mission reward range is inverted")
	if achievement_minimum > achievement_maximum:
		errors.append("achievement reward range is inverted")
	return errors
