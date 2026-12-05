class_name ArenaStatusIndicator
extends StatusPill

## Connectivity pill (Online / Connecting / Signed out / Offline / Unavailable) from real OnlineService state.

const LOOK: Dictionary = {
	&"online": ["ARENA_STATUS_ONLINE", Color("#21F2CC")],
	&"connecting": ["OS30_STATUS_CONNECTING", Color("#FFD34D")],
	&"signed_out": ["OS30_STATUS_SIGNED_OUT", Color("#B879FF")],
	&"offline": ["ARENA_STATUS_OFFLINE", Color("#22E6EF")],
	&"unavailable": ["OS30_STATUS_UNAVAILABLE", Color("#F87171")],
}

var kind: StringName = &"offline"
var _message_tween: Tween


func _init() -> void:
	super("", Color("#141A33", 0.85), Color("#2C3560"), ArenaPremiumTheme.TEXT_SECONDARY, 10.5, "",
		ArenaPremiumTheme.CYAN)
	name = "ArenaStatus"


func _ready() -> void:
	super()
	refresh()


func refresh() -> void:
	kind = ArenaPremiumTheme.connectivity(OnlineService.configured(), OnlineService.state,
		not OnlineService.player.is_empty(), OnlineService.last_code)
	label.text = LOOK[kind][0]
	set_dot(LOOK[kind][1])


## Brief status copy (e.g. "Coming soon"), then back to the connectivity label.
func set_message(key: String) -> void:
	label.text = key
	if _message_tween != null:
		_message_tween.kill()
	_message_tween = create_tween()
	_message_tween.tween_interval(2.5)
	_message_tween.tween_callback(refresh)
