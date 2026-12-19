extends "res://tests/framework/test_case.gd"
## Unit-Tests für TerrainData (Höhenraster) und Terrain (Mesh und Kollision aus den
## Daten) mit kleinen künstlichen Geländen.
##
## Spezifikation: Doc-Kommentare in scripts/graphics/terrain_data.gd und
## terrain.gd sowie HANDOFF.md, Abschnitt "Gelände" ("Navigation/Ground ist ein
## Terrain (StaticBody3D, Ebene 1, Gruppe 'ground' und 'terrain'). Mesh und
## ConcavePolygonShape3D werden in _ready aus den Daten gebaut. Bodenhöhe:
## Terrain.height_at(x, z)."). Die echte Karte prüft tests/system/test_terrain_map.gd.

var _nodes: Array[Node] = []


func after_each() -> void:
	for node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()
	await get_tree().physics_frame


## Gelände mit [param resolution] Punkten je Seite; Höhe aus [param height_fn](spalte, zeile).
func _data(size: float, resolution: int, height_fn: Callable) -> TerrainData:
	var data := TerrainData.new()
	data.size = size
	data.resolution = resolution
	var heights := PackedFloat32Array()
	heights.resize(resolution * resolution)
	for j in resolution:
		for i in resolution:
			heights[j * resolution + i] = height_fn.call(i, j)
	data.heights = heights
	return data


## 3 × 3 Punkte auf 2 × 2 m: Höhe = 10 · Spalte + Zeile (x → Spalte, z → Zeile).
func _grid3() -> TerrainData:
	return _data(2.0, 3, func(i: int, j: int) -> float: return 10.0 * i + j)


## Hügeliges Zufallsgelände mit festem Seed.
func _bumpy(seed_value: int, size: float = 32.0, resolution: int = 17) -> TerrainData:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return _data(size, resolution, func(_i: int, _j: int) -> float: return rng.randf_range(-2.0, 3.0))


func _terrain(data: TerrainData, at: Vector3 = Vector3.ZERO, yaw_deg: float = 0.0) -> Terrain:
	var terrain := Terrain.new()
	terrain.data = data
	terrain.position = at
	terrain.rotation_degrees.y = yaw_deg
	add_child(terrain)
	_nodes.append(terrain)
	return terrain


## Höhe der Kollision unter (x, z) per Strahl von oben; NAN ohne Treffer.
func _ray_height(terrain: Terrain, x: float, z: float) -> float:
	var space := terrain.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 500.0, z), Vector3(x, -500.0, z), PhysicsLayers.WORLD)
	var hit := space.intersect_ray(query)
	if hit.is_empty() or hit["collider"] != terrain:
		return NAN
	return (hit["position"] as Vector3).y


# ================================================================ TerrainData

func test_data_defaults() -> void:
	var data := TerrainData.new()
	assert_eq(data.size, 400.0, "Standard: 400 m Kantenlänge")
	assert_eq(data.resolution, 401, "Standard: 401 Punkte je Seite")
	assert_almost(data.get_step(), 1.0, 0.000001, "1-m-Raster")


func test_step_is_size_over_cells() -> void:
	assert_almost(_grid3().get_step(), 1.0, 0.000001, "2 m / 2 Zellen")
	assert_almost(_data(100.0, 11, func(_i: int, _j: int) -> float: return 0.0).get_step(), 10.0, 0.000001, "100 m / 10 Zellen")
	assert_almost(_data(30.0, 61, func(_i: int, _j: int) -> float: return 0.0).get_step(), 0.5, 0.000001, "30 m / 60 Zellen")


func test_height_at_grid_points() -> void:
	var data := _grid3()
	for j in 3:
		for i in 3:
			assert_almost(data.height_at(-1.0 + i, -1.0 + j), 10.0 * i + j, 0.02, "Rasterpunkt Spalte %d, Zeile %d" % [i, j])


func test_x_is_column_and_z_is_row() -> void:
	var data := _grid3()
	assert_almost(data.height_at(1.0, -1.0), 20.0, 0.02, "größtes x, kleinstes z: letzte Spalte der ersten Zeile")
	assert_almost(data.height_at(-1.0, 1.0), 2.0, 0.02, "kleinstes x, größtes z: erste Spalte der letzten Zeile")
	assert_almost(data.height_at(0.0, 0.0), 11.0, 0.0001, "Mitte des Geländes liegt am Ursprung")


func test_height_is_bilinear_between_grid_points() -> void:
	var data := _data(2.0, 3, func(i: int, j: int) -> float: return 4.0 if (i == 1 and j == 1) else 0.0)
	assert_almost(data.height_at(0.0, 0.0), 4.0, 0.0001, "Spitze in der Mitte")
	assert_almost(data.height_at(0.5, 0.0), 2.0, 0.0001, "halber Weg in x: halbe Höhe")
	assert_almost(data.height_at(0.0, -0.5), 2.0, 0.0001, "halber Weg in z: halbe Höhe")
	assert_almost(data.height_at(0.5, 0.5), 1.0, 0.0001, "Zellmitte: Mittel der vier Ecken")
	assert_almost(data.height_at(-0.25, 0.75), 0.75, 0.0001, "bilinear: 0,75 · 0,25 · 4")


func test_height_on_inclined_plane_is_exact() -> void:
	var data := _data(8.0, 5, func(i: int, j: int) -> float: return 0.5 * i - 0.25 * j + 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in 50:
		var x := rng.randf_range(-4.0, 4.0)
		var z := rng.randf_range(-4.0, 4.0)
		# Spalte = (x + 4) / 2, Zeile = (z + 4) / 2
		var expected := 0.5 * (x + 4.0) / 2.0 - 0.25 * (z + 4.0) / 2.0 + 1.0
		assert_almost(data.height_at(x, z), expected, 0.001, "Ebene bei (%.2f, %.2f)" % [x, z])


func test_height_outside_is_edge_height() -> void:
	var data := _grid3()
	assert_almost(data.height_at(-50.0, 0.0), data.height_at(-1.0, 0.0), 0.02, "westlich außerhalb: Höhe des Westrands")
	assert_almost(data.height_at(50.0, 0.0), data.height_at(1.0, 0.0), 0.02, "östlich außerhalb: Höhe des Ostrands")
	assert_almost(data.height_at(0.0, -50.0), data.height_at(0.0, -1.0), 0.02, "nördlich außerhalb: Höhe des Nordrands")
	assert_almost(data.height_at(0.0, 50.0), data.height_at(0.0, 1.0), 0.02, "südlich außerhalb: Höhe des Südrands")
	assert_almost(data.height_at(1e6, 1e6), 22.0, 0.05, "weit außerhalb der Ecke: Höhe der Ecke")
	assert_almost(data.height_at(-1e6, -1e6), 0.0, 0.05, "weit außerhalb der Gegenecke: Höhe der Ecke")


func test_height_at_exact_far_corner_does_not_overflow() -> void:
	var data := _grid3()
	var h := data.height_at(1.0, 1.0)
	assert_almost(h, 22.0, 0.05, "genau auf der letzten Ecke (kein Zugriff hinter das Raster)")
	assert_false(is_nan(h), "kein NaN")


func test_incomplete_heights_give_zero() -> void:
	var data := TerrainData.new()
	data.size = 10.0
	data.resolution = 5
	assert_eq(data.height_at(0.0, 0.0), 0.0, "ohne Höhen: 0")
	data.heights = PackedFloat32Array([1.0, 2.0, 3.0])
	assert_eq(data.height_at(0.0, 0.0), 0.0, "mit zu wenigen Höhen: 0 statt Absturz")
	data.heights.resize(26)
	assert_eq(data.height_at(0.0, 0.0), 0.0, "mit zu vielen Höhen: 0 statt falscher Zuordnung")


func test_negative_heights() -> void:
	var data := _data(2.0, 3, func(_i: int, _j: int) -> float: return -1.2)
	assert_almost(data.height_at(0.3, -0.7), -1.2, 0.0001, "Grabensohle bleibt -1,2")


# ================================================================ Terrain: Aufbau

func test_terrain_builds_mesh_and_collision_in_ready() -> void:
	var terrain := _terrain(_bumpy(1))
	assert_true(terrain is StaticBody3D, "Terrain ist ein StaticBody3D")
	assert_true(terrain.is_in_group(&"terrain"), "Gruppe 'terrain'")
	assert_eq(terrain.collision_layer, PhysicsLayers.WORLD, "Kollisionsebene 1 (Welt)")
	var mesh_instance := terrain.get_node_or_null("TerrainMesh") as MeshInstance3D
	var collision := terrain.get_node_or_null("TerrainCollision") as CollisionShape3D
	assert_not_null(mesh_instance, "MeshInstance3D 'TerrainMesh' direkt nach add_child vorhanden")
	assert_not_null(collision, "CollisionShape3D 'TerrainCollision' direkt nach add_child vorhanden")
	if collision:
		assert_true(collision.shape is ConcavePolygonShape3D, "Kollision ist eine ConcavePolygonShape3D")
		assert_false(collision.disabled, "Kollision aktiv")
	if mesh_instance:
		assert_not_null(mesh_instance.mesh, "Mesh gebaut")
		assert_null(mesh_instance.owner, "Mesh wird nicht in der Szene gespeichert (ohne owner)")


func test_mesh_has_one_vertex_per_grid_point() -> void:
	var data := _bumpy(2, 32.0, 17)
	var terrain := _terrain(data)
	var mesh := (terrain.get_node("TerrainMesh") as MeshInstance3D).mesh as ArrayMesh
	assert_not_null(mesh, "ArrayMesh")
	if mesh == null:
		return
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	assert_eq(verts.size(), 17 * 17, "ein Punkt je Rasterpunkt")
	assert_eq(indices.size(), 16 * 16 * 6, "zwei Dreiecke je Zelle")
	for k in verts.size():
		@warning_ignore("integer_division")
		var j := k / 17
		var i := k % 17
		if not verts[k].is_equal_approx(Vector3(-16.0 + i * 2.0, data.heights[k], -16.0 + j * 2.0)):
			fail("Punkt %d liegt bei %s statt auf dem Raster" % [k, verts[k]])
			break
	for n in normals:
		if n.y <= 0.0 or absf(n.length() - 1.0) > 0.001:
			fail("Normale %s zeigt nicht normiert nach oben" % n)
			break
	var aabb := mesh.get_aabb()
	assert_almost(aabb.size.x, 32.0, 0.001, "Mesh so breit wie das Gelände")
	assert_almost(aabb.size.z, 32.0, 0.001, "Mesh so tief wie das Gelände")
	assert_almost(aabb.get_center().x, 0.0, 0.001, "um den Ursprung zentriert (x)")
	assert_almost(aabb.get_center().z, 0.0, 0.001, "um den Ursprung zentriert (z)")


func test_triangles_face_upwards() -> void:
	var terrain := _terrain(_bumpy(3, 16.0, 9))
	var mesh := (terrain.get_node("TerrainMesh") as MeshInstance3D).mesh as ArrayMesh
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	@warning_ignore("integer_division")
	for t in indices.size() / 3:
		var a := verts[indices[t * 3]]
		var b := verts[indices[t * 3 + 1]]
		var c := verts[indices[t * 3 + 2]]
		# Godot: Vorderseite hat die Punkte im Uhrzeigersinn, Normale = (c - a) × (b - a)
		if (c - a).cross(b - a).y <= 0.0:
			fail("Dreieck %d zeigt mit der Vorderseite nach unten (von oben unsichtbar)" % t)
			break
	assert_true(indices.size() > 0, "Dreiecke vorhanden")


func test_masks_become_vertex_colors() -> void:
	var data := _data(2.0, 3, func(_i: int, _j: int) -> float: return 0.0)
	var masks := PackedByteArray()
	masks.resize(27)
	masks[0] = 255          # Punkt 0: Weg
	masks[4 * 3 + 1] = 255  # Punkt 4: Feld
	masks[8 * 3 + 2] = 51   # Punkt 8: Krater 20 %
	data.masks = masks
	var terrain := _terrain(data)
	var mesh := (terrain.get_node("TerrainMesh") as MeshInstance3D).mesh as ArrayMesh
	var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	assert_eq(colors.size(), 9, "eine Farbe je Punkt")
	if colors.size() == 9:
		assert_almost(colors[0].r, 1.0, 0.01, "Weg im roten Kanal")
		assert_almost(colors[4].g, 1.0, 0.01, "Feld im grünen Kanal")
		assert_almost(colors[8].b, 0.2, 0.01, "Krater im blauen Kanal")
		assert_almost(colors[1].r + colors[1].g + colors[1].b, 0.0, 0.01, "unbemalter Punkt bleibt schwarz")


func test_missing_masks_give_black_colors() -> void:
	var terrain := _terrain(_grid3())
	var mesh := (terrain.get_node("TerrainMesh") as MeshInstance3D).mesh as ArrayMesh
	var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	assert_eq(colors.size(), 9, "Farben auch ohne Masken")
	for c in colors:
		assert_almost(c.r + c.g + c.b, 0.0, 0.0001, "ohne Masken keine Bemalung")


func test_material_is_applied() -> void:
	var material := StandardMaterial3D.new()
	var terrain := Terrain.new()
	terrain.data = _grid3()
	terrain.material = material
	add_child(terrain)
	_nodes.append(terrain)
	var mesh := (terrain.get_node("TerrainMesh") as MeshInstance3D).mesh
	assert_eq(mesh.surface_get_material(0), material, "Material auf der Oberfläche")


# ================================================================ Terrain: Fehlerfälle

func test_terrain_without_data() -> void:
	var terrain := _terrain(null, Vector3(0, 3.5, 0))
	assert_almost(terrain.height_at(10.0, -4.0), 3.5, 0.0001, "ohne Daten: Höhe des Knotens")
	assert_null(terrain.get_node_or_null("TerrainCollision"), "ohne Daten keine Kollision")
	assert_true(terrain.is_in_group(&"terrain"), "trotzdem in der Gruppe 'terrain'")


func test_terrain_with_incomplete_data() -> void:
	var data := TerrainData.new()
	data.size = 10.0
	data.resolution = 5
	data.heights = PackedFloat32Array([1.0, 2.0])
	var terrain := _terrain(data, Vector3(0, 2.0, 0))
	assert_null(terrain.get_node_or_null("TerrainCollision"), "unvollständige Daten: keine Kollision, kein Absturz")
	assert_almost(terrain.height_at(0.0, 0.0), 2.0, 0.0001, "unvollständige Daten: Höhe des Knotens")


# ================================================================ Terrain: height_at und Kollision

func test_height_at_matches_data() -> void:
	var data := _bumpy(4)
	var terrain := _terrain(data)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for k in 100:
		var x := rng.randf_range(-16.0, 16.0)
		var z := rng.randf_range(-16.0, 16.0)
		assert_almost(terrain.height_at(x, z), data.height_at(x, z), 0.0001, "Terrain.height_at = Daten bei (%.2f, %.2f)" % [x, z])


func test_height_at_follows_node_position() -> void:
	var data := _bumpy(5)
	var terrain := _terrain(data, Vector3(100.0, 5.0, -50.0))
	assert_almost(terrain.height_at(100.0, -50.0), data.height_at(0.0, 0.0) + 5.0, 0.0001, "Mitte des verschobenen Geländes")
	assert_almost(terrain.height_at(103.0, -44.5), data.height_at(3.0, 5.5) + 5.0, 0.0001, "Weltposition wird in Geländekoordinaten umgerechnet")
	assert_almost(terrain.height_at(0.0, 0.0), data.height_at(-100.0, 50.0) + 5.0, 0.0001, "außerhalb: Randhöhe plus Höhe des Knotens")


func test_height_at_follows_node_rotation() -> void:
	var data := _data(8.0, 5, func(i: int, _j: int) -> float: return float(i))   # steigt entlang lokal +x
	var terrain := _terrain(data, Vector3.ZERO, 90.0)
	# 90° um Y: lokal +x zeigt nach Welt -z
	assert_almost(terrain.height_at(0.0, -4.0), 4.0, 0.01, "gedrehtes Gelände: hoher Rand liegt bei Welt -z")
	assert_almost(terrain.height_at(0.0, 4.0), 0.0, 0.01, "gedrehtes Gelände: tiefer Rand liegt bei Welt +z")


func test_height_at_matches_collision() -> void:
	var data := _bumpy(6)
	var terrain := _terrain(data, Vector3(40.0, 1.5, 20.0))
	await wait_frames(3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var step := data.get_step()
	var checked := 0
	for k in 200:
		var lx := rng.randf_range(-15.9, 15.9)
		var lz := rng.randf_range(-15.9, 15.9)
		var x := 40.0 + lx
		var z := 20.0 + lz
		var ray := _ray_height(terrain, x, z)
		if is_nan(ray):
			fail("kein Kollisionstreffer bei (%.2f, %.2f)" % [x, z])
			continue
		# Die Dreiecke weichen in einer Zelle höchstens um |a + d − b − c| / 4 von der bilinearen Höhe ab.
		var i := int((lx + 16.0) / step)
		var j := int((lz + 16.0) / step)
		var a := data.heights[j * 17 + i]
		var b := data.heights[j * 17 + i + 1]
		var c := data.heights[(j + 1) * 17 + i]
		var d := data.heights[(j + 1) * 17 + i + 1]
		var tolerance := absf(a + d - b - c) / 4.0 + 0.02
		assert_almost(ray, terrain.height_at(x, z), tolerance, "Kollision und height_at bei (%.2f, %.2f)" % [x, z])
		checked += 1
	assert_eq(checked, 200, "alle Stichproben treffen das Gelände")


func test_collision_matches_exactly_on_planar_terrain() -> void:
	var data := _data(20.0, 11, func(i: int, j: int) -> float: return 0.3 * i - 0.1 * j)
	var terrain := _terrain(data)
	await wait_frames(3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	for k in 60:
		var x := rng.randf_range(-9.9, 9.9)
		var z := rng.randf_range(-9.9, 9.9)
		var ray := _ray_height(terrain, x, z)
		assert_false(is_nan(ray), "Treffer bei (%.2f, %.2f)" % [x, z])
		if not is_nan(ray):
			assert_almost(ray, terrain.height_at(x, z), 0.01, "ebenes Gefälle: Kollision = height_at bei (%.2f, %.2f)" % [x, z])


func test_collision_ends_at_the_edge() -> void:
	var terrain := _terrain(_bumpy(7))
	await wait_frames(3)
	assert_false(is_nan(_ray_height(terrain, 15.5, 15.5)), "knapp innerhalb: Kollision")
	assert_true(is_nan(_ray_height(terrain, 17.0, 0.0)), "außerhalb des Geländes gibt es keine Kollision")
	assert_false(is_nan(terrain.height_at(17.0, 0.0)), "height_at liefert außerhalb trotzdem die Randhöhe")


func test_collision_is_solid_from_above_for_bodies() -> void:
	# Ein Soldat (CharacterBody3D) muss auf dem Gelände stehen können.
	var data := _data(20.0, 11, func(_i: int, _j: int) -> float: return 1.0)
	var terrain := _terrain(data)
	await wait_frames(2)
	var space := terrain.get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = 0.3
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = PhysicsLayers.WORLD
	query.transform = Transform3D(Basis.IDENTITY, Vector3(2.0, 3.0, 2.0))
	query.motion = Vector3(0.0, -10.0, 0.0)
	var result := space.cast_motion(query)
	assert_almost(result[0] * 10.0, 1.7, 0.05, "eine fallende Kugel (Radius 0,3) bleibt auf der Oberfläche (y = 1) liegen")
