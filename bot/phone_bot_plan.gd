class_name PhoneBotPlan
extends RefCounted

const CFG_PATH: String = "user://phone_bot.cfg"
const PROFILE_PATH: String = "user://phone_bot_profile.json"
## Round times of classic clips: five seconds opens every game, one second shows the fast ones.
const DURATIONS: Array[int] = [5000, 1000, 3000]
const STORES: String = "https://play.google.com/store/apps/details?id=com.mzglabs.reflexrush\nhttps://apps.apple.com/app/id6845730494"
const TITLES: Dictionary = {
	"tr": {
		"classic": ["{s} saniyelik %d tur. Sen kaç yaparsın?", "Tek hata, oyun biter: %d tur", "%d. turdan sonra yandı", "Her tur {s} saniye. Skor: %d"],
		"duel": ["Yapay zekâya karşı 10 tur: %d doğru", "10 turluk refleks düellosu: %d/10", "Bu düelloda %d doğru yeter mi?"],
		"tour": ["Reflex Rush'ın içine bak"],
	},
	"en": {
		"classic": ["%d rounds of {s} s each. Can you beat it?", "One mistake and it's over: %d rounds", "Out after round %d", "{s} s per round. Score: %d"],
		"duel": ["Ten rounds against the AI: %d correct", "Reflex duel: %d/10", "Are %d correct answers enough to win?"],
		"tour": ["A look inside Reflex Rush"],
	},
}

static var _ad_config: Resource


static func enabled() -> bool:
	return OS.is_debug_build() and bool(config().get_value("bot", "enabled", false))


static func available() -> bool:
	return OS.is_debug_build() and Engine.has_singleton("OneSecondPhoneBot")


## The button in Settings: plays and records without a pause and uploads nothing. The app starts again because the bot
## must have its own profile before any service loads.
static func switch(on: bool) -> void:
	if save_switch(on) == OK:
		Engine.get_singleton("OneSecondPhoneBot").call("restart")


static func save_switch(on: bool, path: String = CFG_PATH) -> Error:
	var file := ConfigFile.new()
	file.load(path) # keeps the YouTube settings tools/phone_bot.sh wrote
	file.set_value("bot", "enabled", on)
	file.set_value("bot", "continuous", on)
	return file.save(path)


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


## Every clip number has its own seed, round time and length, so no two videos are the same run. Most are classic runs
## over the whole catalog; duels are rare because their fixed catalog has only the older games.
static func for_clip(number: int) -> Dictionary:
	var template: String = "tour" if number % 10 == 9 else "duel" if number % 10 == 4 else "classic"
	@warning_ignore("integer_division")
	var locale: String = "tr" if (number / 2) % 2 == 0 else "en"
	var seed: String = ("reflex-short:%d" % number).sha256_text().substr(0, 32)
	return {"number": number, "template": template, "locale": locale, "seed": seed,
		"classic_seed": seed.substr(0, 8).hex_to_int() % 100000, "duration_ms": DURATIONS[number % DURATIONS.size()],
		"rounds": 12 + seed.substr(8, 4).hex_to_int() % 13}


## `score` is what the recorded run really reached.
static func metadata(plan: Dictionary, score: int) -> Dictionary:
	var titles: Array = TITLES[plan.locale][plan.template]
	var title: String = titles[str(plan.seed).substr(12, 4).hex_to_int() % titles.size()]
	@warning_ignore("integer_division")
	title = title.replace("{s}", str(int(plan.duration_ms) / 1000))
	var body: String = "Reflex Rush: kısa turlar, hızlı kararlar.\nBu videoyu otomatik oyuncu oynadı." \
		if plan.locale == "tr" else "Reflex Rush: short rounds, quick decisions.\nPlayed by an automated player."
	return {"title": (title % score if title.contains("%d") else title) + " #Shorts",
		"description": body + "\n\n" + STORES, "locale": plan.locale}


static func interval_seconds(per_day: int) -> int:
	@warning_ignore("integer_division")
	return 86400 / clampi(per_day, 1, 100)
