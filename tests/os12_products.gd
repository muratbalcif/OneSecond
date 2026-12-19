extends SceneTree

var _checks: int
var _failures: int


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var catalog: Resource = load("res://data/monetization/product_catalog.tres")
	var ad_config: Resource = load("res://data/monetization/ad_config.tres")
	var rewards: Resource = load("res://data/monetization/reward_config.tres")
	_check(catalog != null, "monetization product catalog loads")
	_check(ad_config != null, "monetization ad config loads")
	_check(rewards != null, "monetization reward config loads")
	if catalog != null:
		var product_ids: PackedStringArray = catalog.get("product_ids")
		var products: Array = catalog.get("products")
		_check(products.size() == 8, "all eight store products have typed catalog entries")
		for expected: String in ["onesecond_remove_ads", "onesecond_premium_themes", "onesecond_premium_cosmetics",
			"onesecond_supporter_pack", "onesecond_coins_500", "onesecond_coins_1500", "onesecond_coins_4000", "onesecond_coins_10000"]:
			_check(product_ids.has(expected), "product catalog contains " + expected)
		var coin_product: PurchaseProduct = catalog.get_product("onesecond_coins_1500")
		_check(coin_product != null, "coin pack is a typed product")
		if coin_product != null:
			_check(coin_product.coin_amount == 1500, "consumable contents are stable")
		_check(not bool(catalog.get("mock_prices_enabled")), "catalog never exposes mock prices")
	if ad_config != null:
		# Release ships real units; debug builds still get Google test units (AdmobAdProvider).
		_check(ad_config.get("production_ads_enabled") == true and ad_config.get("test_ads_enabled") == false,
			"release builds use production ad units")
		for key: String in ["android_admob_app_id", "android_rewarded_ad_unit_id", "android_interstitial_ad_unit_id", "android_banner_ad_unit_id"]:
			_check(String(ad_config.get(key)).begins_with("ca-app-pub-9057596586284356"), key + " is the Reflex Rush AdMob id")
		_check(int(ad_config.get("interstitial_min_completed_runs")) == 3, "interstitial wait requires three completed runs")
		_check(int(ad_config.get("interstitial_every_n_completed_runs")) == 3, "interstitial shows every three eligible runs")
		_check(int(ad_config.get("interstitial_min_interval_seconds")) == 0, "every third game shows an interstitial however short the games are")
		_check(int(ad_config.get("first_session_grace_runs")) == 2, "first two runs skip interstitials")
		_check(bool(ad_config.get("banner_enabled")), "adaptive banners are enabled")
		_check(int(ad_config.get("banner_reserved_height")) == 128, "banner reserves a stable layout height")
		_check(int(ad_config.get("rewarded_max_per_day")) == 24, "rewarded daily cap is 24")
	if rewards != null:
		_check(int(rewards.get("daily_bonus_sc")) == 50, "daily rewarded bonus is 50 SC")
		_check(int(rewards.get("shop_bonus_sc")) == 25, "shop rewarded bonus is 25 SC")
		_check(int(rewards.get("cosmetic_trial_seconds")) == 1800, "cosmetic trial lasts 30 minutes")
	print("OS-12 products: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)
