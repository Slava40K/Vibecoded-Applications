extends "res://tests/framework/test_case.gd"
## Modelle der Panzerabwehrkanonen ohne Spielwelt: Baupläne, Bauteile und das
## Modell mit Seitenrichtung, Rohrerhöhung und Rücklauf.
## Spezifikation: PANZERABWEHRKANONE.md.

## Grenzen der Dreieckszahl: genug für ein erkennbares Geschütz, wenig genug
## für mehrere Stellungen im Bild.
const MIN_TRIANGLES: int = 300
const MAX_TRIANGLES: int = 3000

## Modelle, die nach dem Test wieder freigegeben werden.
var _visuals: Array[AtGunVisual] = []


func after_each() -> void:
	for visual in _visuals:
		if is_instance_valid(visual):
			visual.free()
	_visuals.clear()


## Hängt ein Modell des Typs [param kind] in die Szene.
func _visual(kind: AtGunBlueprint.Kind) -> AtGunVisual:
	var visual := AtGunVisual.new()
	visual.kind = kind
	add_child(visual)
	_visuals.append(visual)
	return visual


func test_blueprints_describe_pak40_and_zis3() -> void:
	var pak := AtGunBlueprint.for_kind(AtGunBlueprint.Kind.PAK40)
	var zis := AtGunBlueprint.for_kind(AtGunBlueprint.Kind.ZIS3)
	assert_eq(pak.faction, Faction.Id.GERMAN, "Pak 40 ist deutsch")
	assert_eq(zis.faction, Faction.Id.SOVIET, "ZiS-3 ist sowjetisch")
	assert_true(pak == AtGunBlueprint.for_kind(AtGunBlueprint.Kind.PAK40), "Flyweight: derselbe Bauplan")
	assert_eq(AtGunBlueprint.kind_of_faction(Faction.Id.GERMAN), AtGunBlueprint.Kind.PAK40, "deutsche Seite stellt die Pak 40 auf")
	assert_eq(AtGunBlueprint.kind_of_faction(Faction.Id.SOVIET), AtGunBlueprint.Kind.ZIS3, "sowjetische Seite die ZiS-3")
	for bp: AtGunBlueprint in [pak, zis]:
		assert_true(TankGuns.has_gun(bp.gun_id), "%s: Kanone im Katalog" % bp.display_name)
		assert_almost(TankGuns.get_gun(bp.gun_id).caliber_mm, bp.caliber * 1000.0, 2.0, "%s: Kaliber von Modell und Kampfwerten passt" % bp.display_name)
		assert_between(bp.bore_height(), 0.7, 1.2, "%s: Feuerhöhe eines niedrigen Geschützes" % bp.display_name)
		assert_between(bp.traverse_limit, 20.0, 40.0, "%s: begrenzter Seitenrichtbereich" % bp.display_name)
		assert_true(bp.elevation_min < 0.0 and bp.elevation_max > 15.0, "%s: Höhenrichtbereich" % bp.display_name)
		assert_eq(bp.crew_posts.size(), 2, "%s: zwei Plätze der Bedienung" % bp.display_name)
		for post in bp.crew_posts:
			assert_true(post.z > bp.body_bounds().end.z, "%s: Bedienung steht hinter dem Schild" % bp.display_name)
		assert_true(bp.muzzle_local().z < -2.0, "%s: langes Rohr nach vorn" % bp.display_name)
	assert_true(zis.shield_top > pak.shield_top, "die ZiS-3 ist höher als die Pak 40")


func test_parts_are_built_once_and_shared() -> void:
	for kind in AtGunBlueprint.kinds():
		var parts := AtGunMeshLibrary.get_parts(kind)
		assert_true(parts == AtGunMeshLibrary.get_parts(kind), "Flyweight: dieselben Bauteile")
		for mesh: ArrayMesh in [parts.carriage, parts.upper, parts.cradle, parts.barrel]:
			assert_not_null(mesh, "Bauteil gebaut")
			assert_true(mesh.get_surface_count() > 0, "Bauteil hat Flächen")
			for surface in mesh.get_surface_count():
				assert_not_null(mesh.surface_get_material(surface), "jede Fläche hat ein Material")
		assert_between(float(parts.triangle_count), float(MIN_TRIANGLES), float(MAX_TRIANGLES), "Dreiecke im Rahmen")
	var pak := AtGunMeshLibrary.get_parts(AtGunBlueprint.Kind.PAK40)
	var zis := AtGunMeshLibrary.get_parts(AtGunBlueprint.Kind.ZIS3)
	assert_true(pak.upper != zis.upper, "jeder Typ hat seinen eigenen Schild")


func test_barrel_points_forward_and_ends_at_the_muzzle() -> void:
	for kind in AtGunBlueprint.kinds():
		var parts := AtGunMeshLibrary.get_parts(kind)
		var box := parts.barrel.get_aabb()
		assert_almost(box.position.z, -parts.blueprint.muzzle_distance, 0.02, "Rohr endet an der Mündung")
		assert_true(box.end.z >= parts.blueprint.breech_distance - 0.01, "Bodenstück hinter dem Schildzapfen")
		assert_true(absf(box.get_center().x) < 0.1, "Rohr in der Mitte")
		var carriage := parts.carriage.get_aabb()
		assert_almost(carriage.position.y, 0.0, 0.25, "Räder und Sporne stehen am Boden")
		assert_true(carriage.end.z > 2.5, "Holme zeigen nach hinten")


func test_visual_builds_the_node_tree() -> void:
	var visual := _visual(AtGunBlueprint.Kind.PAK40)
	for path: String in ["Carriage", "Traverse", "Traverse/Upper", "Traverse/Cradle", "Traverse/Cradle/CradleMesh",
			"Traverse/Cradle/Barrel", "Traverse/Cradle/Muzzle"]:
		assert_not_null(visual.get_node_or_null(path), "Knoten %s" % path)
	assert_eq(visual.get_blueprint().kind, AtGunBlueprint.Kind.PAK40, "Bauplan des Typs")
	assert_true(visual.get_triangle_count() > 0, "Dreiecke gezählt")
	var bp := visual.get_blueprint()
	assert_true(visual.get_muzzle_position().is_equal_approx(bp.muzzle_local()), "Mündung in Ruhestellung wie im Bauplan")
	assert_true(visual.get_muzzle_direction().is_equal_approx(Vector3.FORWARD), "Rohr schaut nach −Z")
	visual.build(AtGunBlueprint.Kind.ZIS3)
	assert_true((visual.get_node(^"Traverse/Upper") as MeshInstance3D).mesh == AtGunMeshLibrary.get_parts(AtGunBlueprint.Kind.ZIS3).upper,
			"Typwechsel baut das Modell neu")


func test_traverse_and_elevation_are_limited() -> void:
	var visual := _visual(AtGunBlueprint.Kind.PAK40)
	var bp := visual.get_blueprint()
	visual.set_traverse(deg_to_rad(90.0))
	assert_almost(rad_to_deg(visual.get_traverse()), bp.traverse_limit, 0.01, "Seitenrichtung am linken Anschlag")
	assert_true(visual.get_muzzle_position().x < -1.0, "positiver Winkel schwenkt nach links (−X)")
	visual.set_traverse(deg_to_rad(-90.0))
	assert_almost(rad_to_deg(visual.get_traverse()), -bp.traverse_limit, 0.01, "rechter Anschlag")
	visual.set_traverse(0.0)
	visual.set_elevation(deg_to_rad(80.0))
	assert_almost(rad_to_deg(visual.get_elevation()), bp.elevation_max, 0.01, "Rohr am oberen Anschlag")
	assert_true(visual.get_muzzle_position().y > bp.bore_height() + 0.5, "positive Erhöhung hebt die Mündung")
	visual.set_elevation(deg_to_rad(-80.0))
	assert_almost(rad_to_deg(visual.get_elevation()), bp.elevation_min, 0.01, "unterer Anschlag")


func test_aim_angles_point_the_barrel_at_the_target() -> void:
	var visual := _visual(AtGunBlueprint.Kind.ZIS3)
	visual.position = Vector3(10.0, 0.0, 5.0)
	visual.rotation.y = deg_to_rad(40.0)
	var target := visual.to_global(Vector3(-12.0, 4.0, -60.0))
	assert_true(visual.can_reach(target), "Ziel im Richtbereich")
	var angles := visual.aim_angles_to(target)
	visual.set_traverse(angles.x)
	visual.set_elevation(angles.y)
	var muzzle := visual.get_muzzle_position()
	var miss := (target - muzzle).normalized().angle_to(visual.get_muzzle_direction())
	assert_true(rad_to_deg(miss) < 0.5, "Rohr zeigt auf das Ziel (Abweichung %.2f Grad)" % rad_to_deg(miss))
	assert_false(visual.can_reach(visual.to_global(Vector3(-60.0, 1.0, -10.0))), "weit seitlich: außerhalb des Seitenrichtbereichs")
	assert_false(visual.can_reach(visual.to_global(Vector3(0.0, 60.0, -30.0))), "steil oben: außerhalb des Höhenrichtbereichs")
	assert_false(visual.can_reach(visual.to_global(Vector3(0.0, 1.0, 40.0))), "hinter dem Geschütz")


func test_fire_recoils_the_barrel_and_shows_a_muzzle_blast() -> void:
	var visual := _visual(AtGunBlueprint.Kind.PAK40)
	var barrel := visual.get_node(^"Traverse/Cradle/Barrel") as Node3D
	visual.play_fire()
	assert_not_null(visual.get_node_or_null(^"Traverse/Cradle/Muzzle/MuzzleBlast"), "Mündungsfeuer an der Mündung")
	await wait_seconds(0.1)
	assert_true(barrel.position.z > visual.get_blueprint().recoil * 0.5, "Rohr läuft zurück")
	await wait_seconds(1.0)
	assert_almost(barrel.position.z, 0.0, 0.01, "und wieder vor")
