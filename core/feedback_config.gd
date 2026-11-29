class_name FeedbackConfig
extends Resource

@export var priorities: Array[int] = []
@export var audio: Array[StringName] = []
@export var haptics: Array[StringName] = []


func priority(kind: FeedbackEvent.Kind) -> int:
	return priorities[kind] if kind < priorities.size() else 0


func audio_for(event: FeedbackEvent) -> StringName:
	if event.kind == FeedbackEvent.Kind.ROUND_SUCCESS and event.strength > 0:
		return &"combo_large" if event.strength >= 3 else &"combo_small"
	return audio[event.kind] if event.kind < audio.size() else &""


func haptic_for(event: FeedbackEvent) -> StringName:
	if event.kind == FeedbackEvent.Kind.ROUND_SUCCESS and event.strength > 0:
		return &"combo"
	return haptics[event.kind] if event.kind < haptics.size() else &""
