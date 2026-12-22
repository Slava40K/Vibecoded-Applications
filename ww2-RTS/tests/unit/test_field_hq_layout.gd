extends "res://tests/framework/test_case.gd"
## Grundriss und Modell des befestigten Feldquartiers ohne Spielwelt:
## [FieldHQLayout] (Wälle, Plätze), [SandbagWallBuilder], das lange Haus mit
## Dachöffnung ([HouseMeshBuilder]) und [FieldHQVisual].
## Spezifikation: konzepte/field_hq.md, Abschnitt 11.

## Radius des Einnahmebereichs, in dem die ganze Befestigung liegen muss.
const RADIUS: float = 20.0


## Liefert den Wall mit dem Namen [param wall_name].
func _wall(wall_name: StringName) -> FieldHQLayout.Wall:
	for wall in FieldHQLayout.walls():
		if wall.name == wall_name:
			return wall
	return null


## Zählt die Dreiecke eines Meshes über alle Flächen.
func _triangles(mesh: ArrayMesh) -> int:
	var count := 0
	for surface in mesh.get_surface_count():
		var indices: PackedInt32Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX]
		count += indices.size() / 3
	return count


func test_ring_is_chest_high_and_half_as_high_at_the_front() -> void:
	var chest := _wall(&"West")
	var low := _wall(&"FrontMiddle")
	assert_between(chest.height(), 1.3, 1.6, "Seiten brusthoch")
	assert_between(low.height(), chest.height() * 0.45, chest.height() * 0.65, "Vorderseite etwa halb so hoch")
	for wall_name: StringName in [&"East", &"BackWest", &"BackEast"]:
		assert_almost(_wall(wall_name).height(), chest.height(), 0.001, "%s brusthoch" % wall_name)
	for wall_name: StringName in [&"FrontWest", &"FrontEast"]:
		assert_almost(_wall(wall_name).height(), low.height(), 0.001, "%s niedrig" % wall_name)
	assert_true(_wall(&"GunBreastwork").height() < low.height(), "vor dem Rohr der Pak ist die Brustwehr noch niedriger")
	assert_true(_wall(&"GunBreastwork").height() < AtGunBlueprint.for_kind(AtGunBlueprint.Kind.PAK40).bore_height(), "das Rohr schaut darüber")


func test_ring_encloses_the_house_and_leaves_a_gate_at_the_back() -> void:
	assert_true(FieldHQLayout.RING.x > FieldHQLayout.HOUSE_HALF_LENGTH + 3.0, "Platz zwischen Haus und Wall an den Giebeln")
	assert_true(FieldHQLayout.RING.y > FieldHQLayout.HOUSE_HALF_WIDTH + 3.0, "und an den Längsseiten")
	assert_almost(FieldHQLayout.HOUSE_HALF_LENGTH * 2.0, HouseMeshBuilder.DEPTH * 2.0, 0.001, "das Haus ist doppelt so lang wie ein normales")
	var west := _wall(&"BackWest")
	var east := _wall(&"BackEast")
	assert_almost(east.from.x - west.to.x, FieldHQLayout.GATE_HALF_WIDTH * 2.0, 0.001, "Eingang in der Rückseite")
	assert_true(east.from.x - west.to.x >= 3.0, "breit genug für Trupps")
	var screen := _wall(&"GateScreen")
	assert_true(screen.from.z < FieldHQLayout.RING.y and screen.from.z > FieldHQLayout.HOUSE_HALF_WIDTH, "Splitterwall zwischen Eingang und Haus")
	assert_true(screen.length() > FieldHQLayout.GATE_HALF_WIDTH * 2.0, "er deckt den Eingang ganz")
	for wall in FieldHQLayout.walls():
		for point: Vector3 in [wall.from, wall.to]:
			assert_true(Vector2(point.x, point.z).length() < RADIUS, "%s liegt im Einnahmebereich" % wall.name)
		assert_almost(wall.inward.length(), 1.0, 0.001, "%s: geschützte Seite normiert" % wall.name)
		assert_almost(wall.inward.dot(wall.direction()), 0.0, 0.001, "%s: quer zum Wall" % wall.name)
	assert_true(_wall(&"West").inward.x > 0.0, "Westwall schützt nach Osten (innen)")
	assert_true(_wall(&"FrontMiddle").inward.z > 0.0, "Vorderwall schützt nach hinten (innen)")


func test_front_has_an_mg_nest_and_a_gun_position() -> void:
	var nest: Array[FieldHQLayout.Wall] = []
	for wall in FieldHQLayout.walls():
		if String(wall.name).begins_with("Nest"):
			nest.append(wall)
	assert_eq(nest.size(), 6, "MG-Nest als Bogen aus sechs Stücken")
	var lowest := 99
	for wall in nest:
		assert_true(wall.to.z <= -FieldHQLayout.RING.y + 0.001, "der Bogen wölbt sich nach vorn")
		lowest = mini(lowest, wall.layers)
	assert_eq(lowest, FieldHQLayout.NEST_LAYERS - 1, "in der Mitte eine Scharte")
	assert_almost(_wall(&"FrontWest").to.x, FieldHQLayout.NEST_CENTER.x - FieldHQLayout.NEST_RADIUS, 0.001, "der Vorderwall schließt am Nest an")
	var gun := FieldHQLayout.AT_GUN_POSITION
	assert_between(gun.x, FieldHQLayout.AT_GUN_BAY.x, FieldHQLayout.AT_GUN_BAY.y, "die Pak steht in ihrer Lücke")
	assert_true(gun.z > -FieldHQLayout.RING.y and gun.z < -FieldHQLayout.HOUSE_HALF_WIDTH, "vor dem Haus, hinter dem Wall")
	var bp := AtGunBlueprint.for_kind(AtGunBlueprint.Kind.PAK40)
	assert_true(gun.z + bp.muzzle_local().z < -FieldHQLayout.RING.y, "die Mündung ragt über die Brustwehr")
	assert_true(gun.z + bp.trail_length + 0.3 < -FieldHQLayout.HOUSE_HALF_WIDTH - FieldHQLayout.SKIRT_GAP, "die Holme stoßen nicht ans Haus")
	assert_true(_wall(&"GunWingWest").height() > _wall(&"GunBreastwork").height(), "Wangen höher als die Brustwehr")


func test_posts_cover_both_nests_the_gun_and_the_breastwork() -> void:
	var posts := FieldHQLayout.posts()
	assert_eq(posts.size(), 8, "acht Plätze der Besatzung")
	for section in FieldHQLayout.SECTIONS:
		var own := FieldHQLayout.posts_of(section)
		assert_eq(own.size(), 4, "Abteilung %d: vier Plätze (ein MG-Trupp)" % section)
		var machine_guns := own.filter(func(post: FieldHQLayout.Post) -> bool: return post.role == FieldHQLayout.Role.MACHINE_GUN)
		assert_eq(machine_guns.size(), 1, "Abteilung %d: ein MG-Platz" % section)
	var crew := posts.filter(func(post: FieldHQLayout.Post) -> bool: return post.role == FieldHQLayout.Role.GUN_CREW)
	assert_eq(crew.size(), 2, "zwei Mann an der Pak")
	for post: FieldHQLayout.Post in crew:
		assert_true(post.position.distance_to(FieldHQLayout.AT_GUN_POSITION) < AtGunCrew.RADIUS, "nah genug, um das Geschütz zu bedienen")
	var names: Array[StringName] = []
	for post in posts + FieldHQLayout.cover_spots():
		assert_false(names.has(post.name), "Name %s nur einmal" % post.name)
		names.append(post.name)
		assert_true(Vector2(post.position.x, post.position.z).length() < RADIUS, "%s im Einnahmebereich" % post.name)
		assert_true(absf(post.position.x) < FieldHQLayout.RING.x + FieldHQLayout.NEST_RADIUS, "%s innerhalb der Befestigung" % post.name)
	var opening := FieldHQLayout.roof_opening()
	for post in posts:
		if String(post.name).begins_with("RoofNest"):
			assert_almost(post.position.y, FieldHQLayout.ATTIC_HEIGHT, 0.001, "%s steht auf dem Dachboden" % post.name)
			assert_true(opening.has_point(Vector2(post.position.x, post.position.z)), "%s steht in der Dachöffnung" % post.name)
		else:
			assert_almost(post.position.y, 0.0, 0.001, "%s steht am Boden" % post.name)
	assert_true(FieldHQLayout.cover_spots().size() >= 12, "freie Deckungsplätze für Verstärkung")


func test_roof_opening_lies_in_the_front_slope() -> void:
	var opening := FieldHQLayout.roof_opening()
	assert_true(opening.position.y < 0.0 and opening.end.y < 0.0, "auf der vorderen Dachseite")
	assert_true(opening.end.y < -0.3, "der First bleibt stehen")
	assert_true(opening.position.y > -FieldHQLayout.HOUSE_HALF_WIDTH, "die Traufe bleibt stehen")
	assert_between(opening.size.x, 2.5, 4.5, "breit genug für ein MG mit zwei Mann")
	assert_true(absf(opening.get_center().x) < 0.01, "in der Mitte des Hauses")
	assert_true(absf(FieldHQLayout.FLAG_X) > opening.end.x, "die Fahne steht neben der Öffnung")


func test_long_house_has_twice_the_length_and_a_hole_in_the_roof() -> void:
	var style: HouseStyle = HouseStyle.all()[FieldHQLayout.HOUSE_STYLE]
	var normal := HouseMeshBuilder.new(style, HouseMeshBuilder.Damage.INTACT, 7)
	var long := HouseMeshBuilder.new(style, HouseMeshBuilder.Damage.INTACT, 7).with_length(2)
	assert_almost(long.get_depth(), normal.get_depth() * 2.0, 0.001, "doppelte Länge")
	assert_eq(long.get_roof_cells_z(), HouseMeshBuilder.ROOF_CELLS_Z * 2, "doppelt so viele Dachfelder")
	var normal_box := normal.build_mesh().get_aabb()
	var long_box := long.build_mesh().get_aabb()
	assert_almost(long_box.size.z - normal_box.size.z, HouseMeshBuilder.DEPTH, 0.3, "das Modell ist 8 m länger")
	assert_almost(long_box.size.x, normal_box.size.x, 0.05, "gleich breit")
	assert_eq(HouseMeshBuilder.walls().size(), 4, "vier Wände wie bisher")
	assert_eq(HouseMeshBuilder.walls()[2].openings.size(), 2, "normales Haus: zwei Fenster je Traufwand")
	var walls := HouseMeshBuilder.walls_for(2)
	assert_eq(walls[2].openings.size(), 4, "langes Haus: vier Fenster je Traufwand")
	assert_almost(walls[2].length, HouseMeshBuilder.DEPTH * 2.0 - 2.0 * HouseMeshBuilder.WALL_THICKNESS, 0.001, "Traufwand über die ganze Länge")
	assert_true(walls[0].openings[0].is_door, "die Tür bleibt am Giebel")
	var holed := HouseMeshBuilder.new(style, HouseMeshBuilder.Damage.INTACT, 7).with_length(2).with_roof_opening(1, 1, 3, 8, 11)
	holed.build()
	for i in range(1, 4):
		for j in range(8, 12):
			assert_false(holed.has_roof_cell(1, i, j), "Dachfeld %d/%d ist ausgespart" % [i, j])
	assert_true(holed.has_roof_cell(1, 0, 9), "die Traufe unter der Öffnung bleibt")
	assert_true(holed.has_roof_cell(1, 4, 9), "der First über der Öffnung bleibt")
	assert_true(holed.has_roof_cell(-1, 2, 9), "die Rückseite des Dachs ist geschlossen")
	long.build()
	assert_true(long.has_roof_cell(1, 2, 9), "ohne Öffnung ist das Dach geschlossen")


func test_wall_builder_stacks_bags_in_layers() -> void:
	var wall := FieldHQLayout.Wall.new()
	wall.from = Vector3(0, 0, 0)
	wall.to = Vector3(6, 0, 0)
	wall.layers = 3
	wall.inward = Vector3.BACK
	var builder := PropMeshBuilder.new()
	var layer := SandbagWallBuilder.new(builder)
	layer.add_wall(wall)
	assert_eq(layer.bag_count(), 10 + 11 + 10, "3 Lagen auf 6 m: 10, 11 (versetzt), 10 Säcke")
	var box := builder.commit(PropMaterials.get_material).get_aabb()
	assert_almost(box.end.y, wall.height(), 0.12, "Höhe des Walls")
	assert_between(box.size.x, 6.0, 7.0, "Länge des Walls")
	assert_true(box.size.z < 0.9, "eine Reihe tief")
	wall.double_layers = 2
	var thick := PropMeshBuilder.new()
	var thick_layer := SandbagWallBuilder.new(thick)
	thick_layer.add_wall(wall)
	assert_eq(thick_layer.bag_count(), 31 + 10 + 11, "zwei untere Lagen doppelt")
	var thick_box := thick.commit(PropMaterials.get_material).get_aabb()
	assert_true(thick_box.end.z > box.end.z + 0.3, "die zweite Reihe liegt auf der geschützten Seite")


func test_visual_meshes_are_shared_and_within_budget() -> void:
	var a := FieldHQVisual.new()
	var b := FieldHQVisual.new()
	add_child(a)
	add_child(b)
	var bags_a := (a.get_node(^"Sandbags") as MeshInstance3D).mesh as ArrayMesh
	var bags_b := (b.get_node(^"Sandbags") as MeshInstance3D).mesh as ArrayMesh
	assert_true(bags_a == bags_b, "Flyweight: beide Feldquartiere teilen sich die Wälle")
	assert_true((a.get_node(^"House") as MeshInstance3D).mesh == (b.get_node(^"House") as MeshInstance3D).mesh, "und das Haus")
	assert_between(float(FieldHQVisual.bag_count()), 900.0, 2200.0, "Zahl der Sandsäcke")
	assert_true(_triangles(bags_a) < 120000, "Dreiecke der Wälle im Rahmen (%d)" % _triangles(bags_a))
	var box := bags_a.get_aabb()
	assert_almost(box.size.x, FieldHQLayout.RING.x * 2.0, 1.5, "die Wälle spannen das Viereck auf (Breite)")
	assert_true(box.position.z < -FieldHQLayout.RING.y - 1.0, "das MG-Nest ragt nach vorn heraus")
	assert_true(box.end.y > FieldHQLayout.ATTIC_HEIGHT + 1.0, "die Brüstung des Dachnests liegt auf dem Dachboden")
	a.set_faction(Faction.Id.SOVIET)
	b.set_faction(Faction.Id.GERMAN)
	var cloth_a := ((a.get_node(^"Flag/Cloth") as MeshInstance3D).mesh as PlaneMesh).material as ShaderMaterial
	var cloth_b := ((b.get_node(^"Flag/Cloth") as MeshInstance3D).mesh as PlaneMesh).material as ShaderMaterial
	assert_eq(cloth_a.get_shader_parameter(&"emblem"), 2, "sowjetische Fahne: Stern")
	assert_eq(cloth_b.get_shader_parameter(&"emblem"), 1, "deutsche Fahne: Balkenkreuz")
	assert_true((a.get_node(^"Flag/Cloth") as Node3D).position.y > FieldHQLayout.ATTIC_HEIGHT + HouseMeshBuilder.RIDGE_HEIGHT + 2.0, "die Fahne weht über dem First")
	a.free()
	b.free()
