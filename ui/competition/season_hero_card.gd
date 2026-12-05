class_name SeasonHeroCard
extends GradientCard

## Arena hero: golden trophy on a purple pedestal + real season copy. States: loading, live season,
## no active season / unavailable, signed out. Never shows LIVE or a countdown without backend data.

signal explore_pressed

var state: StringName = &"loading"
var trophy: IllustratedIcon
var _title: Label
var _live: StatusPill
var _description: Label
var _time_row: HBoxContainer
var _remaining: Label
var _cta: NeonButton
var _copy: VBoxContainer
var _skeleton: VBoxContainer
var _skeleton_tween: Tween


func _init() -> void:
	super(ArenaPremiumTheme.hero_purple(), Vector4(4, 10, 12, 10))
	name = "SeasonHeroCard"
	custom_minimum_size.y = ArenaPremiumTheme.px(150)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", ArenaPremiumTheme.px(8))
	content.add_child(row)
	trophy = IllustratedIcon.new("season_trophy", 132, {}, 1.06)
	trophy.size_flags_vertical = Control.SIZE_EXPAND_FILL
	trophy.custom_minimum_size = Vector2(ArenaPremiumTheme.px(120), ArenaPremiumTheme.px(132))
	row.add_child(trophy)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_stretch_ratio = 0.66
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", ArenaPremiumTheme.px(7))
	row.add_child(column)
	_copy = VBoxContainer.new()
	_copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_copy.add_theme_constant_override("separation", ArenaPremiumTheme.px(5))
	column.add_child(_copy)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", ArenaPremiumTheme.px(8))
	_copy.add_child(heading)
	_title = Label.new()
	_title.name = "SeasonTitle"
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(ArenaPremiumTheme.FONT_HERO_TITLE))
	_title.add_theme_color_override("font_color", ArenaPremiumTheme.TEXT)
	heading.add_child(_title)
	_live = StatusPill.new("OS30_LIVE", Color("#3A1C6E"), Color("#C77DFF"), Color("#E9D5FF"), 11.5)
	_live.name = "LiveBadge"
	heading.add_child(_live)
	_description = ArenaPremiumTheme.label(self, "", ArenaPremiumTheme.FONT_BODY, Color("#E4E0F7"))
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.max_lines_visible = 2
	_description.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_copy.add_child(_description)
	_time_row = HBoxContainer.new()
	_time_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_time_row.add_theme_constant_override("separation", ArenaPremiumTheme.px(5))
	_copy.add_child(_time_row)
	_time_row.add_child(ArenaPremiumTheme.icon("calendar_small", 14))
	_remaining = ArenaPremiumTheme.label(self, "", ArenaPremiumTheme.FONT_META + 0.5, Color("#D7D2F0"))
	_time_row.add_child(_remaining)
	_skeleton = VBoxContainer.new()
	_skeleton.name = "Skeleton"
	_skeleton.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skeleton.add_theme_constant_override("separation", ArenaPremiumTheme.px(8))
	column.add_child(_skeleton)
	for width: float in [0.55, 0.9, 0.7, 0.45]:
		var bar := Panel.new()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.custom_minimum_size = Vector2(0, ArenaPremiumTheme.px(12 if width == 0.55 else 9))
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_stretch_ratio = width
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#3A2D6B", 0.75)
		style.set_corner_radius_all(ArenaPremiumTheme.px(5))
		bar.add_theme_stylebox_override("panel", style)
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(bar)
		var rest := Control.new()
		rest.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rest.size_flags_stretch_ratio = 1.0 - width
		line.add_child(rest)
		_skeleton.add_child(line)
	_cta = NeonButton.new("ARENA_EXPLORE_SEASON", ArenaPremiumTheme.purple_button(), 38)
	_cta.name = "ExploreSeason"
	_cta.icon = ArenaPremiumTheme.texture("chevron_right")
	_cta.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cta.set_ink(ArenaPremiumTheme.TEXT)
	_cta.pressed.connect(func() -> void: explore_pressed.emit())
	column.add_child(_cta)


func _ready() -> void:
	_title.add_theme_font_override("font", ArenaPremiumTheme.font(self, 1.0))
	trophy.pulse()
	show_loading()


func _exit_tree() -> void:
	if _skeleton_tween != null:
		_skeleton_tween.kill()


func show_loading() -> void:
	state = &"loading"
	_copy.visible = false
	_skeleton.visible = true
	_cta.disabled = true
	_cta.text = "ARENA_SEASON_LOADING"
	trophy.modulate = Color(1, 1, 1, 0.75)
	if _skeleton_tween == null and is_inside_tree() and not ArenaPremiumTheme.reduced_motion():
		_skeleton_tween = create_tween().set_loops()
		_skeleton_tween.tween_property(_skeleton, "modulate:a", 0.45, 0.6)
		_skeleton_tween.tween_property(_skeleton, "modulate:a", 1.0, 0.6)


func _show_copy(title: String, description: String, live: bool, remaining: String, cta_key: String) -> void:
	if _skeleton_tween != null:
		_skeleton_tween.kill()
		_skeleton_tween = null
	_skeleton.visible = false
	_skeleton.modulate.a = 1.0
	_copy.visible = true
	trophy.modulate = Color.WHITE
	_title.text = title
	_live.visible = live
	_description.text = description
	_description.visible = not description.is_empty()
	_remaining.text = remaining
	_time_row.visible = not remaining.is_empty()
	_cta.text = cta_key
	_cta.disabled = false


## No live season data: keeps the illustration, never claims LIVE or a countdown.
func show_unavailable(message_key: String) -> void:
	state = &"unavailable"
	var title: String = "OS24_NO_ACTIVE" if message_key == "OS24_NO_ACTIVE" else "OS24_SEASONS_TITLE"
	var description: String = "OS30_SEASON_SOON_DESC" if message_key == "OS24_NO_ACTIVE" else message_key
	_show_copy(title, description, false, "", "ARENA_EXPLORE_SEASON")


## Online services unreachable or not configured: same art, a Refresh action instead of an empty card.
func show_offline() -> void:
	state = &"offline"
	_show_copy("OS24_SEASONS_TITLE", "OS19_ONLINE_UNAVAILABLE", false, "", "OS10_REFRESH")


func show_signed_out() -> void:
	state = &"signed_out"
	_show_copy("OS24_SEASONS_TITLE", "OS30_SEASON_SIGN_IN_DESC", false, "", "OS28_SIGN_IN")


func apply_season(season: Dictionary, rating: Dictionary = {}) -> void:
	state = &"season"
	var number: int = int(season.get("season_number", season.get("number", 0)))
	var status: String = str(season.get("status", ""))
	var live: bool = status == "ACTIVE"
	var title: String = tr("OS30_SEASON_NAME") % number if number > 0 else str(season.get("title_key", "OS24_SEASONS_TITLE"))
	var remaining: String = ""
	var left: Variant = season.get("remaining_ms")
	if live and (left is int or left is float) and int(left) > 0:
		var hours: int = int(left) / 3_600_000
		remaining = tr("OS30_REMAINING") % [hours / 24, hours % 24]
	elif status == "FINALIZING":
		remaining = tr("OS24_FINALIZING")
	var description: String = "OS30_SEASON_DESC"
	if not rating.is_empty() and rating.has("current_league"):
		var league: String = str(rating.get("current_league", "bronze"))
		description = tr("ARENA_CURRENT_LEAGUE") % tr("OS20_LEAGUE_%s" % league.to_upper()) + "\n" \
			+ tr("ARENA_LEAGUE_POINTS") % int(rating.get("current_rating", rating.get("rating_points", 0)))
	_show_copy(title, description, live, remaining, "ARENA_EXPLORE_SEASON")


func is_live() -> bool:
	return _live.visible and state == &"season"


func cta() -> NeonButton:
	return _cta
