class_name DeepLinkRouter
extends RefCounted

## Allowlisted notification destinations. Payload: {version:"1", notification_id, type, destination, entity_id}.
## Anything unknown, malformed or from another payload version opens the Notification Center instead.

const VERSION: String = "1"
const FALLBACK: String = "NOTIFICATION_CENTER"
const DESTINATIONS: Array[String] = [
	"HOME", "DAILY_CHALLENGE", "WEEKLY_CHALLENGE", "FRIEND_REQUESTS", "FRIEND_PROFILE", "DUEL_DETAIL", "DUEL_RESULT",
	"SEASON_OVERVIEW", "SEASON_REWARDS", "RANKED_DASHBOARD", "ACHIEVEMENTS", "REWARDS", "NOTIFICATION_CENTER",
	"SUPPORT_TICKET",
]
## Routing never interrupts a run: the link waits until one of these scenes is gone.
const BLOCKING_SCENES: Array[String] = [
	"res://scenes/gameplay.tscn", "res://scenes/ranked.tscn", "res://scenes/matchmaking.tscn", "res://scenes/tutorial.tscn",
]


static func parse(payload: Dictionary) -> Dictionary:
	var link: Dictionary = {
		"destination": FALLBACK,
		"entity_id": "",
		"notification_id": _safe_id(payload.get("notification_id", "")),
		"type": _safe_id(payload.get("type", "")),
	}
	if str(payload.get("version", "")) != VERSION:
		return link
	var destination: String = str(payload.get("destination", ""))
	if destination in DESTINATIONS:
		link["destination"] = destination
		link["entity_id"] = _safe_id(payload.get("entity_id", ""))
	return link


static func _safe_id(value: Variant) -> String:
	var text: String = str(value)
	var regex := RegEx.create_from_string("^[A-Za-z0-9_-]{1,64}$")
	return text if regex.search(text) != null else ""


static func can_route_now(tree: SceneTree) -> bool:
	var scene: Node = tree.current_scene if tree != null else null
	return scene == null or not scene.scene_file_path in BLOCKING_SCENES


## Performs the navigation through SceneRouter (the only scene-change path in the app).
static func route(link: Dictionary) -> void:
	var entity: String = str(link.get("entity_id", ""))
	match str(link.get("destination", FALLBACK)):
		"HOME":
			SceneRouter.menu()
		"DAILY_CHALLENGE":
			if OnlineService.enabled("FEATURE_ONLINE_DAILY_CHALLENGES"):
				SceneRouter.daily_dashboard()
			else:
				SceneRouter.progression(&"daily")
		"WEEKLY_CHALLENGE":
			SceneRouter.progression(&"weekly")
		"FRIEND_REQUESTS", "FRIEND_PROFILE":
			SceneRouter.friends_dashboard()
		"DUEL_DETAIL":
			SceneRouter.duels_dashboard()
		"DUEL_RESULT":
			if entity.is_empty():
				SceneRouter.duels_dashboard()
			else:
				SceneRouter.duel_result(entity)
		"SEASON_OVERVIEW", "SEASON_REWARDS":
			SceneRouter.season_dashboard()
		"RANKED_DASHBOARD":
			SceneRouter.ranked_dashboard()
		"ACHIEVEMENTS":
			SceneRouter.progression(&"achievements")
		"REWARDS":
			SceneRouter.progression(&"rewards")
		"SUPPORT_TICKET":
			SettingsScreen.pending_ticket_id = entity
			SceneRouter.settings(&"ticket" if not entity.is_empty() else &"tickets")
		_:
			SceneRouter.notification_center()
