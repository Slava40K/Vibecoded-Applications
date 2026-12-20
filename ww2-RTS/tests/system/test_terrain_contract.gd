extends "res://tests/framework/map_case.gd"
## Block G: Gelände-Vertrag auf der echten Karte (HANDOFF.md, „Gelände").
##
## Runde 5 (20.12.): Die Karte ist jetzt 1000 × 1000 m mit 2-m-Grundraster und feineren
## Teilrastern (patches). Der Abschnitt „Gelände" in HANDOFF.md nennt noch 400 m, 1-m-Raster,
## Hügel bis 7,5 m und sechs Häuser. Die Tests lesen Größe und Raster deshalb aus den Daten;
## feste Zahlen stehen nur dort, wo der Vertrag sie nennt, und sind als offen markiert.


## Halbe Kantenlänge des Geländes in Metern.
func _half() -> float:
	return terrain.data.size * 0.5

var terrain: Terrain


func before_all() -> void:
	await super.before_all()
	terrain = get_tree().get_first_node_in_group(&"terrain") as Terrain


## Senkrechter Strahl nur gegen die Geländekollision; NAN, wenn nichts getroffen.
func _ray_height(x: float, z: float) -> float:
	var space := terrain.get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	for i in 12:
		var query := PhysicsRayQueryParameters3D.create(Vector3(x, 60.0, z), Vector3(x, -60.0, z), terrain.collision_layer)
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return NAN
		if hit.collider == terrain:
			return (hit.position as Vector3).y
		exclude.append(hit.rid)
	return NAN


func test_terrain_exists_and_is_in_groups() -> void:
	assert_not_null(terrain, "Terrain in Gruppe terrain")
	assert_true(terrain.is_in_group(&"ground"), "auch in Gruppe ground")
	assert_eq(terrain.collision_layer & PhysicsLayers.WORLD, PhysicsLayers.WORLD, "Kollision auf Ebene 1 (Welt)")
	assert_not_null(terrain.data, "Höhendaten geladen")
	assert_eq(terrain.data.heights.size(), terrain.data.resolution * terrain.data.resolution, "Höhenraster vollständig")
	assert_almost(terrain.data.size, 1000.0, 0.01, "Karte 1000 × 1000 m (Gameplay, 20.12.)")
	assert_true(terrain.data.get_step() <= 2.0 + 0.001, "Grundraster höchstens 2 m (gemessen %.2f m)" % terrain.data.get_step())
	for patch in terrain.patches:
		if patch:
			assert_true(patch.get_step() <= terrain.data.get_step() + 0.001, "Teilraster ist nicht gröber als das Grundraster")
			assert_eq(patch.heights.size(), patch.resolution * patch.resolution, "Teilraster vollständig")


func test_height_at_matches_ray_on_integer_coordinates() -> void:
	# Runde 5: Rasterpunkte sind Vielfache des Grundrasters (2 m), nicht mehr jede ganze Zahl.
	var step := terrain.data.get_step()
	var worst := 0.0
	var worst_at := Vector2.ZERO
	var misses := PackedStringArray()
	var n := int((_half() - 10.0) / step / 25.0)  # rund 50 × 50 Stichproben
	for i in range(-25, 26):
		for j in range(-25, 26):
			var x := i * n * step
			var z := j * n * step
			var ray := _ray_height(x, z)
			if is_nan(ray):
				misses.append("(%.0f, %.0f)" % [x, z])
				continue
			var d := absf(ray - terrain.height_at(x, z))
			if d > worst:
				worst = d
				worst_at = Vector2(x, z)
	assert_eq(misses.size(), 0, "Strahl trifft auf Rasterpunkten das Gelände; verfehlt: %s" % ", ".join(misses.slice(0, 8)))
	assert_true(worst <= 0.05, "height_at = Kollision auf Rasterpunkten (größte Abweichung %.3f m bei %s)" % [worst, worst_at])


func test_height_at_matches_ray_between_grid_points() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var worst := 0.0
	var misses := 0
	for i in 400:
		var x := rng.randf_range(-_half() + 5.0, _half() - 5.0)
		var z := rng.randf_range(-_half() + 5.0, _half() - 5.0)
		var ray := _ray_height(x, z)
		if is_nan(ray):
			misses += 1
			continue
		worst = maxf(worst, absf(ray - terrain.height_at(x, z)))
	assert_eq(misses, 0, "Strahl trifft überall das Gelände")
	# Bilineare Höhe und Dreiecksfläche weichen in einer Zelle höchstens um die Verwindung ab.
	assert_true(worst <= 0.3, "height_at folgt der Kollision (größte Abweichung %.3f m)" % worst)


func test_height_at_edge_and_outside() -> void:
	var h := _half()
	for p: Vector2 in [Vector2(-h, -h), Vector2(h, h), Vector2(-h, h), Vector2(h, -h), Vector2(0, h), Vector2(h, 0)]:
		assert_true(is_finite(terrain.height_at(p.x, p.y)), "Kartenrand %s: endliche Höhe" % p)
	assert_almost(terrain.height_at(-h - 300.0, 0.0), terrain.height_at(-h, 0.0), 0.01, "außerhalb (x): Randhöhe")
	assert_almost(terrain.height_at(30.0, h + 400.0), terrain.height_at(30.0, h), 0.01, "außerhalb (z): Randhöhe")


func test_height_range() -> void:
	var lo := INF
	var hi := -INF
	for h in terrain.data.heights:
		lo = minf(lo, h)
		hi = maxf(hi, h)
	# HANDOFF nennt noch „Hügel bis etwa 7,5 m, Senken bis etwa −4,7 m" (400-m-Karte).
	# Gemessen auf der großen Karte: rund 15,8 m und −7,3 m (offene Frage an Graphics).
	# Geprüft wird nur noch ein plausibler Bereich.
	assert_between(hi, 3.0, 25.0, "höchster Punkt plausibel (gemessen %.2f m)" % hi)
	assert_between(lo, -10.0, -1.2, "tiefster Punkt plausibel, mindestens Grabensohle (gemessen %.2f m)" % lo)


func test_spawn_zones_are_flat_at_zero() -> void:
	# Runde 5: Spawnzonen über die Marker unter SpawnPoints.
	var centers: Array[Vector3] = []
	for k in GameSetup.PLAYER_SQUADS:
		var m := scene.get_node_or_null(NodePath("SpawnPoints/" + GameSetup.PLAYER_SQUADS[k][0])) as Node3D
		centers.append(m.global_position if m else GameSetup.PLAYER_SQUADS[k][1])
	for center: Vector3 in centers:
		for dx in range(-8, 9, 4):
			for dz in range(-6, 7, 4):
				assert_almost(terrain.height_at(center.x + dx, center.z + dz), 0.0, 0.05,
						"Spawnzone eben bei (%d, %d)" % [center.x + dx, center.z + dz])
	for squad in player_squads():
		for soldier in squad.alive_soldiers():
			assert_almost(soldier.global_position.y, 0.0, 0.1, "Spieler-Soldat steht auf y = 0")


func test_village_is_flat_at_zero() -> void:
	var houses := scene.get_node("Navigation/Village").get_children()
	# HANDOFF nennt sechs Häuser (400-m-Karte); die große Karte hat mehr.
	assert_true(houses.size() >= 6, "mindestens sechs Häuser (%d)" % houses.size())
	for house: Node3D in houses:
		assert_almost(house.global_position.y, 0.0, 0.05, "%s steht auf y = 0" % house.name)
		for offset: Vector3 in [Vector3.ZERO, Vector3(6, 0, 0), Vector3(-6, 0, 0), Vector3(0, 0, 6), Vector3(0, 0, -6)]:
			var p := house.global_position + offset
			assert_almost(terrain.height_at(p.x, p.z), 0.0, 0.05, "Dorf eben bei %s (%s)" % [house.name, offset])


## Höhe der obersten begehbaren Fläche (Ebene Welt) an der Stelle [param p].
func _walk_height(p: Vector3) -> float:
	var space := terrain.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 20.0, p - Vector3.UP * 20.0, PhysicsLayers.WORLD))
	return (hit.position as Vector3).y if not hit.is_empty() else NAN


## Runde 6: Gräben sind seit dem Kartengenerator (20.12.) Teil des Geländes; es gibt keine
## Graben-Bausteine unter Navigation/Fortifications mehr. Geprüft wird über die hohen
## Deckungspunkte unter TrenchCover (Feuerstellungen auf der Grabensohle).
func _trench_high_covers() -> Array[CoverPoint]:
	var result: Array[CoverPoint] = []
	var root := scene.get_node_or_null(^"TrenchCover")
	if root == null:
		return result
	for node in root.get_children():
		var cover := node as CoverPoint
		if cover and cover.is_standing_cover():
			result.append(cover)
	return result


## Natürliche Geländehöhe neben einem Graben: Mittel aus 7 m vor und 7 m hinter
## [param cover] (außerhalb von Wand und Brustwehr, Kartengenerator REACH = 6 m).
func _natural_ground(cover: CoverPoint) -> float:
	var a := cover.global_position + cover.get_facing() * 7.0
	var b := cover.global_position - cover.get_facing() * 7.0
	return (terrain.height_at(a.x, a.z) + terrain.height_at(b.x, b.z)) / 2.0


## Runde 6: Gräben liegen jetzt im hügeligen Gelände; die Sohle ist 1,2 m unter dem
## Gelände an der Grabenmitte (tools/map_builder/trenches.py, DEPTH), nicht mehr bei
## y = −1,2. Geprüft: Die hohen Deckungsplätze stehen auf der begehbaren Sohle, und
## die Gräben sind im Mittel 1,2 m und überall mindestens 0,5 m tief.
func test_trench_floor_about_1_2_m_below_ground() -> void:
	var covers := _trench_high_covers()
	assert_true(covers.size() >= 10, "Gräben haben hohe Deckungsplätze (%d)" % covers.size())
	var floating := PackedStringArray()
	var shallow := PackedStringArray()
	var depths: Array[float] = []
	for cover in covers:
		var p := cover.global_position
		var walk := _walk_height(p)
		if is_nan(walk) or absf(walk - p.y) > 0.1:
			floating.append("%s (Sohle %.2f, Punkt %.2f)" % [cover.name, walk, p.y])
		var depth := _natural_ground(cover) - p.y
		depths.append(depth)
		if depth < 0.5:
			shallow.append("%s bei (%.0f, %.0f): %.2f m" % [cover.name, p.x, p.z, depth])
	depths.sort()
	assert_eq(floating.size(), 0, "hohe Deckungsplätze stehen auf der Sohle: %s" % ", ".join(floating.slice(0, 8)))
	if not depths.is_empty():
		assert_almost(depths[depths.size() / 2], 1.2, 0.1, "Gräben im Mittel 1,2 m tief")
	assert_eq(shallow.size(), 0, "jeder Grabenplatz mindestens 0,5 m tief: %s" % ", ".join(shallow.slice(0, 8)))


## Ein Stehender (ca. 1,7 m) in einer hohen Deckung ist nur geschützt, wenn vor ihm
## (Blickrichtung, bis 4 m) Wand und Brustwehr mindestens 1,2 m über die Sohle reichen.
func test_trench_wall_in_front_of_fire_positions() -> void:
	var open := PackedStringArray()
	for cover in _trench_high_covers():
		var p := cover.global_position
		var highest := -INF
		for step in range(1, 41):
			highest = maxf(highest, _walk_height(p + cover.get_facing() * step * 0.1))
		if highest - p.y < 1.2:
			open.append("%s bei (%.1f, %.1f): %.2f m" % [cover.name, p.x, p.z, highest - p.y])
	assert_eq(open.size(), 0, "Feuerstellungen ohne Wand davor (%d): %s" % [open.size(), ", ".join(open)])


func test_slopes_at_most_40_degrees_outside_craters() -> void:
	var data := terrain.data
	var res := data.resolution
	var step := data.get_step()
	# Runde 6: Die alten Graben-Knoten gibt es nicht mehr (Kartengenerator). Die
	# Prüfung läuft deshalb auch über die Gräben; ausgenommen sind nur Krater.
	var craters: Array[Vector2] = []
	if scene.has_node("Craters"):
		for node: Node3D in scene.get_node("Craters").get_children():
			var local := terrain.to_local(node.global_position)
			craters.append(Vector2(local.x, local.z))
	var limit := tan(deg_to_rad(40.0)) * step
	var steep := 0
	var steepest := 0.0
	var example := Vector2.ZERO
	for j in res - 1:
		for i in res - 1:
			var k := j * res + i
			var d := maxf(absf(data.heights[k + 1] - data.heights[k]), absf(data.heights[k + res] - data.heights[k]))
			if d <= limit:
				continue
			var p := Vector2(i * step - data.size * 0.5, j * step - data.size * 0.5)
			var excluded := false
			for c in craters:
				if p.distance_to(c) < 8.0:
					excluded = true
			if excluded:
				continue
			steep += 1
			if d > steepest:
				steepest = d
				example = p
	assert_eq(steep, 0, "Hänge höchstens 40° außerhalb von Kratern: %d steilere Rasterkanten, steilste %.0f° bei %s"
			% [steep, rad_to_deg(atan(steepest / step)), example])


func test_soldiers_can_walk_on_terrain_collision() -> void:
	for squad in enemy_squads():
		for soldier in squad.alive_soldiers():
			var p := soldier.global_position
			assert_true(p.y >= terrain.height_at(p.x, p.z) - 0.15, "%s steht nicht unter dem Gelände" % soldier.name)
			assert_true(p.y <= terrain.height_at(p.x, p.z) + 0.6, "%s schwebt nicht über dem Gelände" % soldier.name)
