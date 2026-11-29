class_name RecordKey
extends RefCounted

const CURRENT_RULESET: int = RunConfigurationSnapshot.RULESET_VERSION

var mode_id: StringName
var duration_ms: int
var category: StringName
var ruleset_version: int


func _init(mode: StringName, duration: int, selected_category: StringName = &"",
		ruleset: int = CURRENT_RULESET) -> void:
	mode_id = mode
	duration_ms = duration
	category = selected_category
	ruleset_version = ruleset


func is_valid() -> bool:
	return not encode().is_empty()


func encode() -> String:
	var definition: GameModeDefinition = GameModeRegistry.by_id(mode_id)
	if definition == null or not definition.record_eligible:
		return ""
	return partition_id(mode_id, duration_ms, category, false, ruleset_version)


static func partition_id(mode: StringName, duration: int, selected_category: StringName,
		practice: bool, ruleset: int = CURRENT_RULESET) -> String:
	var definition: GameModeDefinition = GameModeRegistry.by_id(mode)
	if definition == null or ruleset < 1 or ruleset > CURRENT_RULESET or duration not in RoundDuration.VALUES:
		return ""
	if not definition.untimed and duration not in definition.supported_durations:
		return ""
	if definition.category_required or (definition.untimed and selected_category != &""):
		if not has_category(selected_category):
			return ""
	elif selected_category != &"":
		return ""
	if practice and not definition.untimed and not definition.allows_personalization:
		return ""
	var scope: String = "practice" if practice or definition.untimed else "competitive"
	return "%d:%s:%s:%s:%d" % [ruleset, scope, mode, selected_category, duration]


static func validate_storage_key(key: Variant, allow_practice: bool) -> String:
	if not key is String or key.length() > 160:
		return ""
	var parts: PackedStringArray = key.split(":")
	if parts.size() != 5 or not parts[0].is_valid_int() or not parts[4].is_valid_int():
		return ""
	if parts[1] != "competitive" and (parts[1] != "practice" or not allow_practice):
		return ""
	var validated: String = partition_id(StringName(parts[2]), parts[4].to_int(),
		StringName(parts[3]), parts[1] == "practice", parts[0].to_int())
	return validated if validated == key else ""


static func has_category(category: StringName) -> bool:
	if category == &"":
		return false
	var rules := load("res://data/game_rules.tres") as GameRules
	if rules == null or rules.registry == null:
		return false
	for definition: MiniGameDefinition in rules.registry.definitions:
		if definition != null and definition.category == category:
			return true
	return false
