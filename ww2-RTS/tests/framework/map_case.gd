extends "res://tests/framework/test_case.gd"
## Basisklasse für Systemtests auf der echten Karte [code]scenes/maps/test_map.tscn[/code].
## Die Karte wird einmal pro Suite geladen (Wegfindung braucht einige Sekunden).

const MAP_PATH: String = "res://scenes/maps/test_map.tscn"

var scene: Node
var nav_frames: int = -1


func get_timeout_seconds() -> float:
	return 300.0


func before_all() -> void:
	scene = load(MAP_PATH).instantiate()
	get_tree().root.add_child(scene)
	get_tree().current_scene = scene
	await wait_frames(5)
	var nav: NavRegion = scene.get_node("Navigation")
	var t := 0
	while not nav.is_nav_ready and t < 60 * 120:
		await get_tree().physics_frame
		t += 1
	nav_frames = t if nav.is_nav_ready else -1
	await _wait_for_server_map(nav)
	await wait_frames(10)


## Runde 6: nav_ready kommt, bevor der NavigationServer die letzten Kacheln
## übernommen hat (Befund N2). Gewartet wird in Echtzeit (höchstens 15 s), bis
## das Server-Netz an jeder Kachel liegt (nächster Punkt zur Kachelmitte
## höchstens eine halbe Kachel entfernt).
func _wait_for_server_map(nav: NavRegion) -> void:
	if not nav.is_nav_ready:
		return
	var map := nav.get_world_3d().navigation_map
	var half := NavRegion.TILE_SIZE * 0.5
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		var missing := 0
		for coord: Vector2i in nav._tiles:
			var center := Vector3((coord.x + 0.5) * NavRegion.TILE_SIZE, 0.0, (coord.y + 0.5) * NavRegion.TILE_SIZE)
			var c := NavigationServer3D.map_get_closest_point(map, center)
			if Vector2(c.x - center.x, c.z - center.z).length() > half:
				missing += 1
		if missing == 0:
			return
		await get_tree().physics_frame
		OS.delay_msec(5)
	push_warning("MapCase: Server-Netz nach 15 s noch unvollständig")


func after_all() -> void:
	# Ein Spielende pausiert den Baum (ObjectiveHud); der nächste Test braucht ihn wieder laufend.
	get_tree().paused = false
	if is_instance_valid(scene):
		get_tree().current_scene = null
		scene.free()
	await wait_frames(2)


func player_controller() -> PlayerController:
	return scene.get_node("PlayerController")


func player_squads() -> Array[Squad]:
	return SquadRegistry.get_player_squads()


func enemy_squads() -> Array[Squad]:
	var result: Array[Squad] = []
	for s in SquadRegistry.get_all():
		if not s.is_player_controlled():
			result.append(s)
	return result


## Verstärkungssystem der Karte (von [GameSetup] angelegt).
func reinforcements() -> ReinforcementManager:
	return scene.get_node_or_null(^"GameSetup/Reinforcements") as ReinforcementManager


## Seit dem Verstärkungssystem (21.12.2026) beginnt jede Seite mit nur einem
## Trupp. Tests, die zwei eigene Trupps brauchen, stellen einen zweiten
## Schützentrupp [param offset] neben den ersten, so wie ihn eine Verstärkung
## brächte (gleicher Weg: [method ReinforcementManager.spawn_now]).
func add_player_squad(offset: Vector3 = Vector3(30, 0, 0), type_id: StringName = &"rifle") -> Squad:
	var first := player_squads()[0]
	var squad := reinforcements().spawn_now(first.get_faction(), type_id, first.get_center() + offset, GameSetup.NORTH)
	squad.execute_stance(Stance.Id.CROUCH)
	await wait_frames(5)
	return squad


func camera() -> Camera3D:
	return get_viewport().get_camera_3d()
