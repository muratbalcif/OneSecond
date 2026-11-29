extends SafeScreen

const TITLES: Array[String] = ["TUTORIAL_CHALLENGE", "TUTORIAL_DURATION", "TUTORIAL_RECORD"]
const BODIES: Array[String] = ["TUTORIAL_CHALLENGE_BODY", "TUTORIAL_DURATION_BODY", "TUTORIAL_RECORD_BODY"]
const ICONS: Array[StringName] = [&"play", &"timer", &"trophy"]

var _page: int = 0
var _art: TextureRect
var _title: Label
var _body: Label
var _number: Label
var _advance: Button


func _ready() -> void:
	super()
	var header := HBoxContainer.new()
	content.add_child(header)
	var brand := TextureRect.new()
	brand.texture = preload("res://assets/branding/wordmark_compact.svg")
	brand.custom_minimum_size = Vector2(272, 82)
	brand.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	brand.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(brand)
	var skip: Button = button("SKIP", _finish)
	skip.reparent(header, false)
	spacer()
	var card := PanelContainer.new()
	card.theme_type_variation = &"StatCard"
	content.add_child(card)
	_art = TextureRect.new()
	_art.custom_minimum_size.y = 300
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(_art)
	_number = label("", DesignTokens.CAPTION, DesignTokens.ACCENT)
	_title = label("", DesignTokens.TITLE)
	_body = label("", DesignTokens.BODY, DesignTokens.TEXT_SECONDARY)
	spacer()
	_advance = button("NEXT", _next, true)
	_update_page()


func _update_page() -> void:
	_art.texture = ArcadeIcons.texture(ICONS[_page])
	_title.text = TITLES[_page]
	_body.text = BODIES[_page]
	_number.text = "%02d / 03" % (_page + 1)
	_advance.text = "GET_STARTED" if _page == TITLES.size() - 1 else "NEXT"


func _next() -> void:
	if _page == TITLES.size() - 1:
		_finish()
		return
	_page += 1
	_update_page()


func _finish() -> void:
	SettingsService.complete_onboarding()
	SceneRouter.menu()


func handle_back() -> void:
	_finish()
