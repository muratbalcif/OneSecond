extends SceneTree

## OS-25 ad placement: no banners in competitive / onboarding / gameplay.

var _failed := 0


func _init() -> void:
	var policy := AdPlacementPolicy.new()
	for path in [
		"res://scenes/gameplay.tscn",
		"res://scenes/ranked.tscn",
		"res://scenes/ranked_gameplay.tscn",
		"res://scenes/daily_dashboard.tscn",
		"res://scenes/competition.tscn",
		"res://scenes/friends_dashboard.tscn",
		"res://scenes/duels_dashboard.tscn",
		"res://scenes/season_dashboard.tscn",
		"res://scenes/onboarding.tscn",
		"res://scenes/tutorial.tscn",
	]:
		_check(not policy.allows_banner(path), "banner hidden: %s" % path.get_file())
	_check(policy.allows_banner("res://scenes/main_menu.tscn"), "home may show banner")
	_check(not policy.allows_interstitial_mode("ranked"), "ranked blocks interstitial")
	_check(not policy.allows_interstitial_mode("daily"), "daily blocks interstitial")
	_check(not policy.allows_interstitial_mode("duel"), "duel blocks interstitial")
	_check(policy.allows_interstitial_mode("classic"), "classic allows interstitial")
	if _failed == 0:
		print("os25_ads_placement: PASS")
		quit(0)
	else:
		print("os25_ads_placement: FAIL (%d)" % _failed)
		quit(1)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok — ", label)
	else:
		_failed += 1
		print("  FAIL — ", label)
