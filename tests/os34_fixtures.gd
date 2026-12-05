extends RefCounted

## Development-only OS-34 server replies for tests and screenshots. Shapes follow backend/src/ranked and
## backend/src/seasons; values are fixtures and never reach production code or a database.

const SERVER_TIME: String = "2026-12-05T10:00:00.000Z"
const LADDER: Array = [
	{"id": "bronze", "name_key": "OS20_LEAGUE_BRONZE", "min_rp": 0, "max_rp": 499},
	{"id": "silver", "name_key": "OS20_LEAGUE_SILVER", "min_rp": 500, "max_rp": 999},
	{"id": "gold", "name_key": "OS20_LEAGUE_GOLD", "min_rp": 1000, "max_rp": 1749},
	{"id": "platinum", "name_key": "OS20_LEAGUE_PLATINUM", "min_rp": 1750, "max_rp": 2499},
	{"id": "diamond", "name_key": "OS20_LEAGUE_DIAMOND", "min_rp": 2500, "max_rp": 3499},
	{"id": "master", "name_key": "OS20_LEAGUE_MASTER", "min_rp": 3500, "max_rp": 4999},
	{"id": "legend", "name_key": "OS20_LEAGUE_LEGEND", "min_rp": 5000, "max_rp": null},
]
const REWARDS: Array = [
	{"league": "bronze", "sc": 100, "cosmetics": []}, {"league": "silver", "sc": 200, "cosmetics": []},
	{"league": "gold", "sc": 350, "cosmetics": []}, {"league": "platinum", "sc": 500, "cosmetics": []},
	{"league": "diamond", "sc": 750, "cosmetics": []}, {"league": "master", "sc": 1000, "cosmetics": []},
	{"league": "legend", "sc": 1500, "cosmetics": []},
]
const SEASON_ACTIVE: Dictionary = {"id": "11111111-1111-4111-8111-111111111111", "season_number": 2, "code": "season_02",
	"title_key": "OS24_SEASON_TITLE_01", "description_key": "", "starts_at": "2026-11-20T00:00:00.000Z",
	"ends_at": "2026-12-17T08:41:00.000Z", "status": "ACTIVE", "remaining_ms": 1035660000, "server_time": SERVER_TIME}
const SEASON_SCHEDULED: Dictionary = {"id": "22222222-2222-4222-8222-222222222222", "season_number": 1, "code": "season_01",
	"title_key": "OS24_SEASON_TITLE_01", "description_key": "", "starts_at": "2026-12-08T00:32:00.000Z",
	"ends_at": "2027-01-05T00:00:00.000Z", "status": "SCHEDULED", "remaining_ms": null, "server_time": SERVER_TIME}
const HISTORY: Array = [
	{"id": "e3", "event_kind": "match", "rating_delta": 32, "new_rating": 240, "score": 1870, "correct_answers": 9,
		"incorrect_answers": 1, "timeout_count": 0, "average_reaction_ms": 412, "created_at": "2026-12-05T09:12:00.000Z"},
	{"id": "e2", "event_kind": "match", "rating_delta": -15, "new_rating": 208, "score": 990, "correct_answers": 4,
		"incorrect_answers": 4, "timeout_count": 2, "average_reaction_ms": 538, "created_at": "2026-12-04T18:40:00.000Z"},
	{"id": "e1", "event_kind": "abandon", "rating_delta": -20, "new_rating": 223, "score": 0, "correct_answers": 0,
		"incorrect_answers": 0, "timeout_count": 0, "average_reaction_ms": null, "created_at": "2026-12-04T18:20:00.000Z"},
	{"id": "e0", "event_kind": "match", "rating_delta": 0, "new_rating": 243, "score": 1320, "correct_answers": 6,
		"incorrect_answers": 3, "timeout_count": 1, "average_reaction_ms": 470, "created_at": "2026-12-03T21:05:00.000Z"},
]


## scenario: bronze_empty | bronze_history | legend | no_season | upcoming | active | offline | error
static func reply(path: String, scenario: String) -> OnlineHttp.Reply:
	var answer := OnlineHttp.Reply.new()
	if scenario == "offline":
		answer.code = "OFFLINE"
		return answer
	if scenario == "error":
		answer.status = 500
		answer.code = "INTERNAL"
		return answer
	answer.status = 200
	answer.code = ""
	answer.data = data(path, scenario)
	return answer


static func data(path: String, scenario: String) -> Variant:
	var route: String = path.get_slice("?", 0)
	if route == "/ranked/me":
		return _profile(scenario)
	if route == "/ranked/history":
		var items: Array = [] if scenario in ["bronze_empty", "no_season", "upcoming"] else HISTORY
		if path.contains("cursor="):
			return {"items": [HISTORY[3]], "next_cursor": null}
		return {"items": items, "next_cursor": "2026-12-03T21:05:00.000Z" if not items.is_empty() else null}
	if route == "/seasons/current":
		var season: Variant = SEASON_ACTIVE if scenario in ["active", "bronze_history", "legend"] else null
		return {"server_time": SERVER_TIME, "season": season, "leagues": LADDER, "rewards": REWARDS}
	if route == "/seasons":
		var listing: Array = [SEASON_SCHEDULED] if scenario == "upcoming" else []
		listing.append({"id": "draft", "season_number": 9, "status": "DRAFT", "starts_at": "2026-12-06T00:00:00.000Z"})
		return {"server_time": SERVER_TIME, "seasons": listing}
	if route.ends_with("/me") and route.begins_with("/seasons/"):
		return {"server_time": SERVER_TIME, "season": SEASON_ACTIVE, "rating": {"current_rating": 240, "current_league": "bronze",
			"highest_rating": 243, "highest_league": "bronze", "verified_matches": 6, "next_league": "silver",
			"next_league_min_rp": 500, "progress_earned": 240, "progress_required": 500,
			"eligibility_matches_required": 10, "eligible": false}, "ranks": {"global": 128, "country": 14, "friends": 2},
			"reward": null}
	if route == "/seasons/me/history":
		if scenario != "active":
			return {"server_time": SERVER_TIME, "items": [], "next_cursor": null}
		return {"server_time": SERVER_TIME, "next_cursor": null, "items": [{"season": {"season_number": 1,
			"title_key": "OS24_SEASON_TITLE_01", "starts_at": "2026-10-01T00:00:00.000Z", "ends_at": "2026-10-29T00:00:00.000Z",
			"status": "COMPLETED"}, "final_rating": 612, "final_league": "silver", "global_rank": 342,
			"reward": {"status": "ACKNOWLEDGED", "sc_amount": 200, "final_league": "silver"}}]}
	if route.ends_with("/leaderboard"):
		return {"entries": [{"rank": 1, "league": "gold", "display_name": "Fixture A", "rating_points": 1180},
			{"rank": 2, "league": "silver", "display_name": "Fixture B", "rating_points": 640}]}
	return {}


static func _profile(scenario: String) -> Dictionary:
	if scenario == "legend":
		return {"rating_points": 5320, "league": "legend", "highest_rating_points": 5400, "highest_league": "legend",
			"total_matches": 214, "average_accuracy": 0.874, "average_reaction_ms": 356, "next_league": null,
			"next_league_min_rp": null, "progress_earned": 320, "progress_required": 1, "leagues": LADDER}
	if scenario in ["bronze_history", "active"]:
		return {"rating_points": 240, "league": "bronze", "highest_rating_points": 243, "highest_league": "bronze",
			"total_matches": 4, "average_accuracy": 0.633, "average_reaction_ms": 470, "next_league": "silver",
			"next_league_min_rp": 500, "progress_earned": 240, "progress_required": 500, "leagues": LADDER}
	return {"rating_points": 0, "league": "bronze", "highest_rating_points": 0, "highest_league": "bronze",
		"total_matches": 0, "average_accuracy": 0, "average_reaction_ms": null, "next_league": "silver",
		"next_league_min_rp": 500, "progress_earned": 0, "progress_required": 500, "leagues": LADDER}
