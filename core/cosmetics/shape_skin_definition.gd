class_name ShapeSkinDefinition
extends Resource

@export var skin_id: String = ""
@export_enum("CLASSIC", "NEON", "CRYSTAL", "PIXEL", "CANDY", "METAL", "OUTLINE", "GLASS", "RETRO", "SPACE") var renderer_style: int = 0
@export var accent: Color = Color("#79E8B0")
@export_range(0.0, 1.0, 0.01) var decoration_strength: float = 0.12
@export var compatible_games: PackedStringArray = PackedStringArray(["*"])
@export var incompatible_games: PackedStringArray = PackedStringArray()


func supports(game_id: StringName) -> bool:
	return not incompatible_games.has(String(game_id)) and (compatible_games.has("*") or compatible_games.has(String(game_id)))
