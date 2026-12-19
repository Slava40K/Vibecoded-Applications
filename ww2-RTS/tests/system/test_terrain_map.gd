extends "res://tests/framework/map_case.gd"
## Systemtests für das Gelände der echten Karte (Navigation/Ground, Klasse Terrain,
## assets/terrain/test_map_terrain.tres), die Gräben und die Krater-Deckungspunkte.
##
## Spezifikation: HANDOFF.md, Abschnitt "Gelände (Graphics-Modelling, 19.12.)":
## - Navigation/Ground ist ein Terrain (StaticBody3D, Ebene 1, Gruppen "ground" und
##   "terrain"), Mesh und ConcavePolygonShape3D aus den Daten (1-m-Raster),
##   Bodenhöhe über Terrain.height_at(x, z).
## - Eben auf y = 0: Dorf, Straßen, Spawnzonen, Grabenlinien. Sonst Hügel bis etwa
##   7,5 m und Senken bis etwa −3,7 m, Hänge ≤ 40° (meist unter 10°).
## - Gräben: Sohle y = −1,2, Brustwehr +0,3, Rampe nach hinten je Segment.
##   CoverPoints HIGH auf y = −1,2.
## - Krater: Knoten Craters mit CoverPoints (LOW, 0,5) am inneren Hang großer
##   Krater, je einer nach Norden und Süden.
## - Decals gibt es nicht mehr; Wege und Felder sind Farbmasken.
##
## Erreichbarkeit aller Deckungspunkte (waagerecht) und "nicht in Wänden" prüft
## bereits tests/system/test_map_integrity.gd; hier geht es um Höhen und Gräben.

const TERRAIN_DATA_PATH: String = "res://assets/terrain/test_map_terrain.tres"
## Farbmasken: Byte 0 = Weg/Schlamm (255 = Weg), Byte 2 = Krater.
const MASK_ROAD: int = 0

var terrain: Terrain
var data: TerrainData
var trenches: Array[Node3D] = []


func before_all() -> void:
	await super.before_all()
	terrain = scene.get_node_or_null("Navigation/Ground") as Terrain
	data = terrain.data if terrain else null
	for node in get_tree().get_nodes_in_group(&"trenches"):
		trenches.append(node as Node3D)
	# Kein Gefecht während der Geländetests.
	for squad in SquadRegistry.get_all():
		squad.execute_fire_mode(true)


func _space() -> PhysicsDirectSpaceState3D:
	return scene.get_viewport().world_3d.direct_space_state


func _nav_map() -> RID:
	return scene.get_viewport().world_3d.navigation_map


## Erster Treffer eines senkrechten Strahls auf der Weltebene; leeres Dictionary ohne Treffer.
func _ray_down(x: float, z: float, from_y: float = 60.0, exclude: Array[RID] = []) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, -30.0, z), PhysicsLayers.WORLD)
	query.exclude = exclude
	return _space().intersect_ray(query)


## Höhe der Gelände-Kollision unter (x, z); Häuser, Gräben und Sandsäcke darüber
## werden übersprungen. NAN, wenn das Gelände dort keine Kollision hat.
func _terrain_collision_height(x: float, z: float) -> float:
	var exclude: Array[RID] = []
	for attempt in 8:
		var hit := _ray_down(x, z, 60.0, exclude)
		if hit.is_empty():
			return NAN
		if hit["collider"] == terrain:
			return (hit["position"] as Vector3).y
		exclude.append(hit["rid"])
	return NAN


## Liegt (x, z) im ausgehobenen Bereich eines Grabensegments (Sohle, Wände, Rampe)?
func _in_trench_footprint(x: float, z: float) -> bool:
	for trench in trenches:
		var local := trench.to_local(Vector3(x, 0.0, z))
		if absf(local.x) <= 7.5 and local.z >= -3.0 and local.z <= 5.0:
			return true
	return false


func _h(i: int, j: int) -> float:
	return data.heights[j * data.resolution + i]


func _world(i: int) -> float:
	return -data.size * 0.5 + i * data.get_step()


func _path_length(path: PackedVector3Array) -> float:
	var length := 0.0
	for k in range(1, path.size()):
		length += path[k - 1].distance_to(path[k])
	return length


# ================================================================ Knoten und Daten

func test_ground_node_is_terrain() -> void:
	assert_not_null(terrain, "Navigation/Ground ist ein Terrain")
	if terrain == null:
		return
	assert_true(terrain is StaticBody3D, "StaticBody3D")
	assert_true(terrain.is_in_group(&"ground"), "Gruppe 'ground' (Oberfläche für Einschläge)")
	assert_true(terrain.is_in_group(&"terrain"), "Gruppe 'terrain' (Bodenhöhe für andere Skripte)")
	assert_eq(terrain.collision_layer, PhysicsLayers.WORLD, "Kollisionsebene 1 (Welt): sperrt Sicht und Kugeln, trägt Soldaten")
	assert_eq(get_tree().get_nodes_in_group(&"terrain").size(), 1, "genau ein Gelände in der Gruppe 'terrain'")
	assert_true(terrain.get_parent() is NavRegion, "liegt unter Navigation (geht ins Navigationsnetz ein)")
	assert_almost(terrain.global_position, Vector3.ZERO, 0.0001, "am Ursprung")
	assert_true(terrain.global_basis.is_equal_approx(Basis.IDENTITY), "nicht gedreht oder skaliert")
	assert_eq(Surface.of(terrain), Surface.GROUND, "Einschläge im Gelände klingen nach 'ground'")


func test_terrain_has_mesh_and_concave_collision() -> void:
	if terrain == null:
		fail("kein Terrain")
		return
	var mesh_instance := terrain.get_node_or_null("TerrainMesh") as MeshInstance3D
	var collision := terrain.get_node_or_null("TerrainCollision") as CollisionShape3D
	assert_not_null(mesh_instance, "Mesh zur Laufzeit gebaut")
	assert_not_null(collision, "Kollision zur Laufzeit gebaut")
	if collision:
		assert_true(collision.shape is ConcavePolygonShape3D, "ConcavePolygonShape3D")
	if mesh_instance and mesh_instance.mesh:
		assert_not_null(mesh_instance.mesh.surface_get_material(0), "Gelände-Material gesetzt")
		assert_almost(mesh_instance.mesh.get_aabb().size.x, 400.0, 0.01, "400 m breit")
		assert_almost(mesh_instance.mesh.get_aabb().size.z, 400.0, 0.01, "400 m tief")


func test_terrain_data_resource() -> void:
	assert_not_null(data, "Geländedaten gesetzt")
	if data == null:
		return
	assert_eq(data.resource_path, TERRAIN_DATA_PATH, "Daten aus assets/terrain/test_map_terrain.tres")
	assert_eq(data.size, 400.0, "Karte 400 × 400 m")
	assert_eq(data.resolution, 401, "401 Punkte je Seite")
	assert_almost(data.get_step(), 1.0, 0.000001, "1-m-Raster")
	assert_eq(data.heights.size(), 401 * 401, "eine Höhe je Rasterpunkt")
	assert_eq(data.masks.size(), 401 * 401 * 3, "drei Maskenbytes je Rasterpunkt (Weg, Feld, Krater)")
	for h in data.heights:
		if is_nan(h) or is_inf(h):
			fail("Höhen enthalten NaN/INF")
			break


func test_no_decals_node() -> void:
	assert_null(scene.get_node_or_null("Decals"), "Knoten 'Decals' gibt es nicht mehr (Wege und Felder sind Farbmasken)")
	var road := 0
	var field := 0
	var crater := 0
	for k in data.resolution * data.resolution:
		if data.masks[k * 3] == 255:
			road += 1
		if data.masks[k * 3 + 1] > 0:
			field += 1
		if data.masks[k * 3 + 2] > 0:
			crater += 1
	assert_true(road > 1000, "Wege sind als Maske gemalt (%d Punkte)" % road)
	assert_true(field > 1000, "Felder sind als Maske gemalt (%d Punkte)" % field)
	assert_true(crater > 100, "Krater sind als Maske gemalt (%d Punkte)" % crater)


# ================================================================ Höhen

func test_heights_within_documented_range() -> void:
	var lowest := INF
	var highest := -INF
	for h in data.heights:
		lowest = minf(lowest, h)
		highest = maxf(highest, h)
	assert_true(highest <= 7.6, "höchster Punkt nicht über etwa 7,5 m (%.2f m)" % highest)
	assert_true(lowest >= -3.8, "tiefster Punkt nicht unter etwa −3,7 m (%.2f m)" % lowest)
	assert_true(highest >= 5.0, "es gibt Hügel (%.2f m)" % highest)
	assert_true(lowest <= -2.0, "es gibt Senken (%.2f m)" % lowest)


func test_extremes_match_handoff() -> void:
	# HANDOFF: "Hügel bis etwa 7,5 m und Senken bis etwa −3,7 m".
	var lowest := INF
	var highest := -INF
	for h in data.heights:
		lowest = minf(lowest, h)
		highest = maxf(highest, h)
	assert_almost(highest, 7.5, 0.5, "höchster Hügel etwa 7,5 m")
	assert_almost(lowest, -3.7, 0.5, "tiefste Senke etwa −3,7 m")


func test_map_border_is_level_with_outer_ground() -> void:
	var n := data.resolution
	var worst := 0.0
	for k in n:
		worst = maxf(worst, maxf(maxf(absf(_h(k, 0)), absf(_h(k, n - 1))), maxf(absf(_h(0, k)), absf(_h(n - 1, k)))))
	assert_almost(worst, 0.0, 0.001, "am Kartenrand liegt das Gelände auf y = 0 (dort schließt die Randfläche an)")
	var outer := scene.get_node_or_null("OuterGround") as Node3D
	assert_not_null(outer, "Randfläche OuterGround vorhanden")
	if outer:
		for child in outer.get_children():
			assert_almost((child as Node3D).global_position.y, 0.0, 0.001, "Randfläche %s auf y = 0" % child.name)


func test_slopes_at_most_40_degrees() -> void:
	# Je Rasterzelle zwei Dreiecke wie im Mesh (a-b-c und b-d-c). Die ausgehobenen
	# Gräben sind ausgenommen: ihre Wände sind absichtlich steil.
	var n := data.resolution
	var limit := tan(deg_to_rad(40.0)) + 0.0005
	var gentle_limit := tan(deg_to_rad(10.0))
	var steep := PackedStringArray()
	var steepest := 0.0
	var gentle := 0
	var total := 0
	for j in n - 1:
		for i in n - 1:
			var a := _h(i, j)
			var b := _h(i + 1, j)
			var c := _h(i, j + 1)
			var d := _h(i + 1, j + 1)
			var g1 := Vector2(b - a, c - a).length()
			var g2 := Vector2(d - c, d - b).length()
			var g := maxf(g1, g2)
			if _in_trench_footprint(_world(i) + 0.5, _world(j) + 0.5):
				continue
			total += 1
			if g <= gentle_limit:
				gentle += 1
			if g > steepest:
				steepest = g
			if g > limit:
				steep.append("(%d, %d): %.1f°" % [int(_world(i)), int(_world(j)), rad_to_deg(atan(g))])
	assert_eq(steep.size(), 0, "Hänge über 40° (steilster %.2f°): %s" % [rad_to_deg(atan(steepest)), steep.slice(0, 8)])
	assert_true(float(gentle) / float(total) >= 0.8, "die meisten Hänge sind flacher als 10° (%.0f %%)" % (100.0 * gentle / total))


# ================================================================ Ebene Bereiche (y = 0)

## Größte Abweichung von y = 0 an allen Rasterpunkten, für die [param inside](x, z) gilt
## (ohne ausgehobene Gräben). Liefert [Abweichung, x, z, Anzahl geprüfter Punkte].
func _worst_deviation(x0: float, x1: float, z0: float, z1: float, inside: Callable) -> Array:
	var worst := 0.0
	var wx := 0.0
	var wz := 0.0
	var count := 0
	var half := data.size * 0.5
	for j in range(int(maxf(z0, -half) + half), int(minf(z1, half) + half) + 1):
		for i in range(int(maxf(x0, -half) + half), int(minf(x1, half) + half) + 1):
			var x := _world(i)
			var z := _world(j)
			if not inside.call(x, z) or _in_trench_footprint(x, z):
				continue
			count += 1
			if absf(_h(i, j)) > worst:
				worst = absf(_h(i, j))
				wx = x
				wz = z
	return [worst, wx, wz, count]


func test_spawn_zones_are_flat() -> void:
	var spawns: Array[Vector3] = []
	for k in GameSetup.PLAYER_SQUADS:
		spawns.append(GameSetup.PLAYER_SQUADS[k])
	for k in GameSetup.ENEMY_SQUADS:
		spawns.append(GameSetup.ENEMY_SQUADS[k][0])
	assert_eq(spawns.size(), 4, "vier Startpunkte")
	for p in spawns:
		var result := _worst_deviation(p.x - 10.0, p.x + 10.0, p.z - 10.0, p.z + 10.0,
			func(x: float, z: float) -> bool: return Vector2(x - p.x, z - p.z).length() <= 10.0)
		assert_true(result[3] > 100, "Punkte um den Startpunkt %s geprüft (%d)" % [p, result[3]])
		assert_almost(result[0], 0.0, 0.011, "Spawnzone (10 m um %s) eben auf y = 0; größte Abweichung bei (%d, %d)" % [p, int(result[1]), int(result[2])])
		assert_almost(p.y, 0.0, 0.0001, "Startpunkt %s selbst auf y = 0" % p)


func test_trench_lines_are_flat() -> void:
	assert_eq(trenches.size(), 10, "zwei Grabenlinien mit je fünf Segmenten")
	for trench in trenches:
		var p := trench.global_position
		var result := _worst_deviation(p.x - 5.0, p.x + 5.0, p.z - 8.0, p.z + 8.0, func(_x: float, _z: float) -> bool: return true)
		assert_true(result[3] > 50, "Punkte vor und hinter %s geprüft (%d)" % [trench.name, result[3]])
		assert_almost(result[0], 0.0, 0.011, "Gelände vor und hinter %s eben auf y = 0; größte Abweichung bei (%d, %d)" % [trench.name, int(result[1]), int(result[2])])
		assert_almost(p.y, 0.0, 0.0001, "%s steht auf y = 0" % trench.name)


func test_houses_stand_on_flat_ground() -> void:
	var houses := get_tree().get_nodes_in_group(&"buildings")
	assert_eq(houses.size(), 6, "sechs Häuser im Dorf")
	for node in houses:
		var p := (node as Node3D).global_position
		var result := _worst_deviation(p.x - 8.0, p.x + 8.0, p.z - 8.0, p.z + 8.0,
			func(x: float, z: float) -> bool: return Vector2(x - p.x, z - p.z).length() <= 8.0)
		assert_almost(result[0], 0.0, 0.011, "Dorf: Boden 8 m um %s eben auf y = 0; größte Abweichung bei (%d, %d)" % [node.name, int(result[1]), int(result[2])])
		assert_almost(p.y, 0.0, 0.0001, "%s steht auf y = 0" % node.name)


func test_roads_are_flat() -> void:
	# Straße = Rasterpunkte mit voller Weg-Maske (255; 136 ist der Schlamm um die Gräben).
	var n := data.resolution
	var off := 0
	var total := 0
	var worst := 0.0
	var where := Vector2.ZERO
	for j in n:
		for i in n:
			if data.masks[(j * n + i) * 3 + MASK_ROAD] != 255 or _in_trench_footprint(_world(i), _world(j)):
				continue
			total += 1
			var h := absf(_h(i, j))
			if h > 0.011:
				off += 1
			if h > worst:
				worst = h
				where = Vector2(_world(i), _world(j))
	assert_true(total > 2000, "Straßenpunkte gefunden (%d)" % total)
	assert_eq(off, 0, "Straßen eben auf y = 0: %d von %d Punkten weichen ab, am stärksten %.2f m bei (%d, %d)" % [off, total, worst, int(where.x), int(where.y)])


# ================================================================ height_at und Kollision

func test_height_at_matches_data_on_grid() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1944
	for k in 300:
		var i := rng.randi_range(0, data.resolution - 2)
		var j := rng.randi_range(0, data.resolution - 2)
		assert_almost(terrain.height_at(_world(i), _world(j)), _h(i, j), 0.0005, "height_at am Rasterpunkt (%d, %d)" % [int(_world(i)), int(_world(j))])


func test_height_at_matches_collision_random_samples() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 19431219
	var misses := 0
	var checked := 0
	for k in 500:
		var x := rng.randf_range(-199.5, 199.5)
		var z := rng.randf_range(-199.5, 199.5)
		var ray := _terrain_collision_height(x, z)
		if is_nan(ray):
			misses += 1
			continue
		var i := int(x + 200.0)
		var j := int(z + 200.0)
		# Dreiecke und bilineare Höhe unterscheiden sich in einer Zelle höchstens um |a + d − b − c| / 4.
		var tolerance := absf(_h(i, j) + _h(i + 1, j + 1) - _h(i + 1, j) - _h(i, j + 1)) / 4.0 + 0.02
		assert_almost(ray, terrain.height_at(x, z), tolerance, "Kollision = height_at bei (%.1f, %.1f)" % [x, z])
		checked += 1
	assert_eq(misses, 0, "überall auf der Karte hat das Gelände Kollision (%d Lücken)" % misses)
	assert_eq(checked, 500, "500 Stichproben")


func test_height_at_matches_collision_on_hills_and_in_craters() -> void:
	# Gezielt die höchsten und tiefsten Punkte samt Umgebung.
	var n := data.resolution
	var top := Vector2i.ZERO
	var bottom := Vector2i.ZERO
	for j in range(2, n - 2):
		for i in range(2, n - 2):
			if _h(i, j) > _h(top.x, top.y):
				top = Vector2i(i, j)
			if _h(i, j) < _h(bottom.x, bottom.y):
				bottom = Vector2i(i, j)
	for center: Vector2i in [top, bottom]:
		for dj in range(-2, 2):
			for di in range(-2, 2):
				var i := center.x + di
				var j := center.y + dj
				var x := _world(i) + 0.31
				var z := _world(j) + 0.57
				var ray := _terrain_collision_height(x, z)
				var tolerance := absf(_h(i, j) + _h(i + 1, j + 1) - _h(i + 1, j) - _h(i, j + 1)) / 4.0 + 0.02
				assert_false(is_nan(ray), "Kollision bei (%.1f, %.1f)" % [x, z])
				if not is_nan(ray):
					assert_almost(ray, terrain.height_at(x, z), tolerance, "Kollision = height_at bei (%.1f, %.1f)" % [x, z])


func test_height_outside_the_map_is_border_height() -> void:
	for p: Vector2 in [Vector2(-250, 0), Vector2(250, 0), Vector2(0, -250), Vector2(0, 250), Vector2(1e5, -1e5), Vector2(-1e5, 1e5)]:
		var h := terrain.height_at(p.x, p.y)
		assert_false(is_nan(h) or is_inf(h), "Höhe außerhalb bei %s ist endlich" % p)
		assert_almost(h, 0.0, 0.001, "außerhalb der Karte bei %s: Randhöhe 0" % p)
	assert_almost(terrain.height_at(200.0, 200.0), 0.0, 0.001, "genau in der Ecke")
	assert_true(is_nan(_terrain_collision_height(230.0, 0.0)), "außerhalb der 400 m gibt es keine Gelände-Kollision (Randfläche ist nur Optik)")


func test_navmesh_follows_the_terrain() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var checked := 0
	var worst := 0.0
	for k in 400:
		var x := rng.randf_range(-185.0, 185.0)
		var z := rng.randf_range(-185.0, 185.0)
		if _in_trench_footprint(x, z):
			continue
		var ground := terrain.height_at(x, z)
		var closest := NavigationServer3D.map_get_closest_point(_nav_map(), Vector3(x, ground, z))
		if Vector2(closest.x - x, closest.z - z).length() > 0.15:
			continue   # Hindernis (Haus, Baum, Zaun) oder zu steil
		checked += 1
		worst = maxf(worst, absf(closest.y - ground))
		# Das gebackene Netz liegt wegen seiner Rasterung (Zellhöhe 0,25 m) bis knapp 1 m über dem Boden.
		assert_between(closest.y - ground, -0.3, 1.0, "Navigationsnetz folgt der Geländehöhe bei (%.1f, %.1f), Gelände %.2f m" % [x, z, ground])
	assert_true(checked >= 250, "begehbare Stichproben (%d von 400), größte Abweichung %.2f m" % [checked, worst])


func test_navmesh_covers_hills_and_hollows() -> void:
	var covered_high := 0
	var covered_low := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 78
	for k in 4000:
		var x := rng.randf_range(-185.0, 185.0)
		var z := rng.randf_range(-185.0, 185.0)
		var ground := terrain.height_at(x, z)
		if ground < 3.0 and ground > -1.5:
			continue
		if _in_trench_footprint(x, z):
			continue
		var closest := NavigationServer3D.map_get_closest_point(_nav_map(), Vector3(x, ground, z))
		if Vector2(closest.x - x, closest.z - z).length() < 0.15 and closest.y - ground > -0.3 and closest.y - ground < 1.0:
			if ground >= 3.0:
				covered_high += 1
			else:
				covered_low += 1
	assert_true(covered_high >= 20, "Soldaten können auf die Hügel (über 3 m): %d begehbare Stichproben" % covered_high)
	assert_true(covered_low >= 3, "Soldaten können in die Senken und Krater (unter −1,5 m): %d begehbare Stichproben" % covered_low)


# ================================================================ Gräben

func test_trench_segments_layout() -> void:
	var player := 0
	var enemy := 0
	for trench in trenches:
		assert_true(trench.scene_file_path.ends_with("trench.tscn"), "%s ist ein Baustein trench.tscn" % trench.name)
		var front := -trench.global_basis.z
		if trench.global_position.z > 0.0:
			player += 1
			assert_almost(front, Vector3(0, 0, -1), 0.01, "%s (Spieler, Süden) zeigt nach Norden zum Gegner" % trench.name)
		else:
			enemy += 1
			assert_almost(front, Vector3(0, 0, 1), 0.01, "%s (Gegner, Norden) zeigt nach Süden zum Spieler" % trench.name)
		var body := trench.get_node_or_null("Earthworks") as StaticBody3D
		assert_not_null(body, "%s hat den Kollisionskörper Earthworks" % trench.name)
		if body:
			assert_eq(body.collision_layer, PhysicsLayers.WORLD, "%s auf Ebene 1 (Welt)" % trench.name)
		assert_eq(Surface.of(body), Surface.EARTH, "%s: Einschläge klingen nach Erde" % trench.name)
	assert_eq(player, 5, "fünf Segmente der Spielerlinie")
	assert_eq(enemy, 5, "fünf Segmente der Gegnerlinie")


func test_trench_floor_at_minus_1_2() -> void:
	for trench in trenches:
		for lx: float in [-4.6, -2.3, 0.0, 2.3, 4.6]:
			for lz: float in [-0.6, 0.0, 0.6]:
				var p := trench.to_global(Vector3(lx, 0.0, lz))
				var hit := _ray_down(p.x, p.z, 0.2)
				assert_false(hit.is_empty(), "%s: Sohle hat Kollision bei lokal (%.1f, %.1f)" % [trench.name, lx, lz])
				if not hit.is_empty():
					assert_almost((hit["position"] as Vector3).y, -1.2, 0.02, "%s: Grabensohle auf y = −1,2 bei lokal (%.1f, %.1f)" % [trench.name, lx, lz])


func test_terrain_is_dug_out_below_the_trench_floor() -> void:
	# Das Gelände muss unter der Sohle liegen, sonst ragt es in den Graben und
	# Soldaten stünden auf dem Gelände statt auf der Sohle.
	for trench in trenches:
		for lx: float in [-4.9, -3.0, -1.0, 0.0, 1.0, 3.0, 4.9]:
			for lz: float in [-0.75, -0.4, 0.0, 0.4, 0.75]:
				var p := trench.to_global(Vector3(lx, 0.0, lz))
				var ground := terrain.height_at(p.x, p.z)
				assert_true(ground <= -1.2, "%s: Gelände unter der Sohle bei lokal (%.1f, %.2f): %.2f m" % [trench.name, lx, lz, ground])
				assert_true(ground >= -1.7, "%s: keine tiefe Grube unter der Sohle bei lokal (%.1f, %.2f): %.2f m" % [trench.name, lx, lz, ground])


func test_trench_parapet_at_plus_0_3() -> void:
	for trench in trenches:
		for lx: float in [-4.6, -2.3, 0.0, 2.3, 4.6]:
			var p := trench.to_global(Vector3(lx, 0.0, -1.5))
			var hit := _ray_down(p.x, p.z, 3.0)
			assert_false(hit.is_empty(), "%s: Brustwehr hat Kollision bei lokal x = %.1f" % [trench.name, lx])
			if not hit.is_empty():
				assert_almost((hit["position"] as Vector3).y, 0.3, 0.02, "%s: Brustwehr auf y = +0,3 bei lokal x = %.1f" % [trench.name, lx])


func test_parapet_gives_standing_soldier_head_height_view() -> void:
	# Sohle −1,2 und Brustwehr +0,3: Ein stehender Soldat (1,8 m) schaut gerade darüber.
	var eye := -1.2 + Soldier.BODY_HEIGHT
	assert_true(eye > 0.3, "Kopf eines Stehenden (%.2f m) über der Brustwehr (0,3 m)" % eye)
	assert_true(-1.2 + Soldier.BODY_HEIGHT * 0.75 < 0.3, "Brust und Bauch eines Stehenden hinter der Brustwehr")


func test_trench_ramp_leads_backwards_to_ground_level() -> void:
	for trench in trenches:
		var last := -1.25
		for lz: float in [1.0, 1.6, 2.2, 2.8, 3.4, 3.9]:
			var p := trench.to_global(Vector3(0.0, 0.0, lz))
			var hit := _ray_down(p.x, p.z, 1.0)
			assert_false(hit.is_empty(), "%s: Rampe hat Kollision bei lokal z = %.1f" % [trench.name, lz])
			if hit.is_empty():
				continue
			var y: float = (hit["position"] as Vector3).y
			var expected := -1.2 + (lz - 0.8) / 3.2 * 1.2
			assert_almost(y, expected, 0.12, "%s: Rampe steigt gleichmäßig von −1,2 auf 0 (lokal z = %.1f)" % [trench.name, lz])
			assert_true(y > last - 0.01, "%s: Rampe steigt nach hinten an (lokal z = %.1f)" % [trench.name, lz])
			last = y
		var top := trench.to_global(Vector3(0.0, 0.0, 4.6))
		var top_hit := _ray_down(top.x, top.z, 1.0)
		if not top_hit.is_empty():
			assert_almost((top_hit["position"] as Vector3).y, 0.0, 0.05, "%s: hinter der Rampe wieder Geländehöhe 0" % trench.name)
		# Steigung der Rampe: 1,2 m auf 3,2 m = 20,6°, also begehbar (Navigationsnetz bis 40°)
		assert_true(rad_to_deg(atan(1.2 / 3.2)) < 40.0, "Rampe flacher als 40°")


func test_trench_cover_points_high_on_floor() -> void:
	var total := 0
	for trench in trenches:
		var holder := trench.get_node_or_null("CoverPoints")
		assert_not_null(holder, "%s hat Deckungspunkte" % trench.name)
		if holder == null:
			continue
		assert_eq(holder.get_child_count(), 7, "%s: sieben Plätze" % trench.name)
		for child in holder.get_children():
			var cover := child as CoverPoint
			assert_not_null(cover, "%s/%s ist ein CoverPoint" % [trench.name, child.name])
			if cover == null:
				continue
			total += 1
			assert_eq(cover.cover_type, CoverPoint.CoverType.HIGH, "%s/%s: Art HIGH (stehend geschützt)" % [trench.name, cover.name])
			assert_almost(cover.global_position.y, -1.2, 0.01, "%s/%s auf der Sohle y = −1,2" % [trench.name, cover.name])
			assert_true(cover.is_standing_cover(), "%s/%s: Soldat steht hier" % [trench.name, cover.name])
			assert_almost(cover.get_facing(), -trench.global_basis.z, 0.01, "%s/%s zeigt zur Brustwehr (zum Feind)" % [trench.name, cover.name])
			assert_true(cover.protection >= 0.7, "%s/%s: Graben schützt gut (%.2f)" % [trench.name, cover.name, cover.protection])
			var hit := _ray_down(cover.global_position.x, cover.global_position.z, cover.global_position.y + 0.6)
			assert_false(hit.is_empty(), "%s/%s hat Boden unter sich" % [trench.name, cover.name])
			if not hit.is_empty():
				assert_almost((hit["position"] as Vector3).y, cover.global_position.y, 0.03, "%s/%s liegt genau auf dem Boden" % [trench.name, cover.name])
			var local := trench.to_local(cover.global_position)
			assert_true(local.z < 0.0 and local.z > -0.8, "%s/%s steht an der vorderen Wand, nicht darin" % [trench.name, cover.name])
	assert_eq(total, 70, "70 Grabenplätze auf der Karte")


func test_navmesh_inside_trenches_is_on_the_floor() -> void:
	for trench in trenches:
		for child in trench.get_node("CoverPoints").get_children():
			var p := (child as Node3D).global_position
			var closest := NavigationServer3D.map_get_closest_point(_nav_map(), p)
			assert_true(Vector2(closest.x - p.x, closest.z - p.z).length() < 0.5, "%s/%s: Navigationsnetz reicht bis zum Platz" % [trench.name, child.name])
			# Rasterung des Netzes: bis knapp 1 m über dem Boden. Oben auf dem Gelände läge es bei 0 bis +1.
			assert_between(closest.y, -1.5, -0.45, "%s/%s: Navigationsnetz liegt unten auf der Sohle (−1,2), nicht oben auf dem Gelände" % [trench.name, child.name])


func test_path_into_and_out_of_every_trench_uses_the_ramp() -> void:
	for trench in trenches:
		var behind := trench.to_global(Vector3(0.0, 0.0, 9.0))
		var inside := trench.to_global(Vector3(0.0, -1.2, -0.45))
		for direction: String in ["hinein", "heraus"]:
			var from := behind if direction == "hinein" else inside
			var to := inside if direction == "hinein" else behind
			var path := NavigationServer3D.map_get_path(_nav_map(), from, to, true)
			assert_true(path.size() >= 2, "%s %s: Weg gefunden" % [trench.name, direction])
			if path.size() < 2:
				continue
			var end := path[path.size() - 1]
			assert_true(Vector2(end.x - to.x, end.z - to.z).length() < 0.6, "%s %s: Weg endet am Ziel (%.2f m daneben)" % [trench.name, direction, Vector2(end.x - to.x, end.z - to.z).length()])
			assert_between(end.y - to.y, -0.3, 1.0, "%s %s: Weg endet auf der Höhe des Ziels (Netz liegt bis knapp 1 m über dem Boden)" % [trench.name, direction])
			assert_true(_path_length(path) < 14.0, "%s %s: direkter Weg über die Rampe des Segments (%.1f m statt etwa 10 m)" % [trench.name, direction, _path_length(path)])
			var over_ramp := false
			for k in range(1, path.size()):
				for step in 11:
					var local := trench.to_local(path[k - 1].lerp(path[k], step / 10.0))
					if absf(local.x) <= 0.9 and local.z >= 1.2 and local.z <= 3.6:
						over_ramp = true
			assert_true(over_ramp, "%s %s: Weg führt über die Rampe nach hinten" % [trench.name, direction])


func test_path_from_the_front_goes_around_into_the_trench() -> void:
	# Von vorn gibt es keine Rampe: Der Weg führt um die Linie herum, aber er existiert.
	for trench in trenches:
		var front := trench.to_global(Vector3(0.0, 0.0, -9.0))
		var inside := trench.to_global(Vector3(0.0, -1.2, -0.45))
		var path := NavigationServer3D.map_get_path(_nav_map(), front, inside, true)
		assert_true(path.size() >= 2, "%s: Weg von vorn gefunden" % trench.name)
		if path.size() < 2:
			continue
		var end := path[path.size() - 1]
		assert_true(Vector2(end.x - inside.x, end.z - inside.z).length() < 0.6, "%s: Weg von vorn erreicht den Platz im Graben" % trench.name)
		assert_between(end.y, -1.5, -0.45, "%s: Weg von vorn endet unten im Graben" % trench.name)
		assert_true(_path_length(path) > 9.0, "%s: von vorn kein Sprung über die Brustwehr (Weg %.1f m)" % [trench.name, _path_length(path)])


# ================================================================ Krater

func test_crater_cover_points() -> void:
	var craters := scene.get_node_or_null("Craters")
	assert_not_null(craters, "Knoten 'Craters' vorhanden")
	if craters == null:
		return
	var count := craters.get_child_count()
	assert_true(count >= 2, "Krater-Deckungspunkte vorhanden (%d)" % count)
	assert_eq(count % 2, 0, "je Krater zwei Punkte")
	for child in craters.get_children():
		var cover := child as CoverPoint
		assert_not_null(cover, "Craters/%s ist ein CoverPoint" % child.name)
		if cover == null:
			continue
		assert_eq(cover.cover_type, CoverPoint.CoverType.LOW, "Craters/%s: Art LOW" % cover.name)
		assert_almost(cover.protection, 0.5, 0.0001, "Craters/%s: Schutz 0,5" % cover.name)
		var p := cover.global_position
		assert_almost(p.y, terrain.height_at(p.x, p.z), 0.03, "Craters/%s liegt auf dem Gelände" % cover.name)
		var k := int((roundf(p.z) + 200.0)) * data.resolution + int(roundf(p.x) + 200.0)
		assert_true(data.masks[k * 3 + 2] > 0, "Craters/%s liegt in einem gemalten Krater" % cover.name)
		assert_true(absf(cover.get_facing().y) < 0.01, "Craters/%s schaut waagerecht" % cover.name)


func test_crater_cover_points_come_in_north_south_pairs() -> void:
	var craters := scene.get_node_or_null("Craters")
	if craters == null:
		fail("kein Knoten Craters")
		return
	var north: Array[CoverPoint] = []
	var south: Array[CoverPoint] = []
	for child in craters.get_children():
		var cover := child as CoverPoint
		if cover == null:
			continue
		if cover.get_facing().z < -0.99:
			north.append(cover)
		elif cover.get_facing().z > 0.99:
			south.append(cover)
		else:
			fail("Craters/%s schaut weder nach Norden noch nach Süden (%s)" % [cover.name, cover.get_facing()])
	assert_eq(north.size(), south.size(), "gleich viele Punkte nach Norden und nach Süden")
	for n_cover in north:
		var partner: CoverPoint = null
		for s_cover in south:
			var offset := s_cover.global_position - n_cover.global_position
			if absf(offset.x) < 0.05 and offset.z > 0.5 and offset.z < 8.0:
				partner = s_cover
		assert_not_null(partner, "Craters/%s hat im selben Krater einen Partner, der nach Süden schaut" % n_cover.name)
		if partner == null:
			continue
		# Der nach Norden schauende Soldat liegt am nördlichen Innenhang, der andere am südlichen.
		var mid := (n_cover.global_position + partner.global_position) * 0.5
		var bottom := terrain.height_at(mid.x, mid.z)
		assert_true(bottom < n_cover.global_position.y and bottom < partner.global_position.y,
			"Craters/%s und %s liegen am Hang über der Kratermitte (Mitte %.2f m)" % [n_cover.name, partner.name, bottom])
		var size := partner.global_position.z - n_cover.global_position.z
		assert_true(size >= 1.4 * 2.5 - 0.1, "Craters/%s: nur große Krater (Radius ab 2,5 m) haben Deckungspunkte (Abstand %.1f m)" % [n_cover.name, size])
		# Vor dem Punkt steigt das Gelände zum Kraterrand an und gibt Deckung.
		var rim_n := terrain.height_at(n_cover.global_position.x, n_cover.global_position.z - size * 0.25)
		var rim_s := terrain.height_at(partner.global_position.x, partner.global_position.z + size * 0.25)
		assert_true(rim_n > n_cover.global_position.y + 0.1, "Craters/%s: Rand vor dem Punkt liegt höher (Deckung)" % n_cover.name)
		assert_true(rim_s > partner.global_position.y + 0.1, "Craters/%s: Rand vor dem Punkt liegt höher (Deckung)" % partner.name)


# ================================================================ Soldaten im Graben (zuletzt, dauert)

## Lässt [param squad] mit Rennen zum Punkt im Graben laufen und wartet, bis
## mindestens [param needed] Mann stillstehend auf der Sohle sind.
func _walk_in(squad: Squad, target: Vector3, needed: int, lowest: Array) -> bool:
	squad.execute_stance(Stance.Id.STAND)
	squad.execute_move(target, Vector3.FORWARD, true, true)
	return await wait_until(func() -> bool:
		var count := 0
		for s in squad.alive_soldiers():
			lowest[0] = minf(lowest[0], s.global_position.y)
			if s.global_position.y < -1.0 and not s.is_moving():
				count += 1
		return count >= needed, 90.0)


## Lässt [param squad] hinter den Graben gehen und wartet, bis alle bei z > 90 stehen.
func _walk_out(squad: Squad, target: Vector3, lowest: Array) -> bool:
	squad.execute_move(target, Vector3.FORWARD, false)
	return await wait_until(func() -> bool:
		for s in squad.alive_soldiers():
			lowest[0] = minf(lowest[0], s.global_position.y)
		return squad.alive_soldiers().all(func(s: Soldier) -> bool: return s.global_position.z > 90.0 and not s.is_moving()), 45.0)


func _left_behind(squad: Squad) -> PackedStringArray:
	var result := PackedStringArray()
	for s in squad.alive_soldiers():
		if s.global_position.z <= 90.0:
			result.append("%s bei %s (%s)" % [s.name, s.global_position.snapped(Vector3(0.1, 0.1, 0.1)), s.get_state().get_state_name()])
	return result


func test_single_soldier_walks_into_and_out_of_the_trench() -> void:
	var squads := player_squads()
	assert_true(squads.size() >= 2, "zwei Spieler-Trupps vorhanden")
	if squads.size() < 2:
		return
	var squad := squads[1]
	var all := squad.alive_soldiers()
	for k in range(1, all.size()):
		all[k].receive_hit(Vector3.FORWARD)
		all[k].receive_hit(Vector3.FORWARD)
	assert_eq(squad.alive_soldiers().size(), 1, "Vorbedingung: ein einzelner Soldat")
	var soldier := squad.alive_soldiers()[0]
	var lowest := [INF]
	# Mitte des Segments PlayerTrench3 (x = 10): der mittlere Platz liegt genau vor der Rampe.
	var arrived := await _walk_in(squad, Vector3(10.0, 0.0, 75.0), 1, lowest)
	assert_true(arrived, "der Soldat erreicht die Grabensohle (steht bei %s)" % soldier.global_position.snapped(Vector3(0.1, 0.1, 0.1)))
	assert_almost(soldier.global_position.y, -1.2, 0.12, "er steht auf der Sohle y = −1,2")
	var cover := soldier.get_current_cover()
	assert_true(cover != null and cover.cover_type == CoverPoint.CoverType.HIGH, "er hat einen Grabenplatz (HIGH) bezogen")
	assert_true(soldier.get_state() is SoldierInCoverState, "Zustand 'In Deckung'")
	var out := await _walk_out(squad, Vector3(10.0, 0.0, 100.0), lowest)
	assert_true(out, "der Soldat kommt über die Rampe wieder heraus; hängen geblieben: %s" % [_left_behind(squad)])
	assert_almost(soldier.global_position.y, terrain.height_at(soldier.global_position.x, soldier.global_position.z), 0.15, "er steht wieder auf dem Gelände")
	assert_true(soldier.is_alive(), "er lebt (Feuer war angehalten)")
	assert_true(lowest[0] > -1.4, "er ist nie unter die Grabensohle gerutscht (tiefster Stand %.2f m)" % lowest[0])


func test_squad_walks_into_and_out_of_the_trench() -> void:
	var squads := player_squads()
	assert_true(squads.size() >= 1, "Spieler-Trupp vorhanden")
	if squads.is_empty():
		return
	var squad := squads[0]
	var men := squad.alive_soldiers().size()
	assert_eq(men, 10, "Vorbedingung: voller Trupp")
	var lowest := [INF]
	# Hinein: Ziel ist das Segment PlayerTrench1 (x = −10) der Spieler-Grabenlinie.
	var arrived := await _walk_in(squad, Vector3(-10.0, 0.0, 75.0), men - 2, lowest)
	var on_floor := 0
	var with_cover := 0
	for s in squad.alive_soldiers():
		if s.global_position.y < -1.0:
			on_floor += 1
			assert_almost(s.global_position.y, -1.2, 0.12, "%s steht auf der Grabensohle" % s.name)
			if s.get_current_cover() != null and s.get_current_cover().cover_type == CoverPoint.CoverType.HIGH:
				with_cover += 1
	assert_true(arrived, "der Trupp erreicht den Graben über die Rampen: %d von %d Mann stehen auf der Sohle" % [on_floor, men])
	assert_true(with_cover >= men / 2, "die Soldaten beziehen Grabenplätze (HIGH): %d von %d" % [with_cover, men])
	# Heraus: 25 m hinter den Graben.
	var out := await _walk_out(squad, Vector3(-10.0, 0.0, 100.0), lowest)
	var stuck := _left_behind(squad)
	assert_true(out, "alle Soldaten kommen wieder aus dem Graben heraus; %d von %d hängen fest: %s" % [stuck.size(), men, stuck])
	for s in squad.alive_soldiers():
		if s.global_position.z > 90.0:
			assert_almost(s.global_position.y, terrain.height_at(s.global_position.x, s.global_position.z), 0.15, "%s steht wieder auf dem Gelände" % s.name)
	assert_eq(squad.alive_soldiers().size(), men, "niemand ist dabei gefallen (Feuer war angehalten)")
	assert_true(lowest[0] > -1.4, "kein Soldat ist unter die Grabensohle gerutscht (tiefster Stand %.2f m)" % lowest[0])
