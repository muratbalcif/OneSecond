extends SafeScreen

const MENU: String = "res://scenes/main_menu.tscn"
const TUTORIAL: String = "res://scenes/tutorial.tscn"

@export var route_when_ready: bool = true


func _ready() -> void:
	super()
	spacer()
	var brand := TextureRect.new()
	brand.texture = preload("res://assets/branding/wordmark.svg")
	brand.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	brand.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	brand.custom_minimum_size.y = 300
	brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(brand)
	spacer()
	if not route_when_ready:
		return
	# Debug APK only. Release and AAB exports omit res://bot, and this branch does not run there.
	if OS.is_debug_build() and ResourceLoader.exists("res://bot/phone_bot_plan.gd"):
		var bot: Script = load("res://bot/phone_bot_plan.gd")
		if bot.enabled():
			get_tree().change_scene_to_file.call_deferred("res://bot/phone_bot.tscn")
			return
	if not ResourceLoader.exists(MENU):
		label("STARTUP_UNAVAILABLE", DesignTokens.BODY, DesignTokens.ERROR)
		return
	if SaveService.store.onboarding_complete or not ResourceLoader.exists(TUTORIAL):
		SceneRouter.menu()
	else:
		SceneRouter.tutorial()
