class_name FeedbackVisualConfig
extends Resource

@export_range(0.08, 0.4) var partial_seconds: float = 0.12
@export_range(0.08, 0.4) var hit_seconds: float = 0.16
@export_range(0.08, 0.4) var failure_seconds: float = 0.18
@export_range(0.08, 0.5) var combo_seconds: float = 0.24
@export_range(0.08, 0.6) var record_seconds: float = 0.34
@export_range(0, 12) var partial_particles: int = 4
@export_range(0, 20) var hit_particles: int = 8
@export_range(0, 28) var combo_particles: int = 16
@export_range(0, 48) var record_particles: int = 32
@export_range(0, 12) var failure_shake_pixels: float = 6.0
