class_name ScoreManager
extends RefCounted

var score: int = 0
var _last_scored_round: int = 0


func award(round_id: int) -> bool:
	if round_id <= _last_scored_round:
		return false
	_last_scored_round = round_id
	score += 1
	return true
