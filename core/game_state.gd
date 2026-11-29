class_name GameState
extends RefCounted

enum Phase { IDLE, PREPARING, COUNTDOWN, PLAYING, ROUND_SUCCESS, ROUND_FAILED, PAUSED, GAME_OVER }

const TRANSITIONS: Dictionary = {
	Phase.IDLE: [Phase.PREPARING],
	Phase.PREPARING: [Phase.COUNTDOWN, Phase.GAME_OVER],
	Phase.COUNTDOWN: [Phase.PLAYING, Phase.PAUSED, Phase.GAME_OVER],
	Phase.PLAYING: [Phase.ROUND_SUCCESS, Phase.ROUND_FAILED, Phase.PAUSED, Phase.GAME_OVER],
	Phase.ROUND_SUCCESS: [Phase.PREPARING, Phase.GAME_OVER, Phase.PAUSED],
	Phase.ROUND_FAILED: [Phase.GAME_OVER, Phase.PREPARING, Phase.PAUSED],
	Phase.GAME_OVER: [],
}


static func allows(from: Phase, to: Phase, suspended: Phase) -> bool:
	if from == Phase.PAUSED:
		return to == suspended
	return to in TRANSITIONS[from]
