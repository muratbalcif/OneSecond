class_name GameRules
extends Resource

@export_range(0, 3000) var countdown_ms: int = 600
@export_range(0, 3000) var feedback_ms: int = 450
@export var registry: MiniGameRegistry
@export var difficulty: DifficultyManager
