class_name BaseMiniGame
extends Control

signal completed(result: Dictionary)
signal failed(reason: StringName)

var context: MiniGameContext
var _active: bool = false
var _suspended: bool = false


func configure(round_context: MiniGameContext) -> void:
	context = round_context


## Override to build the challenge synchronously. Return false if setup fails.
func prepare() -> bool:
	return true


func start() -> void:
	_active = true


func submit_input(_input: InputEvent) -> void:
	pass


func set_suspended(suspended: bool) -> void:
	_suspended = suspended


func cancel() -> void:
	_active = false


func cleanup() -> void:
	pass


func finish(result: Dictionary = {}) -> void:
	if _active and not _suspended:
		_active = false
		completed.emit(result)


func fail(reason: StringName) -> void:
	if _active and not _suspended:
		_active = false
		failed.emit(reason)
