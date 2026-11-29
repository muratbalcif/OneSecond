extends Node

var store: SaveStore = SaveStore.new("user://profile.json")
var _dirty: bool = false


func _ready() -> void:
	_report(store.load_data())


func record_score(score: int, duration_ms: int = 1000) -> void:
	if score > store.best_for_duration(duration_ms):
		store.set_best_for_duration(duration_ms, score)
		_dirty = true
	if _dirty:
		persist()


func persist() -> void:
	var error: Error = store.persist()
	_dirty = error != OK
	_report(error)


func _report(error: Error) -> void:
	if error != OK:
		push_warning("Local profile: %s" % error_string(error))
