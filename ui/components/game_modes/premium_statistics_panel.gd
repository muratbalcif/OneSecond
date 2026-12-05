class_name PremiumStatisticsPanel
extends GradientCard

## OS-39 Mode Detail stats: Best Score (gold trophy), Games (purple chart), Avg. Score (pink target).
## Values come from the local profile only; an empty profile shows 0, never a sample number.

const T = preload("res://ui/design_system/arena_premium_theme.gd")

var best_label: Label
var games_label: Label
var average_label: Label


func _init() -> void:
	super(T.gm_card(T.GM_BORDER.lightened(0.15), T.GM_PURPLE, 0.12, 20.0), Vector4(8, 14, 8, 14))
	name = "StatisticsPanel"
	custom_minimum_size.y = T.px(100)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 0)
	content.add_child(row)
	best_label = _column(row, "rule_trophy", T.GM_GOLD, "GM_BEST_SCORE", "StatBest")
	_divider(row)
	games_label = _column(row, "rule_chart", T.GM_NEON_PURPLE, "GM_GAMES", "StatGames")
	_divider(row)
	average_label = _column(row, "rule_target", T.GM_PINK, "GM_AVG_SCORE", "StatAverage")


## `best` < 0 means the mode keeps no record (Zen): shown as a dash.
func show_values(best: int, games: int, average: float) -> void:
	best_label.text = "—" if best < 0 else str(best)
	games_label.text = str(games)
	average_label.text = str(snappedf(average, 0.1)) if fmod(average, 1.0) != 0.0 else str(int(average))


## Average score of recorded runs: score is successful rounds, so successes / runs.
static func average(statistics: Dictionary) -> float:
	var runs: int = int(statistics.get("runs", 0))
	return float(statistics.get("successes", 0)) / runs if runs > 0 else 0.0


func _column(row: HBoxContainer, glyph: String, tint: Color, key: String, node_name: String) -> Label:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(2))
	row.add_child(column)
	var art: TextureRect = T.icon("", 22, tint)
	art.texture = T.gm_texture(glyph)
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(art)
	var value: Label = GameModesKit.text(column, "0", "stat_value", T.GM_TEXT, 1.0)
	value.name = node_name
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.autowrap_mode = TextServer.AUTOWRAP_OFF
	column.add_child(value)
	var caption: Label = GameModesKit.text(column, key, "stat_label", T.GM_TEXT_SECONDARY)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(caption)
	return value


func _divider(row: HBoxContainer) -> void:
	var line := ColorRect.new()
	line.color = Color(T.GM_BORDER, 0.9)
	line.custom_minimum_size = Vector2(maxi(2, T.px(1)), 0)
	line.size_flags_vertical = Control.SIZE_FILL
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
