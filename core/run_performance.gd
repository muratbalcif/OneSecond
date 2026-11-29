class_name RunPerformance
extends RefCounted

var highest_difficulty: int = 0
var longest_streak: int = 0
var average_reaction_ms: int = -1
var timeout_count: int = 0
var incorrect_input_count: int = 0
var round_count: int = 0
var successful_streak: int = 0

var successful_rounds: int = 0
var reaction_count: int = 0
var reaction_total_usec: int = 0
var best_reaction_usec: int = -1
