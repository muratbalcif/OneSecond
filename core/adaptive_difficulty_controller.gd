class_name AdaptiveDifficultyController
extends RefCounted

const MIN_SAMPLES: int = 8
const MIN_CATEGORY_SAMPLES: int = 4
const REQUIRED_OBSERVATIONS: int = 2

var adjustment: int = 0
var _proposal: int = 0
var _observations: int = 0


func evaluate(baseline: int, profile: PlayerSkillProfile, category: StringName = &"") -> int:
	if profile == null or profile.sample_count < MIN_SAMPLES:
		adjustment = 0
		_proposal = 0
		_observations = 0
		return clampi(baseline, 1, 10)
	var rate: float = profile.success_rate
	if profile.category_count(category) >= MIN_CATEGORY_SAMPLES:
		rate = lerpf(rate, profile.category_rate(category), 0.35)
	var next: int = _desired_adjustment(rate, profile.average_normalized_reaction)
	# Moving directly from +1 to -1 would change the effective level by two.
	if adjustment != 0 and next == -adjustment:
		next = 0
	if next == adjustment:
		_proposal = next
		_observations = 0
	else:
		if next != _proposal:
			_proposal = next
			_observations = 0
		_observations += 1
		if _observations >= REQUIRED_OBSERVATIONS:
			adjustment = next
			_observations = 0
	return clampi(baseline + adjustment, 1, 10)


func _desired_adjustment(rate: float, normalized_reaction: float) -> int:
	if rate <= 0.45 or (adjustment < 0 and rate < 0.60):
		return -1
	var fast: bool = normalized_reaction >= 0.0 and normalized_reaction <= 0.62
	if (rate >= 0.88 and fast) or (adjustment > 0 and rate >= 0.74):
		return 1
	return 0
