class_name PhoneBotPlan
extends RefCounted

const CFG_PATH: String = "user://phone_bot.cfg"
const PROFILE_PATH: String = "user://phone_bot_profile.json"
const GAMES: PackedStringArray = ["tap_target", "color_choice", "largest_shape", "odd_shape", "smallest_shape",
	"moving_target", "find_pair", "arrow_hunt", "color_conflict", "flash_target", "biggest_number", "true_false",
	"shadow_match", "stop_the_bar", "catch_falling", "dodge_obstacle"]
## Games the selector may open a run with; a run whose six games are all harder would have nothing to play.
const EASY: PackedStringArray = ["tap_target", "color_choice", "largest_shape", "odd_shape", "smallest_shape"]
const STORES: String = "https://play.google.com/store/apps/details?id=com.mzglabs.reflexrush\nhttps://apps.apple.com/app/id6845730494"
const TITLES: Dictionary = {
	"tr": {
		"classic": ["1 saniyelik %d tur. Sen kaç yaparsın?", "Tek hata, oyun biter: %d tur", "%d. turdan sonra yandı", "Her tur 1 saniye. Skor: %d"],
		"duel": ["Yapay zekâya karşı 10 tur: %d doğru", "10 turluk refleks düellosu: %d/10", "Bu düelloda %d doğru yeter mi?"],
		"tour": ["Reflex Rush'ın içine bak"],
	},
	"en": {
		"classic": ["%d one-second rounds. Can you beat it?", "One mistake and it's over: %d rounds", "Out after round %d", "One second per round. Score: %d"],
		"duel": ["Ten rounds against the AI: %d correct", "Reflex duel: %d/10", "Are %d correct answers enough to win?"],
		"tour": ["A look inside Reflex Rush"],
	},
}

static var _ad_config: Resource


static func enabled() -> bool:
	return OS.is_debug_build() and bool(config().get_value("bot", "enabled", false))


## Runs before the other autoloads start: the bot must not write scores, SC or progress into the player's own
## profile, talk to the game server, or film ads.
static func isolate() -> void:
	OS.set_environment("ONESECOND_API_BASE_URL", "off")
	ProjectSettings.set_setting("online/mzg_purchase_api_base_url", "")
	_ad_config = load("res://data/monetization/ad_config.tres")
	_ad_config.set("ads_enabled", false)
	SaveService.store = SaveStore.new(PROFILE_PATH)


static func config() -> ConfigFile:
	var file := ConfigFile.new()
	if file.load(CFG_PATH) == OK:
		return file
	if Engine.has_singleton("OneSecondPhoneBot"):
		file.load(str(Engine.get_singleton("OneSecondPhoneBot").call("configPath")))
	return file


## Every clip number has its own seed, games and length, so no two videos are the same run.
static func for_clip(number: int) -> Dictionary:
	var template: String = "tour" if number % 10 == 9 else ["classic", "duel"][number % 2]
	@warning_ignore("integer_division")
	var locale: String = "tr" if (number / 2) % 2 == 0 else "en"
	var seed: String = ("reflex-short:%d" % number).sha256_text().substr(0, 32)
	var picked: PackedStringArray = [EASY[number % EASY.size()]]
	for offset: int in 7:
		var game: String = GAMES[(number * 4 + offset) % GAMES.size()]
		if game not in picked:
			picked.append(game)
	return {"number": number, "template": template, "locale": locale, "seed": seed,
		"classic_seed": seed.substr(0, 8).hex_to_int() % 100000, "games": ",".join(picked),
		"rounds": 10 + seed.substr(8, 4).hex_to_int() % 15}


## `score` is what the recorded run really reached.
static func metadata(plan: Dictionary, score: int) -> Dictionary:
	var titles: Array = TITLES[plan.locale][plan.template]
	var title: String = titles[str(plan.seed).substr(12, 4).hex_to_int() % titles.size()]
	var body: String = "Reflex Rush: her tur bir saniye, tek hata oyunu bitirir.\nBu videoyu otomatik oyuncu oynadı." \
		if plan.locale == "tr" else "Reflex Rush: one second per round, one mistake ends the run.\nPlayed by an automated player."
	return {"title": (title % score if title.contains("%d") else title) + " #Shorts",
		"description": body + "\n\n" + STORES, "locale": plan.locale}


static func interval_seconds(per_day: int) -> int:
	@warning_ignore("integer_division")
	return 86400 / clampi(per_day, 1, 100)
