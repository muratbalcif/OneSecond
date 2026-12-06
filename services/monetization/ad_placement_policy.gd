class_name AdPlacementPolicy
extends RefCounted

## Which SafeScreen destinations may host a banner. Forced ads never appear in gameplay or results.

const BANNER_SCENES: PackedStringArray = [
	"res://scenes/main_menu.tscn",
	"res://scenes/mode_selection.tscn",
	"res://scenes/progression.tscn",
]
const BANNER_PROGRESSION_PAGES: Array[StringName] = [
	&"dashboard", &"daily", &"missions", &"weekly", &"profile", &"",
]
const HIDDEN_SCENES: PackedStringArray = [
	"res://scenes/gameplay.tscn",
	"res://scenes/ranked_gameplay.tscn",
	"res://scenes/ranked.tscn",
	"res://scenes/ranked_dashboard.tscn",
	"res://scenes/ranked_result.tscn",
	"res://scenes/daily_dashboard.tscn",
	"res://scenes/daily_result.tscn",
	"res://scenes/competition.tscn",
	"res://scenes/competition_leaderboards.tscn",
	"res://scenes/friends_dashboard.tscn",
	"res://scenes/duels_dashboard.tscn",
	"res://scenes/duel_result.tscn",
	"res://scenes/season_dashboard.tscn",
	"res://scenes/tutorial.tscn",
	"res://scenes/cosmetic_shop.tscn",
	"res://scenes/game_over.tscn",
	"res://scenes/settings.tscn",
	"res://scenes/mode_configuration.tscn",
	"res://scenes/bootstrap.tscn",
	"res://scenes/onboarding.tscn",
]


func allows_banner(scene_path: String, page: StringName = &"") -> bool:
	if scene_path.is_empty() or scene_path in HIDDEN_SCENES:
		return false
	if scene_path == "res://scenes/main_menu.tscn":
		# Settings and results use dedicated scenes; main_menu is Home only.
		return page.is_empty() or page == &"home" or page == &"menu"
	if scene_path == "res://scenes/progression.tscn":
		# Challenges hub + profile; hide deep achievement browsers if page is unknown.
		return page in BANNER_PROGRESSION_PAGES
	return scene_path in BANNER_SCENES


## Allow-list: interstitials only follow local casual modes; competitive and unknown modes never get one.
const INTERSTITIAL_MODES: Array[String] = ["classic", "survival", "extreme", "category_master", "marathon"]


func allows_interstitial_mode(game_mode: String) -> bool:
	return game_mode in INTERSTITIAL_MODES
