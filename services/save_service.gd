extends Node

var store: SaveStore = SaveStore.new("user://profile.json")
var _dirty: bool = false


func _ready() -> void:
	_report(store.load_data())


func record_score(score: int) -> void:
	if score > store.high_score:
		store.high_score = score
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
