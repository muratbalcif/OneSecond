class_name SupportFaq
extends RefCounted

## OS-45 bundled Help & FAQ. Content lives in i18n/*.po (EN/TR), so it works offline and follows the app language.
## Keys: OS45_FAQ_CAT_<CATEGORY>, OS45_FAQ_<CATEGORY>_<n>_Q and _A.

const CATEGORIES: Dictionary = {
	"GETTING_STARTED": {"icon": "tutorial", "count": 3},
	"GAME_MODES": {"icon": "gamepad", "count": 3},
	"COMPETITION": {"icon": "target", "count": 3},
	"ACCOUNT": {"icon": "shield_check", "count": 3},
	"PURCHASES": {"icon": "restore", "count": 3},
	"REWARDS": {"icon": "bars_up", "count": 3},
	"TROUBLESHOOTING": {"icon": "info", "count": 3},
}


static func category_key(category: String) -> String:
	return "OS45_FAQ_CAT_" + category


static func entries(category: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for index: int in range(1, int(CATEGORIES[category]["count"]) + 1):
		out.append({"q": "OS45_FAQ_%s_%d_Q" % [category, index], "a": "OS45_FAQ_%s_%d_A" % [category, index]})
	return out


## Case-insensitive match over the translated question and answer (current locale).
static func search(query: String) -> Dictionary:
	var needle: String = query.strip_edges().to_lower()
	var out: Dictionary = {}
	for category: String in CATEGORIES:
		var hits: Array[Dictionary] = []
		for entry: Dictionary in entries(category):
			if needle.is_empty() or TranslationServer.translate(entry["q"]).to_lower().contains(needle) \
					or TranslationServer.translate(entry["a"]).to_lower().contains(needle) \
					or TranslationServer.translate(category_key(category)).to_lower().contains(needle):
				hits.append(entry)
		if not hits.is_empty():
			out[category] = hits
	return out
