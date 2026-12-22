extends "res://tests/framework/integration_case.gd"
## Pionierarbeit: Sandsäcke erscheinen beim Bau Lage für Lage (kein Platzhalter-
## Quader mehr), Schützengraben wird ins Gelände gegraben (doppelte Bauzeit,
## hohe Deckung, nur auf offenem Gelände).

## Flaches Gelände 200 × 200 m statt des Sandbox-Bodens (Gräben brauchen ein [Terrain]).
var terrain: Terrain
var flat_data: TerrainData


func before_each() -> void:
	await super()
	sandbox.get_node("Ground").free()
	flat_data = TerrainData.new()
	flat_data.size = 200.0
	flat_data.resolution = 101
	var heights := PackedFloat32Array()
	heights.resize(101 * 101)
	var masks := PackedByteArray()
	masks.resize(101 * 101 * 3)
	flat_data.heights = heights
	flat_data.masks = masks
	terrain = Terrain.new()
	terrain.name = "Terrain"
	terrain.data = flat_data
	terrain.collision_layer = PhysicsLayers.WORLD
	sandbox.add_child(terrain)
	await get_tree().physics_frame


## Ohne Wegfindung der Karte hängen fertige Stellungen und Gräben an der Szene,
## nicht an der Testwelt: hier mit abräumen.
func after_each() -> void:
	for group: StringName in [&"sandbags", TrenchSite.GROUP]:
		for node in get_tree().get_nodes_in_group(group):
			node.free()
	await super()


func _pioneers(position: Vector3 = Vector3.ZERO, player: bool = true) -> Squad:
	var squad := SquadBuilder.new().named("Pioniere%d" % randi()).of_faction(Faction.Id.GERMAN) \
		.player_controlled(player).facing(Vector3.FORWARD).of_type(SquadTypes.get_type(&"pioneer")) \
		.at(position).build(sandbox)
	squad.execute_fire_mode(true)
	return squad


func _ray_down(x: float, z: float) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 5.0, z), Vector3(x, -5.0, z), PhysicsLayers.WORLD)
	var hit := sandbox.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.get("position", Vector3.INF)


## Fortschritt einer Arbeit setzen, ohne 20–40 s zu warten.
func _set_progress(work: EngineeringWork, progress: float) -> void:
	work._progress = progress
	work._update_progress_visual()


# --- Sandsäcke --------------------------------------------------------------------

func test_partial_sandbags_are_the_first_bags_of_the_finished_wall() -> void:
	var total := SandbagMeshLibrary.bag_count()
	assert_eq(total, 14, "14 Säcke je Stellung")
	for variant in SandbagMeshLibrary.VARIANTS:
		var full := SandbagMeshLibrary.build(variant).triangle_count()
		assert_eq(SandbagMeshLibrary.build(variant, total).triangle_count(), full, "Form %d: alle Säcke = fertige Stellung" % variant)
		assert_true(SandbagMeshLibrary.build(variant, 0).is_empty(), "Form %d: 0 Säcke = nichts" % variant)
		var last := 0
		for count in range(1, total + 1):
			var tris := SandbagMeshLibrary.build(variant, count).triangle_count()
			assert_true(tris > last, "Form %d: Sack %d kommt dazu" % [variant, count])
			last = tris


func test_bags_follow_progress() -> void:
	assert_eq(FortificationSite.bags_at(0.0), 0, "0 % = kein Sack")
	assert_eq(FortificationSite.bags_at(1.0), 28, "100 % = beide Stellungen voll")
	assert_eq(FortificationSite.bags_at(0.5), 14, "50 % = halbe Säcke")
	assert_eq(FortificationSite.bags_at(0.68), 19, "68 % wie im Bild")


func test_site_shows_sandbags_growing_instead_of_a_box() -> void:
	var squad := _pioneers()
	await wait_frames(2)
	assert_true(squad.execute_engineering(Squad.TASK_BUILD), "Bau beginnt")
	var site := squad.get_engineering_work() as FortificationSite
	assert_not_null(site, "Baustelle der Feldstellung")
	await wait_frames(1)
	for child in site.find_children("*", "MeshInstance3D", true, false):
		assert_false((child as MeshInstance3D).mesh is BoxMesh, "kein Platzhalter-Quader")
	_set_progress(site, 0.1)
	var early := site.get_visible_bags()
	_set_progress(site, 0.68)
	var later := site.get_visible_bags()
	assert_eq(early.size(), 2, "zwei Stellungen")
	assert_true(early[0] + early[1] < later[0] + later[1], "mehr Säcke mit mehr Fortschritt")
	assert_true(absi(later[0] - later[1]) <= 1, "beide Stellungen wachsen gleichmäßig")
	assert_true(later[0] < SandbagMeshLibrary.bag_count(), "bei 68 % noch nicht fertig")
	_set_progress(site, 1.0)
	assert_eq(site.get_visible_bags(), [14, 14] as Array[int], "bei 100 % alle Säcke")


func test_finished_sandbags_use_the_same_form_as_the_site() -> void:
	var squad := _pioneers()
	await wait_frames(2)
	squad.execute_engineering(Squad.TASK_BUILD)
	var site := squad.get_engineering_work() as FortificationSite
	await wait_frames(1)
	var forms := site._variants.duplicate()
	site._complete()
	var built: Array[int] = []
	for node in get_tree().get_nodes_in_group(&"sandbags"):
		var visual := (node as Node).get_node_or_null(^"Visual") as SandbagVisual
		if visual:
			built.append(visual.variant)
	assert_eq(built.size(), 2, "zwei fertige Stellungen")
	assert_eq(built, forms, "fertige Stellungen sehen aus wie auf der Baustelle")
	site.queue_free()



# --- Schützengraben ---------------------------------------------------------------

func test_trench_takes_twice_as_long_as_sandbags() -> void:
	assert_almost(TrenchSite.BUILD_TIME, FortificationSite.BUILD_TIME * 2.0, 0.001, "doppelte Bauzeit")
	var squad := _pioneers()
	await wait_frames(2)
	assert_true(squad.execute_engineering(Squad.TASK_DIG), "Graben beginnt auf offenem Gelände")
	var site := squad.get_engineering_work() as TrenchSite
	assert_not_null(site, "Baustelle des Grabens")
	assert_almost(site.duration, 40.0, 0.001, "40 s")


func test_trench_is_dug_into_the_ground_with_high_cover_for_the_squad() -> void:
	var squad := _pioneers()
	await wait_frames(2)
	squad.execute_engineering(Squad.TASK_DIG)
	var site := squad.get_engineering_work() as TrenchSite
	await wait_frames(1)
	var spot := site.global_position
	_set_progress(site, 0.5)
	assert_almost(terrain.height_at(spot.x, spot.z), -TrenchSite.DEPTH * 0.5, 0.05, "halb ausgehoben")
	_set_progress(site, 1.0)
	site._complete()
	site.completed.emit()
	site.queue_free()
	await wait_frames(2)
	assert_almost(terrain.height_at(spot.x, spot.z), -TrenchSite.DEPTH, 0.05, "Sohle 1,2 m tief")
	assert_almost(_ray_down(spot.x, spot.z).y, -TrenchSite.DEPTH, 0.05, "Kollision folgt dem Graben")
	var front := spot + Vector3.FORWARD * (TrenchSite.HALF_WIDTH + TrenchSite.WALL + TrenchSite.MOUND_WIDTH * 0.5)
	assert_true(terrain.height_at(front.x, front.z) > 0.3, "Brustwehr vor dem Graben")
	# Länge: ein Pioniertrupp (6 Mann) passt hinein
	var trenches := get_tree().get_nodes_in_group(TrenchSite.GROUP)
	assert_eq(trenches.size(), 1, "ein fertiger Graben")
	var covers: Array[CoverPoint] = []
	for child in (trenches[0] as Node).get_children():
		if child is CoverPoint:
			covers.append(child)
	assert_eq(covers.size(), 6, "sechs Plätze für den Pioniertrupp")
	for cover in covers:
		assert_eq(cover.cover_type, CoverPoint.CoverType.HIGH, "hohe Deckung (stehend geschützt)")
		assert_almost(cover.global_position.y, -TrenchSite.DEPTH, 0.05, "auf der Sohle")
		assert_almost(terrain.height_at(cover.global_position.x, cover.global_position.z), -TrenchSite.DEPTH, 0.05, "im Graben, nicht in der Wand")
		assert_true(cover.get_facing().dot(Vector3.FORWARD) > 0.99, "Blick zum Feind")
	# Die Wand schützt: flacher Schuss von vorn trifft das Gelände vor dem Soldaten
	var target := covers[0].global_position + Vector3.UP * 0.9
	var shot := PhysicsRayQueryParameters3D.create(spot + Vector3(0, 0.5, -25), target, PhysicsLayers.WORLD)
	var hit := sandbox.get_world_3d().direct_space_state.intersect_ray(shot)
	assert_false(hit.is_empty(), "Schuss von vorn bleibt in der Brustwehr")
	# Der Trupp steigt danach hinein
	await wait_seconds(Squad.TRENCH_OCCUPY_DELAY + 0.3)
	var claimed := 0
	for cover in covers:
		if not cover.is_free():
			claimed += 1
	assert_eq(claimed, squad.get_alive_strength(), "jeder Pionier hat einen Grabenplatz")


func test_trench_ramp_leads_out_to_the_back() -> void:
	var squad := _pioneers()
	await wait_frames(2)
	squad.execute_engineering(Squad.TASK_DIG)
	var site := squad.get_engineering_work() as TrenchSite
	await wait_frames(1)
	var spot := site.global_position
	_set_progress(site, 1.0)
	var last := -TrenchSite.DEPTH - 0.01
	var step := 0.5
	var distance := 0.0
	while distance <= TrenchSite.RAMP_LENGTH:
		var p := spot + Vector3.BACK * distance
		var h := terrain.height_at(p.x, p.z)
		assert_true(h >= last - 0.02, "Rampe steigt nach hinten an (%.1f m)" % distance)
		assert_true(h - last <= 0.35, "keine Stufe über 0,35 m (%.1f m)" % distance)
		last = h
		distance += step
	assert_almost(last, 0.0, 0.05, "Rampe endet auf Bodenhöhe")


func test_trench_only_on_open_ground() -> void:
	var squad := _pioneers()
	await wait_frames(2)
	var spot := squad.get_center() + Vector3.FORWARD * Squad.TRENCH_AHEAD
	assert_true(TrenchSite.can_dig_at(squad, spot, Vector3.FORWARD), "offenes Gelände")
	var house := sandbox.add_wall(spot + Vector3(3, 0, 0), Vector3(2, 3, 2))
	await wait_frames(1)
	assert_false(TrenchSite.can_dig_at(squad, spot, Vector3.FORWARD), "nicht an einem Haus")
	house.free()
	var tree := sandbox.add_destructible(&"trees", spot + Vector3(-2, 0, -2))
	await wait_frames(1)
	assert_false(TrenchSite.can_dig_at(squad, spot, Vector3.FORWARD), "nicht an einem Baum")
	tree.free()
	var cover := sandbox.add_cover(spot + Vector3(1, 0, 0), Vector3.FORWARD)
	assert_false(TrenchSite.can_dig_at(squad, spot, Vector3.FORWARD), "nicht in einer vorhandenen Stellung")
	cover.free()
	await wait_frames(1)
	assert_true(TrenchSite.can_dig_at(squad, spot, Vector3.FORWARD), "wieder frei")


func test_trench_refused_in_map_trenches_and_on_other_trench() -> void:
	# Feine Kachel der Karte (Graben der Karte) unter der Stelle
	var patch := TerrainData.new()
	patch.size = 20.0
	patch.resolution = 41
	patch.origin = Vector2(50, 50)
	var heights := PackedFloat32Array()
	heights.resize(41 * 41)
	patch.heights = heights
	terrain.patches = [patch] as Array[TerrainData]
	terrain._build()
	var squad := _pioneers()
	await wait_frames(2)
	assert_false(TrenchSite.can_dig_at(squad, Vector3(50, 0, 50), Vector3.FORWARD), "nicht in Gräben der Karte")
	assert_true(TrenchSite.can_dig_at(squad, Vector3(0, 0, 0), Vector3.FORWARD), "daneben offen")
	terrain.excavate(999, TrenchSite.footprint(Vector3.ZERO, Vector3.FORWARD), func(_x: float, _z: float, base: float) -> Vector3:
		return Vector3(base - 0.5, 1.0, 0.0))
	assert_false(TrenchSite.can_dig_at(squad, Vector3(2, 0, 0), Vector3.FORWARD), "nicht über einem anderen Graben")
	assert_true(TrenchSite.can_dig_at(squad, Vector3(-25, 0, 0), Vector3.FORWARD), "mit Abstand wieder erlaubt")


func test_refused_trench_keeps_running_work_and_budget() -> void:
	var squad := _pioneers()
	await wait_frames(2)
	squad.execute_engineering(Squad.TASK_BUILD)
	var site := squad.get_engineering_work()
	sandbox.add_wall(squad.get_center() + Vector3.FORWARD * Squad.TRENCH_AHEAD, Vector3(2, 3, 2))
	await wait_frames(1)
	assert_false(squad.execute_engineering(Squad.TASK_DIG), "kein Graben an der Wand")
	assert_eq(squad.get_engineering_work(), site, "Sandsackbau läuft weiter")
	assert_eq(squad.get_fortifications_left(), Squad.MAX_FORTIFICATIONS - 1, "Ablehnung kostet nichts")


func test_trenches_and_sandbags_share_the_limit() -> void:
	var squad := _pioneers()
	await wait_frames(2)
	assert_true(squad.execute_engineering(Squad.TASK_BUILD), "Stellung 1")
	assert_true(squad.execute_engineering(Squad.TASK_DIG), "Graben")
	assert_true(squad.execute_engineering(Squad.TASK_BUILD), "Stellung 2")
	assert_eq(squad.get_fortifications_left(), 0, "zusammen höchstens drei")
	assert_false(squad.execute_engineering(Squad.TASK_DIG), "kein vierter Bau")


func test_dug_ground_stays_bare_only_where_dug_and_map_resource_untouched() -> void:
	var holes_before := flat_data.holes.size()
	terrain.excavate(1, TrenchSite.footprint(Vector3.ZERO, Vector3.FORWARD), func(x: float, z: float, base: float) -> Vector3:
		return Vector3(base - 1.0, 1.0, 0.0) if Vector2(x, z).length() < 1.0 else Vector3(base, 0.0, 0.0))
	assert_eq(flat_data.holes.size(), holes_before, "geladene Geländedaten bleiben unverändert (Neustart)")
	assert_false(terrain.has_fine_patch_at(0.0, 0.0), "ausgehobene Kachel sperrt nicht die ganze Fläche für Gras")
	assert_true(terrain.mask_at(0.0, 0.0).r > 0.8, "Grabensohle ist kahl")
	assert_almost(terrain.mask_at(6.0, 6.0).r, 0.0, 0.01, "daneben wächst weiter Gras")
	assert_almost(terrain.height_at(0.0, 0.0), -1.0, 0.01, "Höhe abgesenkt")
	assert_almost(terrain.height_at(9.0, 0.0), 0.0, 0.01, "Umgebung unverändert")
	assert_almost(_ray_down(15.0, 15.0).y, 0.0, 0.01, "grobes Gelände um die Kachel bleibt geschlossen")
	assert_almost(_ray_down(25.0, 0.5).y, 0.0, 0.01, "Nachbarkachel des groben Rasters")


func test_dig_command_and_key() -> void:
	assert_true(InputMap.has_action("dig_trench"), "Taste für Graben registriert")
	var command := EngineeringCommand.new(Squad.TASK_DIG)
	assert_eq(command.get_order_kind(), &"dig", "Befehlsart")
	assert_eq(command.describe(), "Schützengraben ausheben", "Beschreibung")
	assert_not_null(CommandIcons.texture(&"dig"), "Piktogramm")
