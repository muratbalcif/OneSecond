class_name ArenaDesignTokens
extends RefCounted

## Competition Arena visual language (1080×1920 reference). Isolated from global DesignTokens.

const BACKGROUND: Color = Color("#0C1020")
const SURFACE: Color = Color("#191F33")
const SURFACE_ELEVATED: Color = Color("#20263D")
const SURFACE_PRESSED: Color = Color("#252D45")
const BORDER: Color = Color("#2A3249")
const DIVIDER: Color = Color("#293047")

const PRIMARY: Color = Color("#7954E8")
const PRIMARY_LIGHT: Color = Color("#B49AFF")
const PRIMARY_DARK: Color = Color("#5136B5")
const PRIMARY_PRESSED: Color = Color("#6340CE")
const PRIMARY_HOVER: Color = Color("#8967F5")

const TEXT_PRIMARY: Color = Color("#FFFFFF")
const TEXT_SECONDARY: Color = Color("#A3ACC2")
const TEXT_TERTIARY: Color = Color("#78829D")
const TEXT_DISABLED: Color = Color("#626C84")
const TEXT_ON_PRIMARY: Color = Color("#FFFFFF")

const SUCCESS: Color = Color("#4ADE80")
const ONLINE: Color = Color("#4ADE80")
const WARNING: Color = Color("#FBBF24")
const ERROR: Color = Color("#F87171")
const OFFLINE: Color = Color("#78829D")
const INFO: Color = Color("#60A5FA")
const REWARD: Color = Color("#FCD34D")

const ACCENT_LEADERBOARDS: Color = Color("#FBBF24")
const ACCENT_LEADERBOARDS_BG: Color = Color("#3A3021")
const ACCENT_DUELS: Color = Color("#F472B6")
const ACCENT_DUELS_BG: Color = Color("#39253C")
const ACCENT_FRIENDS: Color = Color("#60A5FA")
const ACCENT_FRIENDS_BG: Color = Color("#20334F")
const ACCENT_DAILY: Color = Color("#A78BFA")
const ACCENT_DAILY_BG: Color = Color("#30264C")
const ACCENT_RANKED: Color = Color("#6EE7B7")
const ACCENT_RANKED_BG: Color = Color("#21473B")
const ACCENT_SEASONS: Color = Color("#B49AFF")
const ACCENT_SEASONS_BG: Color = Color("#332451")
const ACCENT_LOCAL: Color = Color("#9DAAC9")
const ACCENT_LOCAL_BG: Color = Color("#252D45")

const SEASON_GRAD_START: Color = Color("#332451")
const SEASON_GRAD_MID: Color = Color("#211B40")
const SEASON_GRAD_END: Color = Color("#19172E")
const SEASON_BORDER: Color = Color("#51418B")
const SEASON_DIVIDER: Color = Color("#49396D")
const SEASON_LABEL: Color = Color("#C2ADFF")
const SEASON_BODY: Color = Color("#AFA5CD")
const SEASON_TRACK: Color = Color("#453664")
const SEASON_FILL: Color = Color("#B49AFF")
const SEASON_GLOW: Color = Color(0.475, 0.329, 0.910, 0.15)

const RANKED_BG: Color = Color("#172D2B")
const RANKED_BORDER: Color = Color("#285448")
const RANKED_BODY: Color = Color("#91B9AB")
const RANKED_BADGE_BG: Color = Color("#28463C")
const RANKED_BADGE_TEXT: Color = Color("#A7D5C3")

const SCREEN_TITLE: int = 48
const HERO_TITLE: int = 44
const SECTION_TITLE: int = 36
const CARD_TITLE: int = 34
const BUTTON_TEXT: int = 32
const BODY_TEXT: int = 30
const CARD_DESCRIPTION: int = 26
const STATUS_TEXT: int = 24
const BADGE_TEXT: int = 22

const SPACE_XS: int = 8
const SPACE_SM: int = 12
const SPACE_MD: int = 16
const SPACE_LG: int = 24
const SPACE_XL: int = 32

const SCREEN_PADDING: int = 32
const SECTION_SPACING: int = 24
const CARD_PADDING: int = 24
const GRID_SPACING: int = 20
const HEADER_SPACING: int = 16

const RADIUS_SM: int = 12
const RADIUS_MD: int = 20
const RADIUS_LG: int = 28
const RADIUS_XL: int = 36

const ICON_SM: int = 32
const ICON_MD: int = 44
const ICON_LG: int = 64
const ICON_CONTAINER: int = 80
const LEAGUE_BADGE_SIZE: int = 160

const BUTTON_HEIGHT: int = 100
const MODULE_CARD_MIN_HEIGHT: int = 200
const RANKED_CARD_MIN_HEIGHT: int = 140
const PROGRESS_BAR_HEIGHT: int = 14
const BORDER_WIDTH: int = 2

## Leaderboards
const SELECTED_BACKGROUND: Color = Color("#30264C")
const SELECTED_TEXT: Color = Color("#C2ADFF")
const GOLD: Color = Color("#FCD34D")
const SILVER: Color = Color("#C0C9D8")
const BRONZE: Color = Color("#CD8B52")
const CURRENT_PLAYER_BG: Color = Color("#211B40")
const AI_BADGE_BG: Color = Color("#30264C")
const AI_BADGE_TEXT: Color = Color("#C2ADFF")

const PLAYER_NAME: int = 32
const PLAYER_SCORE: int = 34
const RANK_NUMBER: int = 34
const PODIUM_SCORE: int = 36
const FILTER_TEXT: int = 28
const CHIP_TEXT: int = 24
const EMPTY_TITLE: int = 44
const EMPTY_DESCRIPTION: int = 28

const FILTER_SPACING: int = 12
const SCOPE_SELECTOR_HEIGHT: int = 108
const SCORE_SELECTOR_HEIGHT: int = 88
const PERIOD_SELECTOR_HEIGHT: int = 80
const ICON_BUTTON_SIZE: int = 88
const PLAYER_ROW_MIN_HEIGHT: int = 112
const PLAYER_AVATAR_SIZE: int = 72
const PODIUM_FIRST_AVATAR: int = 144
const PODIUM_OTHER_AVATAR: int = 112
const FILTER_RADIUS: int = 20
const CHIP_RADIUS: int = 16


static func bold(host: Control, amount: float = 0.85) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = host.get_theme_default_font()
	font.variation_embolden = amount
	return font


static func panel(bg: Color, border: Color, radius: int = RADIUS_LG, margin: int = CARD_PADDING,
		glow: Color = Color(0, 0, 0, 0), glow_size: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(BORDER_WIDTH)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	if glow_size > 0:
		style.shadow_color = glow
		style.shadow_size = glow_size
	return style


static func league_color(league_id: String) -> Color:
	match league_id.to_lower():
		"bronze": return Color("#CD8B52")
		"silver": return Color("#C0C9D8")
		"gold": return Color("#FCD34D")
		"platinum": return Color("#5EEAD4")
		"diamond": return Color("#60A5FA")
		"master": return Color("#A78BFA")
		"grandmaster": return Color("#F472B6")
		"champion": return Color("#FB923C")
	return ACCENT_SEASONS
