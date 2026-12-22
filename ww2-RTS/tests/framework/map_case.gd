extends "res://tests/framework/test_case.gd"
## Basisklasse für Systemtests auf der echten Karte [code]scenes/maps/test_map.tscn[/code].
## Die Karte wird einmal pro Suite geladen (Wegfindung braucht einige Sekunden).

const MAP_PATH: String = "res://scenes/maps/test_map.tscn"
## Höchste Wartezeit auf die Wegfindung in Millisekunden Echtzeit.
const NAV_TIMEOUT_MSEC: int = 120 * 1000

var scene: Node
var nav_frames: int = -1


func get_timeout_seconds() -> float:
	return 300.0


## Pfad der Karte; Suiten für andere Karten (z. B. die Testmap) überschreiben das.
func get_map_path() -> String:
	return MAP_PATH


func before_all() -> void:
	scene = load(get_map_path()).instantiate()
	get_tree().root.add_child(scene)
	get_tree().current_scene = scene
	await wait_frames(5)
	var nav: NavRegion = scene.get_node("Navigation")
	# In Echtzeit warten, nicht in Bildern: Das Backen läuft in Hintergrund-Threads nach der
	# Uhr, mit --fixed-fps laufen die Bilder aber schneller als die Uhr. Auf der leeren
	# Testmap sind es über 1000 Bilder je Sekunde, seit der Bodenbewuchs schneller steht
	# (Leistungsrunde 22.12.); 7200 Bilder waren dort vor dem Ende des Backens vorbei.
	var t := 0
	var deadline := Time.get_ticks_msec() + NAV_TIMEOUT_MSEC
	while not nav.is_nav_ready and Time.get_ticks_msec() < deadline:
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
	if is_instance_valid(scene):
		get_tree().current_scene = null
		scene.free()
	await wait_frames(2)


func player_controller() -> PlayerController:
	return scene.get_node("PlayerController")


func player_squads() -> Array[Squad]:
	return SquadRegistry.get_player_squads()


## Trupps des Gegners, die die KI führt. Die festen Besatzungen der
## Feldquartiere (seit 22.12.2026, [method Squad.is_garrison]) zählen nicht
## dazu: Sie sind auf beiden Seiten nicht vom Spieler gesteuert und stehen in
## [method garrison_squads].
func enemy_squads() -> Array[Squad]:
	var result: Array[Squad] = []
	for s in SquadRegistry.get_all():
		if not s.is_player_controlled() and not s.is_garrison():
			result.append(s)
	return result


## Feste Besatzungen (an den Feldquartieren) beider Seiten.
func garrison_squads() -> Array[Squad]:
	var result: Array[Squad] = []
	for s in SquadRegistry.get_all():
		if s.is_garrison():
			result.append(s)
	return result


func camera() -> Camera3D:
	return get_viewport().get_camera_3d()
