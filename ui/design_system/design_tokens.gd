class_name DesignTokens
extends RefCounted

const BACKGROUND: Color = Color("#111426")
const SURFACE: Color = Color("#1B2033")
const SURFACE_ELEVATED: Color = Color("#252C42")
const PRIMARY: Color = Color("#69F2C0")
const ACCENT: Color = Color("#7AA8FF")
const ERROR: Color = Color("#FF647C")
const WARNING: Color = Color("#FBBF24")
const REWARD: Color = Color("#FFDB68")
const TEXT_PRIMARY: Color = Color("#F6F7FC")
const TEXT_SECONDARY: Color = Color("#B2BCD3")
const BORDER: Color = Color("#39435E")

const SPACING: Array[int] = [4, 8, 12, 16, 24, 32, 48, 64]
const CORNERS: Array[int] = [8, 12, 16, 24, 32]

const TOUCH: int = 144
const INSET: int = 40
## Floor for all UI type (≈16sp at 1080 design width).
const FONT_MIN: int = 16
const TITLE: int = 58
const SCORE: int = 96
const HEADING: int = 48
const BODY: int = 36
const CAPTION: int = 28
const ICON: int = 48
const METRIC: int = 38
const CHART_LABEL: int = 16
const NAV_LABEL: int = 28
const NAV_HEIGHT: int = 188
const NAV_ICON: int = 68
const SWITCH_GAP: int = 20
## Gameplay is read at a glance mid-round, so its text runs larger than menu text.
const GAME_PROMPT: int = 66
const HUD_LABEL: int = 38
const HUD_SCORE: int = 128
const HUD_TIME: int = 64
const HUD_TIME_LARGE: int = 112
const HUD_BUTTON: int = 120
