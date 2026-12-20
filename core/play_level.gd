class_name PlayerExperience
extends RefCounted

## OS46 optional experience profiles. A profile is a one-time suggestion of ordinary settings plus a mild preference
## for some games. It is picked by hand, never asks for an age, stays on the device and never restricts anything.
## Round time already has its own record per duration, so a relaxed profile cannot beat a faster player's record.
const IDS: Array[StringName] = [&"kids", &"teens", &"adults", &"seniors"]
const TEXT_SCALES: Array[float] = [1.0, 1.15, 1.3]
const PRESETS: Dictionary = {
	&"kids": {"duration_ms": 4000, "text_size": 1, "practice_level": 2, "reduced_motion": false, "high_contrast": false},
	&"teens": {"duration_ms": 2000, "text_size": 0, "practice_level": 5, "reduced_motion": false, "high_contrast": false},
	&"adults": {"duration_ms": 1000, "text_size": 0, "practice_level": 5, "reduced_motion": false, "high_contrast": false},
	&"seniors": {"duration_ms": 5000, "text_size": 2, "practice_level": 2, "reduced_motion": true, "high_contrast": true},
}


static func label_key(id: StringName) -> String:
	return "EXPERIENCE_" + String(id).to_upper() if id in IDS else "EXPERIENCE_NONE"


static func recommended(registry: MiniGameRegistry, id: StringName) -> Array[StringName]:
	var games: Array[StringName] = []
	if id in IDS and registry != null:
		for game: MiniGameDefinition in registry.definitions:
			if game != null and id in game.recommended_for:
				games.append(game.id)
	return games
