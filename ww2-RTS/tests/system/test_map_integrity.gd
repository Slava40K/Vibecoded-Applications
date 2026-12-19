extends "res://tests/framework/map_case.gd"
## Systemtests: Aufbau der Testkarte (Verträge zwischen Grafik und Spiellogik) und Startablauf.


func test_navigation_ready_and_squads_spawned() -> void:
	assert_true(nav_frames >= 0, "Wegfindung fertig (nach %d Bildern)" % nav_frames)
	assert_eq(SquadRegistry.get_all().size(), 4, "4 Trupps")
	assert_eq(player_squads().size(), 2, "2 Spieler-Trupps")
	for sq in SquadRegistry.get_all():
		assert_eq(sq.get_total_strength(), 10, "%s hat 10 Mann" % sq.get_display_name())
	var setup: GameSetup = scene.get_node("GameSetup")
	for sq in player_squads():
		assert_eq(sq.get_faction(), setup.player_faction, "Spielerpartei")
	for sq in enemy_squads():
		assert_eq(sq.get_faction(), Faction.opponent_of(setup.player_faction), "Gegnerpartei")


func test_cover_points_valid() -> void:
	var space := scene.get_viewport().world_3d.direct_space_state
	var map := scene.get_viewport().world_3d.navigation_map
	var points := get_tree().get_nodes_in_group(&"cover_points")
	assert_true(points.size() >= 20, "genug Deckungspunkte (%d)" % points.size())
	var bad_nav := []
	var inside := []
	var dupes := 0
	var seen: Array[Vector3] = []
	for n in points:
		var cp := n as CoverPoint
		assert_not_null(cp, "Knoten in cover_points ist CoverPoint")
		if cp == null:
			continue
		assert_between(cp.protection, 0.0, 1.0, "Schutzwert %s" % cp.get_path())
		assert_true(absf(cp.get_facing().y) < 0.2, "Blickrichtung waagerecht %s" % cp.get_path())
		var p := cp.global_position
		var closest := NavigationServer3D.map_get_closest_point(map, p)
		if Vector2(closest.x - p.x, closest.z - p.z).length() > 0.8:
			bad_nav.append("%s (%.1f m daneben)" % [cp.get_parent().name + "/" + cp.name, Vector2(closest.x - p.x, closest.z - p.z).length()])
		var q := PhysicsPointQueryParameters3D.new()
		q.position = p + Vector3.UP * 0.9
		q.collision_mask = PhysicsLayers.WORLD | PhysicsLayers.DESTRUCTIBLE
		if not space.intersect_point(q, 1).is_empty():
			inside.append(cp.get_parent().name + "/" + cp.name)
		for other in seen:
			if other.distance_to(p) < 0.4:
				dupes += 1
		seen.append(p)
	assert_eq(bad_nav.size(), 0, "Deckungspunkte abseits des Navigationsnetzes (Soldaten erreichen sie nicht): %s" % [bad_nav.slice(0, 8)])
	assert_eq(inside.size(), 0, "Deckungspunkte in festen Objekten: %s" % [inside.slice(0, 8)])
	assert_eq(dupes, 0, "doppelte Deckungspunkte an gleicher Stelle")


func test_destructibles_valid() -> void:
	var space := scene.get_viewport().world_3d.direct_space_state
	var trees := get_tree().get_nodes_in_group(&"trees")
	var fences := get_tree().get_nodes_in_group(&"fences")
	assert_true(trees.size() >= 100, "Bäume vorhanden (%d)" % trees.size())
	assert_true(fences.size() >= 30, "Zäune vorhanden (%d)" % fences.size())
	var floating := []
	for n in trees + fences:
		var d := n as Destructible
		assert_not_null(d, "%s ist Destructible" % n.name)
		if d == null:
			continue
		var shapes := d.get_children().filter(func(c: Node) -> bool: return c is CollisionShape3D)
		assert_true(shapes.size() >= 1, "%s hat CollisionShape3D (direktes Kind, sonst bleibt Kollision nach dem Fall aktiv)" % d.name)
		assert_eq(d.collision_layer, PhysicsLayers.DESTRUCTIBLE, "%s auf Ebene 3" % d.name)
		var q := PhysicsRayQueryParameters3D.create(d.global_position + Vector3.UP * 3.0, d.global_position + Vector3.DOWN * 3.0, PhysicsLayers.WORLD)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or absf(hit["position"].y - d.global_position.y) > 0.6:
			floating.append(d.name)
	assert_eq(floating.size(), 0, "Destructibles mit Ursprung nicht am Boden (kippen falsch): %s" % [floating.slice(0, 8)])


func test_spawn_points_on_navigation() -> void:
	var map := scene.get_viewport().world_3d.navigation_map
	var points: Array[Vector3] = []
	for k in GameSetup.PLAYER_SQUADS:
		points.append(GameSetup.PLAYER_SQUADS[k])
	for k in GameSetup.ENEMY_SQUADS:
		points.append_array(GameSetup.ENEMY_SQUADS[k])
	for p in points:
		var c := NavigationServer3D.map_get_closest_point(map, p)
		assert_true(Vector2(c.x - p.x, c.z - p.z).length() < 1.0, "Start-/Zielpunkt %s auf Navigationsnetz" % p)


func test_enemies_reach_trench() -> void:
	await wait_seconds(20.0)
	var in_cover := 0
	var total := 0
	for sq in enemy_squads():
		for s in sq.alive_soldiers():
			total += 1
			if s.get_state() is SoldierInCoverState:
				in_cover += 1
	assert_true(in_cover >= total * 0.7, "Gegner im Graben: %d/%d" % [in_cover, total])


func test_all_scenes_load() -> void:
	var dirs := ["res://scenes/environment", "res://scenes/camera"]
	for dir_path in dirs:
		var dir := DirAccess.open(dir_path)
		for f in dir.get_files():
			if f.ends_with(".tscn"):
				var packed := load(dir_path.path_join(f)) as PackedScene
				assert_not_null(packed, "%s lädt" % f)
				if packed:
					var inst := packed.instantiate()
					assert_not_null(inst, "%s instanziierbar" % f)
					inst.free()
