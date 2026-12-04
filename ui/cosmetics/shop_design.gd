class_name ShopDesign
extends RefCounted

## OS-29 shop / preview palette (does not mutate global DesignTokens).
const BACKGROUND: Color = Color("#0B1020")
const SURFACE: Color = Color("#151C32")
const SURFACE_ELEVATED: Color = Color("#20283F")
const BORDER: Color = Color("#34405A")
const PRIMARY: Color = Color("#48E8B2")
const CYAN: Color = Color("#22D3EE")
const PURPLE: Color = Color("#8B5CF6")
const GOLD: Color = Color("#FBBF24")
const TEXT_PRIMARY: Color = Color("#F8FAFC")
const TEXT_SECONDARY: Color = Color("#AAB4CC")

const RARITY_COLORS: Array[Color] = [
	Color("#AAB4CC"), # COMMON
	Color("#22D3EE"), # RARE
	Color("#8B5CF6"), # EPIC
	Color("#FBBF24"), # LEGENDARY
]


static func panel(bg: Color = SURFACE, border: Color = BORDER, radius: int = 28, margin: int = 16) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	return style


static func rarity_color(rarity: int) -> Color:
	if rarity < 0 or rarity >= RARITY_COLORS.size():
		return RARITY_COLORS[0]
	return RARITY_COLORS[rarity]
