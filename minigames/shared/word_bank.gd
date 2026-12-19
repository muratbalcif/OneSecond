class_name WordBank
extends RefCounted

## Words for the language games, stored in capitals so Turkish İ/I never goes through case conversion.
## `spell`: no other word appears when one letter changes or two neighbours swap (checked against a dictionary).
## `scramble`: no anagrams. `groups`: no word fits two groups. `opposites`: each word has one opposite in the list.
const WORDS: Dictionary = {
	"en": {
		"letters": "ABCDEFGHIKLMNOPRSTUVWY",
		"spell": ["DOLPHIN", "GIRAFFE", "ELEPHANT", "APRICOT", "COCONUT", "AVOCADO", "AIRPLANE", "AMBULANCE", "SUBMARINE",
			"WARDROBE", "MOUNTAIN", "STOMACH", "EYEBROW", "GUITAR", "UMBRELLA", "BALLOON", "SANDWICH", "CHOCOLATE",
			"KANGAROO", "LIBRARY", "HOSPITAL"],
		"scramble4": ["FROG", "MILK", "BOOK", "JUMP", "FISH", "DUCK", "CORN", "GIFT", "KITE", "BABY"],
		"scramble5": ["TIGER", "HOUSE", "PIANO", "MUSIC", "HAPPY", "PIZZA", "QUEEN", "JUICE", "SUGAR", "CANDY", "PUPPY", "HONEY", "TRUCK"],
		"groups": [
			["TIGER", "HORSE", "RABBIT", "MONKEY", "DOLPHIN", "GIRAFFE", "SPIDER"],
			["BANANA", "CHERRY", "APPLE", "GRAPES", "COCONUT", "PEACH", "LEMON"],
			["JACKET", "SWEATER", "GLOVES", "SOCKS", "SHIRT", "SCARF"],
			["BICYCLE", "TRACTOR", "AIRPLANE", "TRAIN", "TRUCK", "FERRY"],
			["TABLE", "CHAIR", "PILLOW", "CURTAIN", "WARDROBE", "SOFA"],
			["FINGER", "ELBOW", "SHOULDER", "STOMACH", "ANKLE", "KNEE"],
			["GUITAR", "VIOLIN", "TRUMPET", "PIANO", "DRUMS", "FLUTE"],
		],
		"opposites": [["HOT", "COLD"], ["BIG", "SMALL"], ["FAST", "SLOW"], ["DAY", "NIGHT"], ["UP", "DOWN"], ["OPEN", "CLOSED"],
			["FULL", "EMPTY"], ["NEW", "OLD"], ["HAPPY", "SAD"], ["BRIGHT", "DARK"], ["WET", "DRY"], ["LOUD", "QUIET"],
			["EARLY", "LATE"], ["STRONG", "WEAK"], ["CLEAN", "DIRTY"], ["FIRST", "LAST"], ["LEFT", "RIGHT"], ["WIN", "LOSE"],
			["NEAR", "FAR"], ["THICK", "THIN"], ["RICH", "POOR"]],
	},
	"tr": {
		"letters": "ABCÇDEFGĞHIİKLMNOÖPRSŞTUÜVYZ",
		"spell": ["KELEBEK", "PORTAKAL", "BİSİKLET", "SANDALYE", "PANTOLON", "ELDİVEN", "KARINCA", "MANDALİNA", "TRAKTÖR",
			"ŞEMSİYE", "TELEFON", "ÖĞRETMEN", "ŞEFTALİ", "ZÜRAFA", "BUZDOLABI", "ÇİKOLATA", "KÜTÜPHANE", "PATLICAN",
			"AMBULANS", "HELİKOPTER", "KAPLUMBAĞA"],
		"scramble4": ["KEDİ", "KUZU", "GEMİ", "OKUL", "KAPI", "AYVA"],
		"scramble5": ["ÇİÇEK", "MUTLU", "KÖFTE", "GÜNEŞ", "ROBOT", "PİZZA", "LİMON", "KÖPEK", "MÜZİK", "HAVLU", "TAVUK", "ZEBRA",
			"ÖRDEK", "ŞAPKA", "YÜZÜK"],
		"groups": [
			["KAPLAN", "ZÜRAFA", "MAYMUN", "TAVŞAN", "KELEBEK", "YUNUS", "KARINCA"],
			["PORTAKAL", "KİRAZ", "ÇİLEK", "KARPUZ", "ŞEFTALİ", "ÜZÜM", "ARMUT"],
			["CEKET", "PANTOLON", "KAZAK", "ELDİVEN", "GÖMLEK", "ÇORAP"],
			["BİSİKLET", "OTOBÜS", "UÇAK", "KAMYON", "TRAKTÖR", "VAPUR"],
			["MASA", "SANDALYE", "YASTIK", "DOLAP", "KOLTUK", "PERDE"],
			["PARMAK", "DİRSEK", "OMUZ", "BURUN", "KULAK", "AYAK"],
			["GİTAR", "KEMAN", "PİYANO", "DAVUL", "FLÜT", "TROMPET"],
		],
		"opposites": [["SICAK", "SOĞUK"], ["BÜYÜK", "KÜÇÜK"], ["HIZLI", "YAVAŞ"], ["GÜNDÜZ", "GECE"], ["YUKARI", "AŞAĞI"],
			["AÇIK", "KAPALI"], ["DOLU", "BOŞ"], ["YENİ", "ESKİ"], ["MUTLU", "ÜZGÜN"], ["AYDINLIK", "KARANLIK"], ["ISLAK", "KURU"],
			["GÜRÜLTÜLÜ", "SESSİZ"], ["ERKEN", "GEÇ"], ["GÜÇLÜ", "ZAYIF"], ["TEMİZ", "KİRLİ"], ["İLK", "SON"], ["SAĞ", "SOL"],
			["UZAK", "YAKIN"], ["KALIN", "İNCE"], ["ZENGİN", "FAKİR"], ["KOLAY", "ZOR"]],
	},
}


static func language() -> String:
	return "tr" if TranslationServer.get_locale().begins_with("tr") else "en"


static func list(key: String, locale: String) -> Array:
	return WORDS[locale][key]


## Swaps two different neighbouring letters after the first one.
static func misspell(word: String, rng: RandomNumberGenerator) -> String:
	var places: Array[int] = []
	for index: int in range(1, word.length() - 1):
		if word[index] != word[index + 1]:
			places.append(index)
	var at: int = places[rng.randi_range(0, places.size() - 1)]
	return word.substr(0, at) + word[at + 1] + word[at] + word.substr(at + 2)
