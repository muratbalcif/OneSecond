class_name SoundPackDefinition
extends Resource

const EVENTS: Array[String] = [
	"ui_click", "round_start", "correct", "incorrect", "timeout", "combo", "level_up", "new_record", "reward_claim",
]

@export var pack_id: String = ""
@export var event_streams: Dictionary = {}


func stream_for(event_id: String) -> AudioStream:
	if not EVENTS.has(event_id):
		return null
	var path: String = str(event_streams.get(event_id, ""))
	return load(path) as AudioStream if not path.is_empty() else null
