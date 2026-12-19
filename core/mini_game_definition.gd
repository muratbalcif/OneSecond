class_name MiniGameDefinition
extends Resource

enum InputType { TAP, SWIPE, DRAG, MULTITOUCH, HOLD_RELEASE }
## OS45: mechanical difficulty is separate from response duration.
enum Tier { EASY, NORMAL, HARD, EXPERT }

@export var id: StringName
@export var category: StringName
@export_range(1, 10) var minimum_difficulty: int = 1
@export_range(1, 10) var maximum_difficulty: int = 10
@export var input_type: InputType = InputType.TAP
@export_range(1, 10000) var time_limit_ms: int = RoundTimer.DEFAULT_DURATION_MS
@export_range(0, 3000) var minimum_preview_ms: int = 0
@export var minimum_duration_ms: int = 1000
@export var maximum_duration_ms: int = 5000
@export var requires_color_discrimination: bool = false
@export var scene: PackedScene
## OS45 metadata. Defaults keep every pre-OS45 game valid without editing its resource.
@export var supported_tiers: Array[Tier] = [Tier.EASY, Tier.NORMAL, Tier.HARD, Tier.EXPERT]
@export var recommended_duration_ms: int = 3000
@export_range(1, 12) var interaction_steps: int = 1
## Empty means every local mode. Competitive play still needs `competitive` and a server validator.
@export var modes: Array[StringName] = []
@export var competitive: bool = false
@export_range(0, 1000) var selection_weight: int = 100
@export var enabled: bool = true
## OS46 catalog data. `category` stays the record and mission key; `family` is the player-facing group and
## `mechanic` names what the player actually does, so near-identical games never follow each other.
@export var family: StringName
@export var mechanic: StringName
## Shortest round at Hard and Expert, where the same game needs more steps. 0 keeps `minimum_duration_ms`.
@export var hard_minimum_duration_ms: int = 0
## Experience profiles this game is recommended for (PlayerExperience ids); empty recommends it to nobody in particular.
@export var recommended_for: Array[StringName] = []


func family_id() -> StringName:
	return family if not family.is_empty() else category


func mechanic_id() -> StringName:
	return mechanic if not mechanic.is_empty() else id


func minimum_duration_at(level: int) -> int:
	return maxi(minimum_duration_ms, hard_minimum_duration_ms) if tier_for_difficulty(level) >= Tier.HARD else minimum_duration_ms


func supports(tier: Tier, duration_ms: int, mode_id: StringName = &"") -> bool:
	return enabled and tier in supported_tiers and duration_ms >= minimum_duration_ms \
		and duration_ms <= maximum_duration_ms and (modes.is_empty() or mode_id == &"" or mode_id in modes)


## Round difficulty 1–10 as a mechanical tier: 1–3 Easy, 4–6 Normal, 7–8 Hard, 9–10 Expert.
static func tier_for_difficulty(difficulty: int) -> Tier:
	return Tier.EXPERT if difficulty >= 9 else Tier.HARD if difficulty >= 7 else Tier.NORMAL if difficulty >= 4 else Tier.EASY


## Configurable OS45 defaults: levels 1–20 play Normal-or-lower mechanics, 21–30 Hard, 31+ Expert.
static func tier_for_level(level: int, baseline: Tier = Tier.NORMAL, hard_from: int = 21, expert_from: int = 31) -> Tier:
	var earned: Tier = Tier.EXPERT if level >= expert_from else Tier.HARD if level >= hard_from \
		else Tier.NORMAL if level >= 6 else Tier.EASY
	return maxi(earned, baseline) as Tier


func is_valid() -> bool:
	return id != &"" and category != &"" and scene != null and scene.can_instantiate() and time_limit_ms > 0 \
		and minimum_difficulty > 0 and maximum_difficulty >= minimum_difficulty \
		and minimum_duration_ms in RoundDuration.VALUES and maximum_duration_ms in RoundDuration.VALUES \
		and minimum_duration_ms <= maximum_duration_ms and not supported_tiers.is_empty() \
		and interaction_steps > 0 and selection_weight >= 0 \
		and (hard_minimum_duration_ms == 0 or hard_minimum_duration_ms in RoundDuration.VALUES)
