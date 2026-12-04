class_name LeaderboardEmptyState
extends VBoxContainer

signal action_pressed

var _title: Label
var _body: Label
var _cta: Button
var action_key: String = ""


func _ready() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", ArenaDesignTokens.SPACE_MD)
	var icon := TextureRect.new()
	icon.texture = ArcadeIcons.texture(&"trophy")
	icon.custom_minimum_size = Vector2(96, 96)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.modulate = ArenaDesignTokens.PRIMARY_LIGHT
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(icon)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.add_theme_font_override("font", ArenaDesignTokens.bold(_title))
	_title.add_theme_font_size_override("font_size", ArenaDesignTokens.EMPTY_TITLE)
	_title.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_PRIMARY)
	add_child(_title)
	_body = Label.new()
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_font_size_override("font_size", ArenaDesignTokens.EMPTY_DESCRIPTION)
	_body.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_SECONDARY)
	add_child(_body)
	_cta = Button.new()
	_cta.visible = false
	_cta.custom_minimum_size = Vector2(0, ArenaDesignTokens.BUTTON_HEIGHT)
	_cta.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_cta.add_theme_font_override("font", ArenaDesignTokens.bold(_cta))
	_cta.add_theme_font_size_override("font_size", ArenaDesignTokens.BUTTON_TEXT)
	_style_cta()
	_cta.pressed.connect(func() -> void: action_pressed.emit())
	add_child(_cta)


func show_message(title_key: String, body_key: String, cta_key: String = "") -> void:
	visible = true
	action_key = cta_key
	_title.text = title_key
	_body.text = body_key
	_body.visible = not body_key.is_empty()
	_cta.visible = not cta_key.is_empty()
	_cta.text = cta_key
	_cta.disabled = cta_key.is_empty()


func hide_message() -> void:
	visible = false
	action_key = ""


func _style_cta() -> void:
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"]:
		var fill := StyleBoxFlat.new()
		match state:
			&"hover", &"focus":
				fill.bg_color = ArenaDesignTokens.PRIMARY_HOVER
			&"pressed", &"hover_pressed":
				fill.bg_color = ArenaDesignTokens.PRIMARY_PRESSED
			&"disabled":
				fill.bg_color = ArenaDesignTokens.PRIMARY_DARK
			_:
				fill.bg_color = ArenaDesignTokens.PRIMARY
		fill.set_corner_radius_all(ArenaDesignTokens.RADIUS_MD)
		fill.set_content_margin_all(20)
		_cta.add_theme_stylebox_override(state, fill)
	for state: String in ["", "_hover", "_pressed", "_focus", "_hover_pressed", "_disabled"]:
		_cta.add_theme_color_override("font%s_color" % state, ArenaDesignTokens.TEXT_ON_PRIMARY)
