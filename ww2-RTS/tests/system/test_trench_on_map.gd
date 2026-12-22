extends "res://tests/framework/map_case.gd"
## Schützengraben auf der echten Karte: Pioniere heben auf offenem Gelände einen
## Graben aus, die Wegfindung lernt ihn kennen (Rampe), und der Trupp steigt
## hinein. In den Gräben der Karte ist Graben verboten.


## Sucht nahe [param around] eine Stelle, an der gegraben werden darf.
func _open_spot(around: Vector3) -> Vector3:
	var terrain := Terrain.find_for(scene)
	for radius in range(0, 120, 6):
		for i in 12:
			var angle := TAU * float(i) / 12.0
			var p := around + Vector3(cos(angle), 0.0, sin(angle)) * float(radius)
			p.y = terrain.height_at(p.x, p.z)
			if TrenchSite.can_dig_at(scene, p + Vector3.FORWARD * Squad.TRENCH_AHEAD, Vector3.FORWARD):
				return p
	return Vector3.INF


func test_trench_is_forbidden_in_map_trenches() -> void:
	var covers := scene.get_node_or_null("TrenchCover")
	if covers == null or covers.get_child_count() == 0:
		skip("Karte ohne Grabenplätze")
		return
	var cover := covers.get_child(0) as Node3D
	assert_false(TrenchSite.can_dig_at(scene, cover.global_position, Vector3.FORWARD), "kein Graben im Graben der Karte")


func test_pioneers_dig_a_trench_and_occupy_it() -> void:
	var units := scene.get_node("Units")
	var start := _open_spot(Vector3(13, 0, 60))
	assert_ne(start, Vector3.INF, "offene Stelle gefunden")
	if start == Vector3.INF:
		return
	var squad := SquadBuilder.new().named("Testpioniere").of_faction(Faction.Id.GERMAN).player_controlled(true) \
		.facing(Vector3.FORWARD).of_type(SquadTypes.get_type(&"pioneer")).at(start).build(units)
	squad.execute_fire_mode(true)
	await wait_frames(10)
	assert_true(squad.execute_engineering(Squad.TASK_DIG), "Graben beginnt")
	var site := squad.get_engineering_work() as TrenchSite
	assert_not_null(site, "Baustelle")
	if site == null:
		return
	var spot := site.global_position
	var ground := site._ground
	# Die Pioniere gehen hinter den Erdwall und arbeiten
	assert_true(await wait_until(func() -> bool: return site.get_progress() > 0.02, 30.0), "Arbeit beginnt")
	var t0 := Time.get_ticks_usec()
	site._progress = 0.5
	site._update_progress_visual()
	var stage_ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("    Stufe ausheben: %.1f ms" % stage_ms)
	assert_true(stage_ms < 400.0, "eine Stufe ausheben ruckelt nicht lange (%.0f ms)" % stage_ms)
	site._progress = 0.999
	var site_ref: WeakRef = weakref(site)
	site = null
	await wait_frames(1)
	assert_true(await wait_until(func() -> bool: return site_ref.get_ref() == null, 10.0), "Graben fertig")
	var terrain := Terrain.find_for(scene)
	assert_almost(terrain.height_at(spot.x, spot.z), ground - TrenchSite.DEPTH, 0.1, "Sohle 1,2 m tief")
	var trench: Node3D = null
	for node in get_tree().get_nodes_in_group(TrenchSite.GROUP):
		if (node as Node3D).global_position.distance_to(spot) < 2.0:
			trench = node
	assert_not_null(trench, "Graben mit Deckungsplätzen")
	if trench == null:
		return
	# Wegfindung kennt die Sohle (über die Rampe erreichbar)
	var map: RID = (scene.get_node("Navigation") as Node3D).get_world_3d().navigation_map
	var reached := await wait_until(func() -> bool:
		var c := NavigationServer3D.map_get_closest_point(map, spot)
		# Das Navigationsnetz liegt nur ungefähr auf dem Boden (Zellhöhe 0,25 m)
		return c.y < ground - TrenchSite.DEPTH * 0.5 and Vector2(c.x - spot.x, c.z - spot.z).length() < 0.6, 15.0)
	var closest := NavigationServer3D.map_get_closest_point(map, spot)
	assert_true(reached, "Navigationsnetz reicht in den Graben (nächster Punkt %s, Sohle %.2f)" % [closest, ground - TrenchSite.DEPTH])
	var goal := (trench.get_child(0) as Node3D).global_position
	var path := NavigationServer3D.map_get_path(map, spot + Vector3.BACK * 14.0, goal, true)
	var end := path[path.size() - 1] if path.size() > 0 else Vector3.INF
	assert_true(path.size() > 1 and Vector2(end.x - goal.x, end.z - goal.z).length() < 0.6 and end.y < ground - TrenchSite.DEPTH * 0.5,
		"Weg von hinten zum Grabenplatz (Ende %s, Ziel %s)" % [end, goal])
	# Der Trupp steigt hinein und steht auf den Grabenplätzen
	var inside := func() -> bool:
		var count := 0
		for soldier in squad.alive_soldiers():
			if soldier.global_position.y < ground - TrenchSite.DEPTH + 0.3 \
					and Vector2(soldier.global_position.x - spot.x, soldier.global_position.z - spot.z).length() < TrenchSite.HALF_LENGTH + 1.0:
				count += 1
		return count == squad.get_alive_strength()
	assert_true(await wait_until(inside, 30.0), "alle Pioniere stehen im Graben")
	squad.queue_free()
