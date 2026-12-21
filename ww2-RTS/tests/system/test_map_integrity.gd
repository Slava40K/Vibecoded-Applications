extends "res://tests/framework/map_case.gd"
## Systemtests: Aufbau der Testkarte (Verträge zwischen Grafik und Spiellogik) und Startablauf.


func test_navigation_ready_and_squads_spawned() -> void:
	assert_true(nav_frames >= 0, "Wegfindung fertig (nach %d Bildern)" % nav_frames)
	# Seit dem Verstärkungssystem (21.12.2026): je Seite ein Schützentrupp.
	var setup: GameSetup = scene.get_node("GameSetup")
	assert_eq(SquadRegistry.get_all().size(), 2, "2 Trupps (je Seite einer)")
	assert_eq(player_squads().size(), 1, "1 Spieler-Trupp")
	for sq in SquadRegistry.get_all():
		assert_eq(sq.get_type_id(), setup.start_squad_type, "%s ist ein %s" % [sq.get_display_name(), setup.start_squad_type])
		assert_eq(sq.get_total_strength(), 10, "%s hat 10 Mann" % sq.get_display_name())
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
	var dupes := []
	var seen: Array[CoverPoint] = []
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
			if other.global_position.distance_to(p) < 0.4:
				dupes.append("%s/%s = %s/%s" % [cp.get_parent().name, cp.name, other.get_parent().name, other.name])
		seen.append(cp)
	assert_eq(bad_nav.size(), 0, "Deckungspunkte abseits des Navigationsnetzes (Soldaten erreichen sie nicht): %s" % [bad_nav.slice(0, 8)])
	assert_eq(inside.size(), 0, "Deckungspunkte in festen Objekten: %s" % [inside.slice(0, 8)])
	assert_eq(dupes.size(), 0, "doppelte Deckungspunkte an gleicher Stelle: %s" % [dupes.slice(0, 8)])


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
	# Runde 5: Startaufstellung über Marker unter SpawnPoints (20.12.). Geprüft werden alle
	# Marker, die GameSetup nennt; die Rückfall-Koordinaten gelten nur ohne Marker.
	var map := scene.get_viewport().world_3d.navigation_map
	var root := scene.get_node_or_null(^"SpawnPoints")
	assert_not_null(root, "Knoten SpawnPoints vorhanden")
	if root == null:
		return
	var names: Array[String] = []
	for k in GameSetup.PLAYER_SQUADS:
		names.append(GameSetup.PLAYER_SQUADS[k][0])
	for k in GameSetup.ENEMY_SQUADS:
		names.append(GameSetup.ENEMY_SQUADS[k][0])
		names.append(GameSetup.ENEMY_SQUADS[k][1])
	# Seit dem Verstärkungssystem: Verstärkungspunkte und Flaggen Flag1–3.
	for node in root.get_children():
		var n := String(node.name)
		if n.begins_with(GameSetup.PLAYER_REINFORCEMENT) or n.begins_with(GameSetup.ENEMY_REINFORCEMENT) \
				or n.begins_with(GameSetup.FLAG_MARKER_PREFIX):
			names.append(n)
	assert_true(names.size() >= 2 + 1 + 4 + 3, "Start-, Graben-, Verstärkungs- und Flaggenmarker (%d)" % names.size())
	for marker_name in names:
		var marker := root.get_node_or_null(marker_name) as Node3D
		assert_not_null(marker, "Marker %s vorhanden" % marker_name)
		if marker == null:
			continue
		var p := marker.global_position
		var c := NavigationServer3D.map_get_closest_point(map, p)
		assert_true(Vector2(c.x - p.x, c.z - p.z).length() < 1.0, "Marker %s (%s) auf dem Navigationsnetz (nächster Punkt %s)" % [marker_name, p, c])


func test_spawn_markers_face_the_enemy() -> void:
	var root := scene.get_node_or_null(^"SpawnPoints")
	if root == null:
		skip("kein SpawnPoints-Knoten")
		return
	for k in GameSetup.PLAYER_SQUADS:
		var m := root.get_node_or_null(GameSetup.PLAYER_SQUADS[k][0]) as Node3D
		if m:
			assert_true((-m.global_basis.z).dot(GameSetup.NORTH) > 0.7, "Spieler-Marker %s blickt nach Norden" % m.name)
	for k in GameSetup.ENEMY_SQUADS:
		var m := root.get_node_or_null(GameSetup.ENEMY_SQUADS[k][0]) as Node3D
		if m:
			assert_true((-m.global_basis.z).dot(GameSetup.SOUTH) > 0.7, "Gegner-Marker %s blickt nach Süden" % m.name)
	# Verstärkungen schauen beim Eintreffen zum Feind.
	for node in root.get_children():
		var n := String(node.name)
		if n.begins_with(GameSetup.PLAYER_REINFORCEMENT):
			assert_true((-(node as Node3D).global_basis.z).dot(GameSetup.NORTH) > 0.7, "%s blickt nach Norden" % n)
		elif n.begins_with(GameSetup.ENEMY_REINFORCEMENT):
			assert_true((-(node as Node3D).global_basis.z).dot(GameSetup.SOUTH) > 0.7, "%s blickt nach Süden" % n)


func test_player_squads_start_where_the_markers_are() -> void:
	var root := scene.get_node_or_null(^"SpawnPoints")
	if root == null:
		skip("kein SpawnPoints-Knoten")
		return
	var markers: Array[Vector3] = []
	for k in GameSetup.PLAYER_SQUADS:
		var m := root.get_node_or_null(GameSetup.PLAYER_SQUADS[k][0]) as Node3D
		if m:
			markers.append(m.global_position)
	var enemy_positions: Array[Vector3] = []
	for k in GameSetup.ENEMY_SQUADS:
		var m := root.get_node_or_null(GameSetup.ENEMY_SQUADS[k][0]) as Node3D
		if m:
			enemy_positions.append(m.global_position)
	var min_gap := INF
	for p in markers:
		for e in enemy_positions:
			min_gap = minf(min_gap, Vector2(p.x - e.x, p.z - e.z).length())
	assert_true(min_gap > VisionConfig.MAX_SIGHT_RANGE, "Spieler starten außer Sicht des Feindgrabens (%.0f m > %.0f m)" % [min_gap, VisionConfig.MAX_SIGHT_RANGE])


## Runde 6: Mit Gegner-KI beginnen die Gegner an ihren Startmarkern (EnemySquad1/2,
## siehe test_conquest_map.gd); der Graben (EnemyPosition1/2) ist ihr Sammelpunkt
## für den Rückzug. Ersetzt "Gegner erreichen den Graben in 20 s".
func test_enemy_rally_points_lie_in_the_trench() -> void:
	var trench_covers: Array[CoverPoint] = []
	var root := scene.get_node_or_null(^"TrenchCover")
	assert_not_null(root, "Knoten TrenchCover vorhanden")
	if root == null:
		return
	for node in root.get_children():
		if node is CoverPoint:
			trench_covers.append(node)
	for k in GameSetup.ENEMY_SQUADS:
		var marker := scene.get_node_or_null(NodePath("SpawnPoints/" + GameSetup.ENEMY_SQUADS[k][0])) as Node3D
		assert_not_null(marker, "Marker %s vorhanden" % GameSetup.ENEMY_SQUADS[k][0])
		if marker == null:
			continue
		var nearest := INF
		for cover in trench_covers:
			nearest = minf(nearest, cover.global_position.distance_to(marker.global_position))
		assert_true(nearest < 6.0, "%s liegt im Graben (nächster Grabenplatz %.1f m)" % [marker.name, nearest])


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
