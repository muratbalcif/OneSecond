class_name ArenaPremiumTheme
extends RefCounted

## OS-30 premium neon language for Arena and Player Progression.
## Sizes are written in logical phone units (390-wide design) and scaled to the 1080 canvas by `px()`.

const UNIT: float = 1080.0 / 390.0

const BG: Color = Color("#090C1D")
const BG_2: Color = Color("#10132A")
const BG_GRADIENT_END: Color = Color("#171331")
const NAV: Color = Color("#101327")

const CARD: Color = Color("#15192F")
const CARD_ELEVATED: Color = Color("#1C2140")
const SURFACE_PURPLE: Color = Color("#24163F")
const SURFACE_CYAN: Color = Color("#102D36")
const SURFACE_GREEN: Color = Color("#102D2B")

const TEXT: Color = Color("#F8FAFF")
const TEXT_SECONDARY: Color = Color("#C2C9E2")
const TEXT_MUTED: Color = Color("#8791B2")

const CYAN: Color = Color("#22E6EF")
const MINT: Color = Color("#21F2CC")
const PURPLE: Color = Color("#8B42FF")
const PURPLE_LIGHT: Color = Color("#B879FF")
const MAGENTA: Color = Color("#D946EF")
const BLUE: Color = Color("#478BFF")
const PINK: Color = Color("#F052C6")
const GOLD: Color = Color("#FFD34D")
const GOLD_HIGHLIGHT: Color = Color("#FFF2A1")
const SILVER: Color = Color("#C5D0E8")
const BRONZE: Color = Color("#CD8B52")

const BORDER: Color = Color("#343B61")
const BORDER_PURPLE: Color = Color("#8B42FF")
const BORDER_CYAN: Color = Color("#27DDEB")
const BORDER_GREEN: Color = Color("#30E8C4")
const BORDER_GOLD: Color = Color("#E9B94A")

## OS-31/OS-32 settings controls.
const TOGGLE_ON: Color = Color("#30D982")
const TOGGLE_OFF: Color = Color("#343B52")
const DIVIDER: Color = Color("#2A3058")
const SUCCESS: Color = Color("#30D982")
const WARNING: Color = Color("#FBBF24")
const DANGER: Color = Color("#FB527D")
const SETTINGS_ASSET_DIR: String = "res://assets/settings/"
const PROFILE_ASSET_DIR: String = "res://assets/profile/"
const CUSTOMIZE_ASSET_DIR: String = "res://assets/customize/"
## OS-33 Player Profile and Customize art; tests assert they all load.
const PROFILE_ASSETS: Array[String] = ["crown_hero", "hooded_avatar", "avatar_frame_hex", "avatar_inner_hex",
	"stats_blue", "palette_gold", "gear_mint", "trophy_gold", "target_pink", "bolt_yellow", "star_gold",
	"medal_gold", "stats_header", "pencil", "settings_button", "badge_frame", "badge_frame_locked", "ach_star",
	"ach_bolt", "ach_target", "ach_trophy", "ach_compass", "ach_stopwatch", "ach_calendar", "ach_shield",
	"ach_crown", "ach_flame", "ach_lock"]
const CUSTOMIZE_ASSETS: Array[String] = ["palette_hero", "cat_all", "cat_themes", "cat_shapes", "cat_effects",
	"cat_sounds", "cat_avatars", "cat_frames", "cat_titles", "cat_badges", "cat_bundles", "preview_eye", "cart", "check",
	"equipped_check", "plus", "item_lock", "sc_coin", "sc_hero"]
const HOME_ASSET_DIR: String = "res://assets/home/"
## OS-35 Home art; tests assert they all load.
const HOME_ASSETS: Array[String] = ["home_controller", "home_target", "home_calendar", "home_gift", "home_flame",
	"home_flame_off", "home_logo_glow", "home_chevron", "home_arrow", "logo", "coin", "avatar_ring"]
const CHALLENGE_ASSET_DIR: String = "res://assets/challenges/"
## OS-36 Daily / Weekly Challenge art; tests assert they all load.
const CHALLENGE_ASSETS: Array[String] = ["ch_calendar_hero", "ch_trophy_hero", "ch_target", "ch_target_gold",
	"ch_infinity", "ch_clock", "ch_play", "ch_check"]
const AI_BATTLE_ASSET_DIR: String = "res://assets/ai_battle/"
## OS-37 AI Battle / matchmaking art (five distinct bots, hero robot, icons); tests assert they all load.
const AI_BATTLE_ASSETS: Array[String] = ["bot_pixel", "bot_nova", "bot_cyber", "bot_phantom", "bot_omega",
	"hero_robot", "ic_swords", "ic_users", "ic_wifi", "ic_shield", "ic_bolt", "ic_flame", "ic_crown", "ic_skull",
	"ic_timer", "ic_bars", "ic_check", "ic_robot", "ic_search"]
const RANKED_ASSET_DIR: String = "res://assets/ranked/"
const LEAGUE_ASSET_DIR: String = "res://assets/ranked/leagues/"
## OS-34 Seasons and Ranked Play art; tests assert they all load.
const RANKED_ASSETS: Array[String] = ["laurel_trophy", "laurel_target", "crown_purple", "calendar_hero",
	"calendar_empty", "rk_trophy_gold", "reward_star", "rk_reward_chest", "history_chart", "controller_mint",
	"controller_purple", "clock_purple", "rk_calendar_small", "trophy_purple", "play_dark", "rk_info", "sparkle", "horizon"]
## Server league ids in ladder order (backend/src/ranked/leagues.ts); each has its own badge art.
const LEAGUES: Array[String] = ["bronze", "silver", "gold", "platinum", "diamond", "master", "legend"]
const LEAGUE_COLORS: Dictionary[String, Color] = {"bronze": Color("#CD8B52"), "silver": Color("#C5D0E8"),
	"gold": Color("#FFD34D"), "platinum": Color("#5EEAD4"), "diamond": Color("#60A5FA"), "master": Color("#A855F7"),
	"legend": Color("#F43FBA")}
## Every settings icon/illustration; tests assert they all load.
const SETTINGS_ASSETS: Array[String] = ["gear_hero", "shield_hero", "gear", "gamepad", "speaker", "music",
	"vibration", "sparkles", "target", "stopwatch", "bars_up", "bar_chart", "player", "shield_check",
	"cloud_check", "globe", "restore", "lifebuoy", "docs", "envelope", "info", "lock", "key", "devices",
	"download", "trash", "logout", "bell", "hand", "motion", "contrast", "volume", "warning_sound", "practice",
	"tutorial", "privacy", "terms", "choices", "name_tag", "eye", "eye_off", "copy", "sync", "check_badge",
	"back", "chevron", "avatar_guest"]

## Gameplay typography (logical px on the 390-wide reference). The only place these sizes live:
## mini-games and the competitive HUD read them through `game_font()`, which scales once by UNIT.
const GAME_TYPE: Dictionary[String, float] = {
	"question": 26.0, "expression": 44.0, "sequence": 36.0, "answer": 30.0, "score": 34.0, "versus": 26.0,
	"name": 16.0, "round": 15.0, "timer": 19.0, "instruction": 19.0, "ai_badge": 13.0, "secondary": 14.0,
}
## Answer buttons: logical height, radius and grid gap.
const ANSWER_HEIGHT: float = 82.0
const ANSWER_RADIUS: float = 16.0
const ANSWER_GAP: float = 12.0
const GAME_BG: Color = Color("#0C1020")
const GAME_SURFACE: Color = Color("#191F33")
const GAME_ELEVATED: Color = Color("#20263D")
const GAME_CORRECT: Color = Color("#5EE8B1")
const GAME_INCORRECT: Color = Color("#F05276")
const GAME_TIMEOUT: Color = Color("#FCD34D")
const QUESTION_HIGHLIGHT: Color = Color("#B49AFF")

## Game Modes, Mode Detail and Pause redesign (OS-39). One palette and type scale for the three screens.
const GM_BG: Color = Color("#080C1C")
const GM_BG_2: Color = Color("#101429")
const GM_SURFACE: Color = Color("#151A30")
const GM_ELEVATED: Color = Color("#1C223B")
const GM_BORDER: Color = Color("#303955")
const GM_MINT: Color = Color("#25E8B5")
const GM_MINT_LIGHT: Color = Color("#64F5D0")
const GM_CYAN: Color = Color("#22E6EF")
const GM_PURPLE: Color = Color("#7954E8")
const GM_NEON_PURPLE: Color = Color("#A855F7")
const GM_PINK: Color = Color("#F43FC1")
const GM_TEXT: Color = Color("#F8FAFF")
const GM_TEXT_SECONDARY: Color = Color("#B8C0D9")
const GM_TEXT_MUTED: Color = Color("#7D88A8")
const GM_GOLD: Color = Color("#FCD34D")
const GM_ERROR: Color = Color("#F05276")
const GM_INK: Color = Color("#06231C")
## Logical px at 390 wide, scaled once by `px()`.
const GM_TYPE: Dictionary[String, float] = {
	"screen_title": 28.0, "hero_title": 36.0, "modal_title": 28.0, "card_title": 22.0, "description": 14.5,
	"hero_description": 15.5, "primary_button": 22.0, "secondary_button": 17.0, "stat_value": 24.0,
	"stat_label": 13.0, "duration": 18.0, "section": 18.0, "secondary": 14.0, "rule": 15.0,
}
const GM_PAD_H: float = 20.0
const GM_SECTION_GAP: float = 22.0
const GM_CARD_GAP: float = 12.0
const GM_CARD_PAD: float = 16.0
const GM_CARD_RADIUS: float = 20.0
const GM_MODAL_RADIUS: float = 26.0
const GM_PRIMARY_RADIUS: float = 30.0
const GM_PRIMARY_HEIGHT: float = 62.0
const GM_SECONDARY_HEIGHT: float = 50.0
const GAME_MODES_ASSET_DIR: String = "res://assets/game_modes/"
## Per-mode accent pairs (spec §4); icon_<id> and hero_<id> art lives in GAME_MODES_ASSET_DIR.
const GM_MODE_ACCENTS: Dictionary[StringName, Array] = {
	&"classic": [Color("#22E6EF"), Color("#7954E8")],
	&"survival": [Color("#F43F88"), Color("#F43FC1")],
	&"marathon": [Color("#329DFF"), Color("#22E6EF")],
	&"zen": [Color("#25E8B5"), Color("#00C9A7")],
	&"extreme": [Color("#FCD34D"), Color("#FF9F43")],
	&"category_master": [Color("#A855F7"), Color("#F43FC1")],
}


static func gm_font(role: String) -> int:
	return px(GM_TYPE[role])


static func gm_accents(mode: StringName) -> Array:
	return GM_MODE_ACCENTS.get(mode, [GM_CYAN, GM_PURPLE])


## Art from assets/game_modes (mode icons/heroes, rule glyphs, background); null when missing.
static func gm_texture(id: String) -> Texture2D:
	var path: String = GAME_MODES_ASSET_DIR + id + ".svg"
	return ResourceLoader.load(path) as Texture2D if ResourceLoader.exists(path) else null


## Dark card with a two-tone neon border: the shared surface of mode cards, rule cards and stat panels.
static func gm_card(accent: Color, secondary: Color, glow: float = 0.25, radius: float = GM_CARD_RADIUS) -> Dictionary:
	return {"radius": radius, "border_width": 1.2, "fill_a": Color("#171D36"), "fill_b": Color("#10142A"),
		"gradient_angle": 0.9, "border_a": accent, "border_b": secondary, "glow_color": Color(accent, glow),
		"glow_size": 6.0 if glow > 0.0 else 0.0, "inner_glow": 0.2, "spot_a": Color(accent, 0.12),
		"spot_a_geo": Vector3(0.08, 0.5, 0.5)}


static func gm_mint_button() -> Dictionary:
	return {"radius": GM_PRIMARY_RADIUS, "fill_a": Color("#3BF5C4"), "fill_b": Color("#1FD8B0"), "gradient_angle": 0.0,
		"border_a": Color("#B9FFEC"), "border_b": Color("#7CF7DA"), "glow_color": Color(GM_MINT, 0.45),
		"glow_size": 8.0, "top_highlight": 0.28}


static func gm_secondary_button() -> Dictionary:
	return {"radius": 18.0, "fill_a": GM_ELEVATED, "fill_b": GM_SURFACE, "gradient_angle": 0.0,
		"border_a": GM_BORDER, "border_b": GM_BORDER.lightened(0.1), "glow_color": Color.TRANSPARENT,
		"glow_size": 0.0, "top_highlight": 0.06, "inner_glow": 0.1}

## Logical sizes (see spec §3/§6).
const PAD_H: float = 12.0
const GAP: float = 11.0
const CARD_PAD: float = 14.0
const RADIUS_CARD: float = 15.0
const RADIUS_HERO: float = 18.0
const RADIUS_BUTTON: float = 26.0
const TOUCH_MIN: float = 44.0
const NAV_HEIGHT: float = 74.0

const FONT_ARENA_TITLE: float = 32.0
const FONT_SCREEN_TITLE: float = 24.0
const FONT_HERO_TITLE: float = 24.0
const FONT_PRIMARY_TITLE: float = 21.0
const FONT_GRID_TITLE: float = 16.0
const FONT_LIST_TITLE: float = 16.0
const FONT_BODY: float = 12.5
const FONT_META: float = 12.0
const FONT_NAV: float = 11.5

const ASSET_DIR: String = "res://assets/arena/"
## Every illustration the two screens need; tests assert they all load.
const ASSETS: Array[String] = ["season_trophy", "ranked_crown", "leaderboard_trophy", "duel_swords",
	"friends_group", "daily_calendar", "calendar_cyan", "weekly_calendar", "local_clipboard", "laurel",
	"helmet_avatar", "avatar_frame_octagon", "target_hero", "mission_target", "reward_chest", "profile_icon",
	"flame", "edit", "calendar_small", "arrow_right", "chevron_right", "play_solid"]

static var _fonts: Dictionary = {}


static func px(logical: float) -> int:
	return roundi(logical * UNIT)


static func game_font(role: String) -> int:
	return px(GAME_TYPE[role])


## Player's in-game text and button size (1.0-1.3). Only round content uses it: instructions and answer buttons,
## which shrink to their frame when a short screen has no room.
static var game_scale: float = 1.0


## Premium answer surface used by every choice mini-game (never the default Godot button look).
static func answer_style(border: Color = BORDER, fill: Color = GAME_SURFACE) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(maxi(2, px(1.5)))
	box.set_corner_radius_all(px(ANSWER_RADIUS))
	box.shadow_color = Color(0.0, 0.01, 0.05, 0.45)
	box.shadow_size = px(4)
	box.shadow_offset = Vector2(0.0, px(3))
	box.anti_aliasing = true
	return box


static func texture(id: String) -> Texture2D:
	var folder: String = ASSET_DIR
	if id in SETTINGS_ASSETS:
		folder = SETTINGS_ASSET_DIR
	elif id in PROFILE_ASSETS:
		folder = PROFILE_ASSET_DIR
	elif id in CUSTOMIZE_ASSETS:
		folder = CUSTOMIZE_ASSET_DIR
	elif id in RANKED_ASSETS:
		folder = RANKED_ASSET_DIR
	elif id in HOME_ASSETS:
		folder = HOME_ASSET_DIR
	elif id in CHALLENGE_ASSETS:
		folder = CHALLENGE_ASSET_DIR
	elif id in AI_BATTLE_ASSETS:
		folder = AI_BATTLE_ASSET_DIR
	var path: String = folder + id + ".svg"
	return ResourceLoader.load(path) as Texture2D if ResourceLoader.exists(path) else null


## League badge art for a server league id; unknown ids fall back to Bronze rather than inventing a league.
static func league_texture(league_id: String) -> Texture2D:
	var id: String = league_id if league_id in LEAGUES else "bronze"
	return ResourceLoader.load(LEAGUE_ASSET_DIR + id + ".svg") as Texture2D


static func league_color(league_id: String) -> Color:
	return LEAGUE_COLORS.get(league_id, BRONZE)


## Cached weight/italic variations of the theme font (Turkish glyphs come from the base font).
static func font(host: Control, weight: float = 0.6, italic: bool = false, condensed: bool = false) -> FontVariation:
	var key: String = "%.2f:%s:%s" % [weight, italic, condensed]
	if _fonts.has(key):
		return _fonts[key]
	var variation := FontVariation.new()
	variation.base_font = host.get_theme_default_font()
	variation.variation_embolden = weight
	if italic:
		variation.variation_transform = Transform2D(Vector2(1, 0), Vector2(-0.2, 1), Vector2.ZERO)
	if condensed:
		# Tighter tracking + slightly narrower glyphs so 2x2 tile titles fit EN/TR at the spec size.
		variation.variation_transform = Transform2D(Vector2(0.93, 0), Vector2(0, 1), Vector2.ZERO)
		variation.spacing_glyph = -2
	_fonts[key] = variation
	return variation


static func label(host: Control, text: String, logical_size: float, color: Color = TEXT,
		weight: float = 0.0) -> Label:
	var item := Label.new()
	item.text = text
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_theme_font_size_override("font_size", px(logical_size))
	item.add_theme_color_override("font_color", color)
	if weight > 0.0:
		item.add_theme_font_override("font", font(host, weight))
	return item


static func icon(id: String, logical_edge: float, tint: Color = Color.WHITE) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = "Icon_" + id
	rect.texture = texture(id)
	rect.custom_minimum_size = Vector2.ONE * px(logical_edge)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.modulate = tint
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func reduced_motion() -> bool:
	return SettingsService.reduced_motion


## Connectivity shown in the Arena header. Signed-out players are not "offline" (spec §8.1).
static func connectivity(is_configured: bool, state: int, signed_in: bool, code: String = "") -> StringName:
	if not is_configured:
		return &"offline"
	match state:
		OnlineService.State.CONNECTING, OnlineService.State.AUTHENTICATING:
			return &"connecting"
		OnlineService.State.ONLINE:
			return &"online" if signed_in else &"signed_out"
		OnlineService.State.DEGRADED:
			return &"offline" if code in ["OFFLINE", "NETWORK_ERROR", ""] else &"unavailable"
	return &"online" if signed_in else &"signed_out"


## Surface presets (PremiumSurface uniforms). Radius/border/glow are logical units.
static func hero_purple() -> Dictionary:
	return {"radius": RADIUS_HERO, "border_width": 1.3, "fill_a": Color("#2B1858"), "fill_b": Color("#14112F"),
		"gradient_angle": 0.35, "border_a": Color("#C79BFF"), "border_b": Color("#7B4BE0"),
		"glow_color": Color(PURPLE, 0.45), "glow_size": 9.0, "spot_a": Color("#9C4DFF", 0.55),
		"spot_a_geo": Vector3(0.17, 0.85, 0.55), "spot_b": Color("#4E3BB8", 0.25),
		"spot_b_geo": Vector3(0.95, 0.1, 0.5), "rays": 0.05, "inner_glow": 0.3}


static func ranked_teal() -> Dictionary:
	return {"radius": RADIUS_CARD, "border_width": 1.6, "fill_a": Color("#0F2A2C"), "fill_b": Color("#0C1A22"),
		"gradient_angle": 0.2, "border_a": Color("#3BF5CF"), "border_b": Color("#22D8C0"),
		"glow_color": Color(MINT, 0.38), "glow_size": 9.0, "spot_a": Color("#1F7A5E", 0.45),
		"spot_a_geo": Vector3(0.1, 0.5, 0.45), "inner_glow": 0.45}


static func tile_card(border_a: Color, border_b: Color, glow: Color = Color.TRANSPARENT) -> Dictionary:
	return {"radius": RADIUS_CARD, "border_width": 1.1, "fill_a": Color("#181C3A"), "fill_b": Color("#0F1329"),
		"gradient_angle": 1.1, "border_a": border_a, "border_b": border_b,
		"glow_color": glow, "glow_size": 5.0 if glow.a > 0.0 else 0.0, "inner_glow": 0.22,
		"spot_a": Color(border_a, 0.10), "spot_a_geo": Vector3(0.1, 0.1, 0.6)}


static func icon_tile(fill: Color, glow: Color) -> Dictionary:
	return {"radius": 12.0, "border_width": 0.0, "fill_a": fill.lightened(0.08), "fill_b": fill.darkened(0.2),
		"gradient_angle": 1.2, "border_a": Color.TRANSPARENT, "border_b": Color.TRANSPARENT,
		"glow_color": glow, "glow_size": 6.0, "inner_glow": 0.0, "spot_a": Color(glow, 0.35),
		"spot_a_geo": Vector3(0.5, 0.45, 0.6)}


static func profile_hero() -> Dictionary:
	return {"radius": RADIUS_HERO, "border_width": 1.4, "fill_a": Color("#1D2152"), "fill_b": Color("#2A1650"),
		"gradient_angle": 0.5, "border_a": Color("#9C6BFF"), "border_b": Color("#C79BFF"),
		"glow_color": Color(PURPLE, 0.42), "glow_size": 9.0, "spot_a": Color(CYAN, 0.16),
		"spot_a_geo": Vector3(0.05, 1.0, 0.7), "spot_b": Color(MAGENTA, 0.20),
		"spot_b_geo": Vector3(0.98, 0.0, 0.6), "inner_glow": 0.35}


static func daily_hero() -> Dictionary:
	return {"radius": RADIUS_HERO, "border_width": 1.5, "fill_a": Color("#0F3A40"), "fill_b": Color("#0E1C33"),
		"gradient_angle": 0.45, "border_a": Color("#2FF0E0"), "border_b": Color("#27DDEB"),
		"glow_color": Color(CYAN, 0.36), "glow_size": 9.0, "spot_a": Color("#178A86", 0.35),
		"spot_a_geo": Vector3(0.15, 0.2, 0.6), "spot_b": Color(PURPLE, 0.18),
		"spot_b_geo": Vector3(0.85, 0.5, 0.45), "inner_glow": 0.35}


static func list_row(border_a: Color = Color("#3D4A8F"), border_b: Color = Color("#6A4BC4")) -> Dictionary:
	return {"radius": 13.0, "border_width": 1.1, "fill_a": Color("#171B3B"), "fill_b": Color("#12152E"),
		"gradient_angle": 0.0, "border_a": border_a, "border_b": border_b, "inner_glow": 0.2,
		"glow_color": Color(border_b, 0.18), "glow_size": 3.0}


## Settings hero: dark purple, cyan-to-magenta border, diagonal rays (OS-31 §7).
static func settings_hero() -> Dictionary:
	return {"radius": 16.0, "border_width": 1.4, "fill_a": Color("#1E1650"), "fill_b": Color("#100F2E"),
		"gradient_angle": 0.4, "border_a": Color("#2FE6F0"), "border_b": Color("#B65CFF"),
		"glow_color": Color(PURPLE, 0.40), "glow_size": 8.0, "spot_a": Color(CYAN, 0.10),
		"spot_a_geo": Vector3(0.05, 0.95, 0.55), "spot_b": Color(MAGENTA, 0.30),
		"spot_b_geo": Vector3(0.82, 0.55, 0.5), "rays": 0.10, "inner_glow": 0.35}


## Grouped settings panel: navy gradient, thin purple neon border (OS-31 §9).
static func settings_section() -> Dictionary:
	return {"radius": 15.0, "border_width": 1.1, "fill_a": Color("#161A36"), "fill_b": Color("#111430"),
		"gradient_angle": 1.2, "border_a": Color("#9A5BFF"), "border_b": Color("#7442E8"),
		"glow_color": Color(PURPLE, 0.22), "glow_size": 4.0, "inner_glow": 0.18}


static func danger_button() -> Dictionary:
	return {"fill_a": Color("#1A1530"), "fill_b": Color("#17142C"), "gradient_angle": 0.0,
		"border_a": Color("#FB527D"), "border_b": Color("#F052C6"), "glow_color": Color(DANGER, 0.30),
		"glow_size": 5.0, "top_highlight": 0.0, "inner_glow": 0.25}


static func purple_button() -> Dictionary:
	return {"fill_a": Color("#9552FF"), "fill_b": Color("#6E33E6"), "gradient_angle": 0.0,
		"border_a": Color("#D7B8FF"), "border_b": Color("#B98CFF"), "glow_color": Color(PURPLE, 0.45),
		"glow_size": 6.0}


static func mint_button() -> Dictionary:
	return {"fill_a": Color("#2FF5C8"), "fill_b": Color("#1FD4C9"), "gradient_angle": 0.0,
		"border_a": Color("#B5FFEE"), "border_b": Color("#7CF7E4"), "glow_color": Color(MINT, 0.4),
		"glow_size": 6.0, "top_highlight": 0.25}


## Tall phones: grow gaps and card heights toward their spec maxima instead of leaving one empty band
## above the navigation. `growth` items are [controls: Array, base_logical, max_logical]; controls in one
## item share a row. Short screens keep base sizes and scroll.
static func fit_tall(body: BoxContainer, available: float, gap: Vector2, growth: Array) -> float:
	for item: Array in growth:
		for control: Control in item[0]:
			if is_instance_valid(control):
				control.custom_minimum_size.y = px(item[1])
	body.add_theme_constant_override("separation", px(gap.x))
	var spare: float = available - body.get_combined_minimum_size().y
	var room: float = float(px(gap.y - gap.x) * maxi(0, body.get_child_count() - 1))
	for item: Array in growth:
		room += px(float(item[2]) - float(item[1]))
	if spare <= 0.0 or room <= 0.0:
		return 0.0
	var t: float = clampf(spare / room, 0.0, 1.0)
	body.add_theme_constant_override("separation", px(lerpf(gap.x, gap.y, t)))
	for item: Array in growth:
		for control: Control in item[0]:
			if is_instance_valid(control):
				control.custom_minimum_size.y = px(lerpf(float(item[1]), float(item[2]), t))
	return t
