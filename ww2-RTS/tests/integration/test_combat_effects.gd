extends "res://tests/framework/integration_case.gd"
## Block G: Platzhalter-Kampfeffekte (Autoload CombatEffects) reagieren auf die
## Ereignisse des Kampfsystems, ohne Fehler auszulösen.

func _effect_count() -> int:
	var count := 0
	for child in CombatEffects._world_root().get_children():
		if child is Node3D and not child is Squad and child != sandbox:
			count += 1
	return count


func test_effects_are_connected_to_game_events() -> void:
	assert_true(GameEvents.shot_fired.is_connected(CombatEffects._on_shot_fired), "hört auf shot_fired")
	assert_true(GameEvents.bullet_path.is_connected(CombatEffects._on_bullet_path), "hört auf bullet_path")
	assert_true(GameEvents.bullet_impact.is_connected(CombatEffects._on_bullet_impact), "hört auf bullet_impact")


func test_shot_fired_spawns_flash_and_cleans_up() -> void:
	var before := _effect_count()
	GameEvents.shot_fired.emit(&"kar98k", Vector3(0, 1.4, 0), Vector3.FORWARD, Faction.Id.GERMAN)
	assert_true(_effect_count() > before, "Mündungsfeuer erscheint")
	await wait_seconds(0.5)
	assert_eq(_effect_count(), before, "und verschwindet wieder")


func test_bullet_path_with_and_without_tracer() -> void:
	var before := _effect_count()
	GameEvents.bullet_path.emit(Vector3(0, 1.4, 0), Vector3(0, 1.0, -120), &"mg34", true)
	assert_true(_effect_count() > before, "Leuchtspur erscheint")
	GameEvents.bullet_path.emit(Vector3(0, 1.4, 0), Vector3(0, 1.0, -120), &"kar98k", false)
	GameEvents.bullet_path.emit(Vector3(0, 1.4, 0), Vector3(0, 1.4, 0), &"mg34", true)  # Länge null
	GameEvents.bullet_path.emit(Vector3(0, 1.4, 0), Vector3(0, 50, 0), &"mg34", true)  # senkrecht
	await wait_seconds(1.0)
	assert_eq(_effect_count(), before, "alle Spuren sind wieder weg")


func test_bullet_impact_all_surfaces() -> void:
	var before := _effect_count()
	for surface: StringName in [Surface.GROUND, Surface.EARTH, Surface.WOOD, Surface.STONE, Surface.METAL,
			Surface.WATER, Surface.FLESH, &"unbekannt", &""]:
		GameEvents.bullet_impact.emit(Vector3(3, 0, 3), surface)
	assert_true(_effect_count() > before, "Einschläge erscheinen")
	await wait_seconds(1.0)
	assert_eq(_effect_count(), before, "und verschwinden wieder")


func test_many_effects_at_once() -> void:
	var before := _effect_count()
	for i in 200:
		GameEvents.shot_fired.emit(&"ppsh41", Vector3(i * 0.1, 1.4, 0), Vector3.FORWARD, Faction.Id.SOVIET)
		GameEvents.bullet_path.emit(Vector3(i * 0.1, 1.4, 0), Vector3(i * 0.1, 1.0, -80), &"ppsh41", i % 3 == 0)
		GameEvents.bullet_impact.emit(Vector3(i * 0.1, 0, -80), Surface.GROUND)
	await wait_seconds(1.5)
	assert_eq(_effect_count(), before, "auch 600 Effekte räumen sich auf")
