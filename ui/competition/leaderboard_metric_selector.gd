class_name LeaderboardMetricSelector
extends LeaderboardSegmentedControl

signal metric_changed(board: String)


func _ready() -> void:
	super()
	if not selected.is_connected(_relay):
		selected.connect(_relay)


func apply_boards(boards: Array[String], picked: String) -> void:
	var labels: Dictionary = {}
	var icons: Dictionary = {}
	for board: String in boards:
		labels[board] = "OS20_BOARD_%s" % board.to_upper()
	configure(boards, labels, icons, picked, ArenaDesignTokens.SCORE_SELECTOR_HEIGHT, false)


func _relay(value: String) -> void:
	metric_changed.emit(value)
