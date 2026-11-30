extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var catalog: CosmeticCatalog = load("res://data/cosmetics/catalog.tres") as CosmeticCatalog
	var checks: Array[bool] = []
	for item: CosmeticDefinition in catalog.items_for_category(CosmeticDefinition.Category.THEME):
		var theme: ThemeDefinition = load(item.asset_reference) as ThemeDefinition
		checks.append(theme != null and theme.theme_id == item.cosmetic_id)
		checks.append(theme != null and is_finite(theme.background.r) and is_finite(theme.primary_accent.r))
	for item: CosmeticDefinition in catalog.items_for_category(CosmeticDefinition.Category.SHAPE):
		var skin: ShapeSkinDefinition = load(item.asset_reference) as ShapeSkinDefinition
		checks.append(skin != null and skin.skin_id == item.cosmetic_id)
		checks.append(skin != null and skin.decoration_strength <= 0.15)
	for item: CosmeticDefinition in catalog.items_for_category(CosmeticDefinition.Category.EFFECT):
		var effect: EffectPackDefinition = load(item.asset_reference) as EffectPackDefinition
		checks.append(effect != null and effect.maximum_particles <= 18)
		checks.append(effect != null and effect.duration_seconds <= 0.5)
	for item: CosmeticDefinition in catalog.items_for_category(CosmeticDefinition.Category.SOUND):
		var pack: SoundPackDefinition = load(item.asset_reference) as SoundPackDefinition
		checks.append(pack != null and pack.event_streams.size() == SoundPackDefinition.EVENTS.size())
		for event_id: String in SoundPackDefinition.EVENTS:
			checks.append(pack != null and pack.stream_for(event_id) != null)
	var incompatible: ShapeSkinDefinition = load("res://data/cosmetics/shapes/shape_glass.tres") as ShapeSkinDefinition
	checks.append(not incompatible.supports(&"largest_shape"))
	print("OS-11 appearance: %d checks, %d failures" % [checks.size(), checks.count(false)])
	quit(1 if false in checks else 0)
