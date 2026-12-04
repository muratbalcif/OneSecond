class_name LeaderboardPeriodSelector
extends LeaderboardSegmentedControl

signal period_changed(period: String)


func _ready() -> void:
	super()
	if not selected.is_connected(_relay):
		selected.connect(_relay)


func apply_periods(periods: Array[String], picked: String) -> void:
	var labels: Dictionary = {}
	var icons: Dictionary = {}
	for period: String in periods:
		labels[period] = "OS19_PERIOD_%s" % period.to_upper()
	configure(periods, labels, icons, picked, ArenaDesignTokens.PERIOD_SELECTOR_HEIGHT, false)


func _relay(value: String) -> void:
	period_changed.emit(value)
