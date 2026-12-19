class_name BaseMiniGame
extends Control

enum DeadlineOutcomePolicy { FAILURE, SUCCESS_IF_UNTOUCHED }

const NOT_THE_QUESTION: Array[String] = ["reduced_motion", "context", "evidence", "cells", "observed_reaction_usec"]

signal progressed
signal completed(result: Dictionary)
signal failed(reason: StringName)

## Decorative feedback may snap to its final state with this presentation preference.
var reduced_motion: bool = false
var context: MiniGameContext
var _active: bool = false
var _suspended: bool = false
var observed_reaction_usec: int = -1
## Competitive evidence in the catalog encoding: choice/swipe index in x, tap position on a 0-1000 grid.
var evidence: Array[Dictionary] = []


func configure(round_context: MiniGameContext) -> void:
	context = round_context


## Override to build the challenge synchronously. Return false if setup fails.
func prepare() -> bool:
	return true


func is_challenge_valid() -> bool:
	return true


## Identifies the generated question: every plain value the game's own scripts hold after prepare(). Layout, timing
## and nodes are left out, so the same question on another screen size keeps its fingerprint.
func fingerprint() -> int:
	var parts: Array = [context.definition.id, context.modifier.kind if context.modifier != null else -1]
	for property: Dictionary in get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and property["name"] not in NOT_THE_QUESTION \
				and not String(property["name"]).begins_with("_shown"):
			var value: Variant = get(property["name"])
			if typeof(value) not in [TYPE_OBJECT, TYPE_CALLABLE, TYPE_RECT2, TYPE_NIL]:
				parts.append(value)
	return hash(var_to_str(parts)) & 0x7FFFFFFF


## Return the first actionable cue in active microseconds, or -1 for forced waiting.
func reaction_cue_usec() -> int:
	return 0


## Multi-step challenges can record the start of a recognized input.
func note_reaction(active_usec: int) -> void:
	var cue: int = reaction_cue_usec()
	if observed_reaction_usec < 0 and cue >= 0 and active_usec >= cue:
		observed_reaction_usec = active_usec - cue


func begin_preview() -> void:
	pass


func deadline_policy() -> DeadlineOutcomePolicy:
	return DeadlineOutcomePolicy.FAILURE


func start() -> void:
	_active = true


## Called by the round controller during active play before input or expiry.
func advance_active(_elapsed_usec: int) -> void:
	pass


func submit_input(_input: InputEvent) -> void:
	pass


func set_suspended(suspended: bool) -> void:
	_suspended = suspended


func cancel() -> void:
	_active = false


func cleanup() -> void:
	pass


func competitive() -> bool:
	return context != null and not context.challenge.is_empty()


func record_evidence(x: int, y: int) -> void:
	if competitive() and _active and not _suspended and evidence.is_empty():
		@warning_ignore("integer_division")
		evidence.append({"x": x, "y": y, "at_ms": context.active_elapsed_usec() / 1000})


func report_progress() -> void:
	if _active and not _suspended:
		progressed.emit()


func finish(result: Dictionary = {}) -> void:
	if _active and not _suspended:
		_active = false
		completed.emit(result)


func fail(reason: StringName) -> void:
	if _active and not _suspended:
		_active = false
		failed.emit(reason)
