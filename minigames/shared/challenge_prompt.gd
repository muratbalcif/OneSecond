class_name ChallengePrompt
extends RichTextLabel

const KEYWORDS := ["tap", "touch", "hold", "release", "swipe", "drag", "match", "choose", "wait",
	"same", "different", "odd", "opposite", "target", "find", "stop", "follow", "remember", "green", "blue", "red", "yellow", "circle", "square",
	"dokun", "tut", "bırak", "kaydır", "sürükle", "eşleştir", "seç", "bekle", "aynı", "farklı", "şekle",
	"ters", "hedefe", "bul", "durdur", "izle", "hatırla", "yeşil", "mavi", "kırmızı", "sarı", "daire", "kare"]
const VIOLET_ACTIONS := ["tap", "touch", "match", "dokun", "eşleştir"]
const TARGETS := ["green", "blue", "red", "yellow", "circle", "square", "yeşil", "mavi", "kırmızı", "sarı", "daire", "kare"]

var instruction_text: String
var _source: String
var _translate: bool


static func mount(host: Control, key: String) -> ChallengePrompt:
	var prompt := ChallengePrompt.new()
	prompt.configure()
	host.add_child(prompt)
	prompt.anchor_right = 1.0
	prompt.anchor_bottom = 0.22
	prompt.show_instruction(key)
	return prompt


func configure() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	scroll_active = false
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_theme_font_size_override("normal_font_size", ArenaPremiumTheme.px(31 * ArenaPremiumTheme.game_scale))
	add_theme_color_override("default_color", DesignTokens.TEXT_PRIMARY)
	resized.connect(_fit_font)


func show_instruction(source: String, translate: bool = true) -> void:
	_source = source
	_translate = translate
	_rebuild()


## Long translations shrink to fit the fixed prompt box instead of being clipped.
func _fit_font() -> void:
	var font_size: int = ArenaPremiumTheme.px(31 * ArenaPremiumTheme.game_scale)
	var smallest: int = ArenaPremiumTheme.px(18)
	add_theme_font_size_override("normal_font_size", font_size)
	if size.y <= 0.0:
		return
	while font_size > smallest and get_content_height() > size.y:
		font_size -= 1
		add_theme_font_size_override("normal_font_size", font_size)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_rebuild()


func _rebuild() -> void:
	instruction_text = TranslationServer.translate(_source) if _translate else _source
	accessibility_name = instruction_text
	clear()
	var words: PackedStringArray = instruction_text.split(" ")
	for index: int in words.size():
		if index > 0:
			add_text(" ")
		var word: String = words[index]
		var key: String = word.to_lower().strip_edges().strip_escapes()
		key = key.trim_suffix(".").trim_suffix("!").trim_suffix(",").trim_suffix("?")
		if key in KEYWORDS:
			push_color(Color("#C69BFF") if key in TARGETS or key in VIOLET_ACTIONS else Color("#36DDE8"))
			add_text(word)
			pop()
		else:
			add_text(word)
	_fit_font.call_deferred()
