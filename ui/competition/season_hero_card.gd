class_name SeasonHeroCard
extends PanelContainer

signal explore_pressed

var _season_label: Label
var _title: Label
var _remaining: Label
var _league_label: Label
var _rp_label: Label
var _next_label: Label
var _progress_meta: Label
var _progress: ArenaProgressBar
var _badge: RankedLeagueBadge
var _cta: Button
var _loading: bool = true


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_contents = true
	custom_minimum_size.y = 520
	add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		ArenaDesignTokens.SEASON_GRAD_MID, ArenaDesignTokens.SEASON_BORDER, ArenaDesignTokens.RADIUS_XL,
		ArenaDesignTokens.CARD_PADDING, ArenaDesignTokens.SEASON_GLOW, 28))
	var wash := ColorRect.new()
	wash.color = Color(ArenaDesignTokens.SEASON_GRAD_START, 0.55)
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wash)
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wash.anchor_left = 0.55
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_MD)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_MD)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_SM)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(left)
	_season_label = Label.new()
	_season_label.text = "ARENA_SEASON_LOADING"
	_season_label.add_theme_font_size_override("font_size", ArenaDesignTokens.STATUS_TEXT)
	_season_label.add_theme_color_override("font_color", ArenaDesignTokens.SEASON_LABEL)
	_season_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(_season_label)
	_title = Label.new()
	_title.text = "OS24_SEASONS_TITLE"
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.add_theme_font_override("font", ArenaDesignTokens.bold(_title, 1.0))
	_title.add_theme_font_size_override("font_size", ArenaDesignTokens.HERO_TITLE)
	_title.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_PRIMARY)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(_title)
	_remaining = Label.new()
	_remaining.text = "ARENA_SEASON_LOADING"
	_remaining.add_theme_font_size_override("font_size", ArenaDesignTokens.CARD_DESCRIPTION)
	_remaining.add_theme_color_override("font_color", ArenaDesignTokens.SEASON_BODY)
	_remaining.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(_remaining)
	_badge = RankedLeagueBadge.new()
	_badge.league_id = "bronze"
	_badge.custom_minimum_size = Vector2(ArenaDesignTokens.LEAGUE_BADGE_SIZE, ArenaDesignTokens.LEAGUE_BADGE_SIZE)
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_badge)
	var divider := ColorRect.new()
	divider.color = ArenaDesignTokens.SEASON_DIVIDER
	divider.custom_minimum_size.y = 2
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(divider)
	_league_label = Label.new()
	_league_label.text = "—"
	_league_label.add_theme_font_size_override("font_size", ArenaDesignTokens.BODY_TEXT)
	_league_label.add_theme_color_override("font_color", ArenaDesignTokens.WARNING)
	_league_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_league_label)
	_rp_label = Label.new()
	_rp_label.text = "—"
	_rp_label.add_theme_font_override("font", ArenaDesignTokens.bold(_rp_label))
	_rp_label.add_theme_font_size_override("font_size", ArenaDesignTokens.SECTION_TITLE)
	_rp_label.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_PRIMARY)
	_rp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_rp_label)
	_progress = ArenaProgressBar.new()
	root.add_child(_progress)
	var meta := HBoxContainer.new()
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(meta)
	_next_label = Label.new()
	_next_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next_label.add_theme_font_size_override("font_size", ArenaDesignTokens.STATUS_TEXT)
	_next_label.add_theme_color_override("font_color", ArenaDesignTokens.SEASON_BODY)
	_next_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta.add_child(_next_label)
	_progress_meta = Label.new()
	_progress_meta.add_theme_font_size_override("font_size", ArenaDesignTokens.STATUS_TEXT)
	_progress_meta.add_theme_color_override("font_color", ArenaDesignTokens.SEASON_BODY)
	_progress_meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta.add_child(_progress_meta)
	_cta = Button.new()
	_cta.text = "ARENA_EXPLORE_SEASON"
	_cta.custom_minimum_size.y = ArenaDesignTokens.BUTTON_HEIGHT
	_cta.add_theme_font_override("font", ArenaDesignTokens.bold(_cta))
	_cta.add_theme_font_size_override("font_size", ArenaDesignTokens.BUTTON_TEXT)
	_style_cta()
	_cta.pressed.connect(func() -> void: explore_pressed.emit())
	root.add_child(_cta)
	show_loading()


func show_loading() -> void:
	_loading = true
	_season_label.text = "ARENA_SEASON_LOADING"
	_title.text = "OS24_SEASONS_TITLE"
	_remaining.text = "…"
	_league_label.text = "—"
	_rp_label.text = "—"
	_next_label.text = ""
	_progress_meta.text = ""
	_progress.visible = true
	_progress.configure(0, 1, false)
	_badge.modulate = Color(1, 1, 1, 0.35)
	_cta.disabled = true


func show_unavailable(message_key: String) -> void:
	_loading = false
	_season_label.text = "OS24_SEASONS_TITLE"
	_title.text = message_key
	_remaining.text = ""
	_league_label.text = ""
	_rp_label.text = ""
	_next_label.text = ""
	_progress_meta.text = ""
	_progress.visible = false
	_badge.modulate = Color(1, 1, 1, 0.35)
	_cta.disabled = false


func apply_season(season: Dictionary, rating: Dictionary = {}) -> void:
	_loading = false
	_cta.disabled = false
	_badge.modulate = Color.WHITE
	var number: int = int(season.get("season_number", season.get("number", 0)))
	_season_label.text = tr("ARENA_SEASON_NUMBER") % number if number > 0 else "OS24_SEASONS_TITLE"
	_title.text = str(season.get("title_key", "OS24_SEASON_TITLE_01"))
	var remaining: Variant = season.get("remaining_ms")
	if remaining is int and int(remaining) > 0 and str(season.get("status", "")) == "ACTIVE":
		var hours: int = int(remaining) / 3_600_000
		var days: int = hours / 24
		hours = hours % 24
		_remaining.text = tr("OS24_REMAINING_DAYS") % [days, hours]
	elif str(season.get("status", "")) == "FINALIZING":
		_remaining.text = "OS24_FINALIZING"
	else:
		_remaining.text = str(season.get("status", ""))
	if rating.is_empty():
		_league_label.text = ""
		_rp_label.text = ""
		_next_label.text = ""
		_progress_meta.text = ""
		_progress.visible = false
		return
	var league: String = str(rating.get("current_league", "bronze"))
	_badge.league_id = league
	_league_label.text = tr("ARENA_CURRENT_LEAGUE") % tr("OS20_LEAGUE_%s" % league.to_upper())
	_league_label.add_theme_color_override("font_color", ArenaDesignTokens.league_color(league))
	var rp: int = int(rating.get("current_rating", rating.get("rating_points", 0)))
	_rp_label.text = tr("ARENA_LEAGUE_POINTS") % rp
	var has_progress: bool = rating.has("progress_earned") and rating.has("progress_required")
	_progress.visible = has_progress
	if has_progress:
		var earned: int = int(rating.get("progress_earned", 0))
		var required: int = maxi(1, int(rating.get("progress_required", 1)))
		_progress.configure(earned, required, true)
		_progress_meta.text = "%d / %d" % [earned, required]
	else:
		_progress_meta.text = ""
	var next_league: Variant = rating.get("next_league")
	if next_league is String and not str(next_league).is_empty():
		_next_label.text = tr("ARENA_NEXT_LEAGUE") % tr("OS20_LEAGUE_%s" % str(next_league).to_upper())
	elif rating.has("current_league"):
		_next_label.text = "OS20_MAX_LEAGUE"
	else:
		_next_label.text = ""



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
		fill.set_content_margin_all(18)
		_cta.add_theme_stylebox_override(state, fill)
	for state: String in ["", "_hover", "_pressed", "_focus", "_hover_pressed", "_disabled"]:
		_cta.add_theme_color_override("font%s_color" % state, ArenaDesignTokens.TEXT_ON_PRIMARY)
