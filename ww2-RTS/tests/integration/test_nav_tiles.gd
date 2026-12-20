extends "res://tests/framework/test_case.gd"
## Runde 5: NavRegion rechnet das Navigationsnetz in Kacheln von TILE_SIZE Metern (20.12.).
##
## Eigene Welt (SubViewport mit own_world_3d), damit das Netz nicht mit der Sandbox oder der
## Karte anderer Tests zusammenwächst. Boden: ebene Platte mit vorgegebenem bake_bounds.

var viewport: SubViewport
var nav: NavRegion


func get_timeout_seconds() -> float:
	return 120.0


## Baut eine NavRegion über [param bounds] mit einer Bodenplatte gleicher Größe.
func _make(bounds: AABB) -> NavRegion:
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	add_child(viewport)
	var region := NavRegion.new()
	var template := NavigationMesh.new()
	template.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	template.agent_radius = 0.5
	region.navigation_mesh = template
	region.bake_bounds = bounds
	var ground := StaticBody3D.new()
	ground.collision_layer = PhysicsLayers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(bounds.size.x, 1.0, bounds.size.z)
	shape.shape = box
	ground.add_child(shape)
	region.add_child(ground)
	viewport.add_child(region)
	ground.global_position = Vector3(bounds.get_center().x, -0.5, bounds.get_center().z)
	return region


func after_each() -> void:
	if is_instance_valid(viewport):
		viewport.queue_free()
	await wait_frames(3)


## Wartet in Echtzeit: Das Backen läuft in Hintergrund-Threads, mit --fixed-fps laufen die
## Bilder aber schneller als die Uhr (siehe T1 in Runde 4).
func _wait_real(condition: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await get_tree().process_frame
		OS.delay_msec(2)
	return condition.call()


func _wait_ready(region: NavRegion) -> bool:
	return await _wait_real(func() -> bool: return is_instance_valid(region) and region.is_nav_ready, 90.0)


func _wait_idle(region: NavRegion) -> bool:
	return await _wait_real(func() -> bool: return is_instance_valid(region) and region._baking.is_empty() and region._queue.is_empty() and region._rebake_timer.is_stopped(), 60.0)


func test_tiles_cover_bounds_without_extra_ring() -> void:
	# 200 × 200 m, genau auf Kachelgrenzen (0 … 200): 2 × 2 Kacheln.
	# Die große Karte (−500 … 500) bekommt sonst 11 × 11 = 121 statt 100 Kacheln; die
	# überzähligen liegen ganz außerhalb des Geländes und kosten nur Rechenzeit beim Start.
	var s := NavRegion.TILE_SIZE
	nav = _make(AABB(Vector3(0, -5, 0), Vector3(2 * s, 10, 2 * s)))
	assert_true(await _wait_ready(nav), "Netz wird fertig")
	assert_eq(nav.get_tile_count(), 4, "2 × 2 Kacheln für 2 × 2 Kachelflächen")


func test_tile_count_for_unaligned_bounds() -> void:
	var s := NavRegion.TILE_SIZE
	nav = _make(AABB(Vector3(-0.5 * s, -5, -0.5 * s), Vector3(s, 10, s)))
	assert_true(await _wait_ready(nav), "Netz wird fertig")
	assert_eq(nav.get_tile_count(), 4, "Fläche über vier Kacheln verteilt: vier Kacheln")


func test_navigation_ready_signals_once_and_mesh_is_usable() -> void:
	var s := NavRegion.TILE_SIZE
	var global_ready := watch(GameEvents.navigation_ready)
	nav = _make(AABB(Vector3(-s, -5, -s), Vector3(2 * s, 10, 2 * s)))
	var local_ready := watch(nav.nav_ready)
	assert_false(nav.is_nav_ready, "anfangs nicht fertig")
	assert_true(await _wait_ready(nav), "Netz wird fertig")
	await wait_frames(3)
	assert_eq(local_ready["count"], 1, "nav_ready genau einmal")
	assert_eq(global_ready["count"], 1, "GameEvents.navigation_ready genau einmal")
	var map := nav.get_world_3d().navigation_map
	await _wait_real(func() -> bool: return NavigationServer3D.map_get_iteration_id(map) > 0, 5.0)
	await wait_frames(5)
	# Weg über eine Kachelgrenze hinweg (x = 0): die Kacheln sind verbunden.
	var path := NavigationServer3D.map_get_path(map, Vector3(-30, 0, -30), Vector3(30, 0, 30), true)
	assert_true(path.size() >= 2, "Weg über die Kachelgrenze gefunden (%d Punkte)" % path.size())
	if path.size() >= 2:
		assert_true(path[path.size() - 1].distance_to(Vector3(30, 0, 30)) < 1.0, "Weg endet am Ziel (%s)" % path[path.size() - 1])


func test_area_change_rebakes_only_touched_tiles() -> void:
	var s := NavRegion.TILE_SIZE
	nav = _make(AABB(Vector3(0, -5, 0), Vector3(2 * s, 10, 2 * s)))
	assert_true(await _wait_ready(nav), "Netz wird fertig")
	var before := {}
	for coord: Vector2i in nav._tiles:
		before[coord] = nav._tiles[coord].navigation_mesh
	# Mitten in Kachel (0, 0), weit weg von allen Rändern.
	GameEvents.world_geometry_changed_at.emit(AABB(Vector3(40, -2, 40), Vector3(10, 4, 10)))
	await wait_seconds(NavRegion.REBAKE_DELAY + 0.2)
	await _wait_idle(nav)
	await wait_frames(3)
	var changed: Array[Vector2i] = []
	for coord: Vector2i in nav._tiles:
		if nav._tiles[coord].navigation_mesh != before.get(coord):
			changed.append(coord)
	assert_eq(changed, [Vector2i(0, 0)] as Array[Vector2i], "nur die berührte Kachel neu gerechnet (%s)" % [changed])


func test_full_change_rebakes_all_tiles_and_bursts_are_merged() -> void:
	var s := NavRegion.TILE_SIZE
	nav = _make(AABB(Vector3(-s, -5, -s), Vector3(2 * s, 10, 2 * s)))
	assert_true(await _wait_ready(nav), "Netz wird fertig")
	var before := {}
	for coord: Vector2i in nav._tiles:
		before[coord] = nav._tiles[coord].navigation_mesh
	for i in 5:  # mehrere Meldungen kurz hintereinander
		GameEvents.world_geometry_changed.emit()
		await wait_frames(2)
	await wait_seconds(NavRegion.REBAKE_DELAY + 0.2)
	await _wait_idle(nav)
	await wait_frames(3)
	var changed := 0
	for coord: Vector2i in nav._tiles:
		if nav._tiles[coord].navigation_mesh != before.get(coord):
			changed += 1
	assert_eq(changed, nav.get_tile_count(), "alle Kacheln neu")


func test_change_before_first_bake_is_harmless() -> void:
	var s := NavRegion.TILE_SIZE
	nav = _make(AABB(Vector3(0, -5, 0), Vector3(s, 10, s)))
	GameEvents.world_geometry_changed_at.emit(AABB(Vector3(10, -2, 10), Vector3(5, 4, 5)))
	GameEvents.world_geometry_changed.emit()
	assert_true(await _wait_ready(nav), "Netz wird trotzdem fertig")
	await wait_seconds(NavRegion.REBAKE_DELAY + 0.5)
	assert_true(nav.is_nav_ready, "bleibt fertig")


func test_nav_ready_means_every_tile_is_queryable() -> void:
	# Runde 6: Auf der Karte fehlte beim Signal nav_ready noch der Kachelstreifen
	# x > 300 m im NavigationServer (28 Krater-Deckungen "42–156 m neben dem Netz",
	# wenige Sekunden später 0). Ursache: nav_ready kommt direkt nach dem Zuweisen der
	# letzten Kachel; der Server übernimmt sie erst beim nächsten Abgleich der Karte.
	# Wer beim Signal sofort Wege sucht (GameSetup, KI, Tests), findet dort kein Netz.
	var s := NavRegion.TILE_SIZE
	nav = _make(AABB(Vector3(0, -5, 0), Vector3(3 * s, 10, s)))
	var gaps: Array[float] = []
	nav.nav_ready.connect(func() -> void:
		var map := nav.get_world_3d().navigation_map
		for i in 3:
			var p := Vector3((i + 0.5) * s, 0, 0.5 * s)
			var c := NavigationServer3D.map_get_closest_point(map, p)
			gaps.append(Vector2(c.x - p.x, c.z - p.z).length()))
	assert_true(await _wait_ready(nav), "Netz wird fertig")
	assert_eq(gaps.size(), 3, "beim Signal geprüft")
	for i in gaps.size():
		assert_true(gaps[i] < 1.0, "Kachel %d beim Signal nav_ready im Server (%.1f m daneben)" % [i, gaps[i]])
