extends "res://tests/framework/test_case.gd"
## Systemtest: Befehl, bevor die Wegfindung fertig ist (Spieler klickt sofort nach dem Start).


func get_timeout_seconds() -> float:
	return 300.0


func test_move_before_navigation_ready_does_not_collapse_to_origin() -> void:
	# Bug-Verdacht: Während „Wegfindung wird berechnet …“ ist die Navigationskarte schon
	# synchronisiert (iteration_id != 0), aber leer. snap_to_navigation liefert dann (0,0,0)
	# für alle Formationsplätze → alle Soldaten laufen zur Kartenmitte.
	var scene: Node = load("res://scenes/maps/test_map.tscn").instantiate()
	get_tree().root.add_child(scene)
	get_tree().current_scene = scene
	await wait_frames(3)
	var nav: NavRegion = scene.get_node("Navigation")
	var squads := SquadRegistry.get_player_squads()
	assert_eq(squads.size(), 1, "Starttrupp des Spielers gebaut (seit dem Verstärkungssystem einer)")
	if squads.is_empty():
		scene.free()
		return
	assert_false(nav.is_nav_ready, "Vorbedingung: Wegfindung noch nicht fertig")
	# Runde 5: Ziel 30 m vor dem eigenen Startpunkt (Startmarker auf der großen Karte).
	var target := squads[0].get_center() + Vector3(0, 0, -30)
	target.y = 0.0
	squads[0].execute_move(target, Vector3(0, 0, -1), false)
	await wait_frames(2)
	var near_origin := 0
	for s in squads[0].alive_soldiers():
		if s.get_motor()._destination.length() < 5.0:
			near_origin += 1
	assert_eq(near_origin, 0, "kein Formationsplatz bei (0,0,0)")
	var t := 0
	while not nav.is_nav_ready and t < 60 * 120:
		await get_tree().physics_frame
		t += 1
	await wait_seconds(15.0)
	var c := squads[0].get_center()
	assert_true(Vector2(c.x - target.x, c.z - target.z).length() < 6.0, "Trupp am befohlenen Ziel (Mitte %s)" % squads[0].get_center())
	get_tree().current_scene = null
	scene.free()
	await wait_frames(2)
