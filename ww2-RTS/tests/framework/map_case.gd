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
	await wait_frames(10)


func after_all() -> void:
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


func camera() -> Camera3D:
	return get_viewport().get_camera_3d()
