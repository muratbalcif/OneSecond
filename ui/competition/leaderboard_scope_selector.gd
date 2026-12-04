class_name LeaderboardScopeSelector
extends LeaderboardSegmentedControl

signal scope_changed(scope: String)


func _ready() -> void:
	super()
	if not selected.is_connected(_relay):
		selected.connect(_relay)


func apply_scopes(scopes: Array[String], picked: String) -> void:
	var labels: Dictionary = {}
	var icons: Dictionary = {}
	for scope: String in scopes:
		labels[scope] = "OS19_SCOPE_%s" % scope.to_upper()
		match scope:
			"global": icons[scope] = &"language"
			"country": icons[scope] = &"statistics"
			"friends": icons[scope] = &"profile"
			_: icons[scope] = &"trophy"
	configure(scopes, labels, icons, picked, ArenaDesignTokens.SCOPE_SELECTOR_HEIGHT, true)


func _relay(value: String) -> void:
	scope_changed.emit(value)
