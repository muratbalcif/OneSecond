class_name RoundTimeIndicator
extends ProgressBar

enum Band { NORMAL, WARNING, CRITICAL, PAUSED, COMPLETED }

signal band_changed(color: Color)

var band: Band = Band.NORMAL
var _fills: Array[StyleBoxFlat] = []
var _tracks: Array[StyleBoxFlat] = []


func _ready() -> void:
	show_percentage = false
	custom_minimum_size.y = maxf(custom_minimum_size.y, 20.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var colors: Array[Color] = [
		DesignTokens.PRIMARY, DesignTokens.REWARD, DesignTokens.ERROR,
		DesignTokens.ACCENT, DesignTokens.PRIMARY,
	]
	for index: int in range(colors.size()):
		var color: Color = colors[index]
		_fills.append(_bar_style(color))
		var track: StyleBoxFlat = _bar_style(DesignTokens.SURFACE_ELEVATED)
		track.border_width_bottom = 2
		track.border_color = color
		if index == Band.COMPLETED:
			for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				track.set_border_width(side, 4)
		_tracks.append(track)
	_apply_band()


func display(total_ms: int, remaining_ms: int, phase: GameState.Phase) -> void:
	var total: int = maxi(1, total_ms)
	var remaining: int = clampi(remaining_ms, 0, total)
	if max_value != total:
		max_value = total
	if value != remaining:
		value = remaining
	var next: Band = Band.NORMAL
	if phase == GameState.Phase.PAUSED:
		next = Band.PAUSED
	elif phase == GameState.Phase.ROUND_SUCCESS:
		next = Band.COMPLETED
	elif remaining * 5 < total or phase == GameState.Phase.ROUND_FAILED:
		next = Band.CRITICAL
	elif remaining * 2 <= total:
		next = Band.WARNING
	if next != band:
		band = next
		_apply_band()


func _apply_band() -> void:
	if _fills.is_empty():
		return
	add_theme_stylebox_override("fill", _fills[band])
	add_theme_stylebox_override("background", _tracks[band])
	band_changed.emit(DesignTokens.TEXT_PRIMARY if band == Band.NORMAL else _fills[band].bg_color)


func _bar_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(14)
	return style
