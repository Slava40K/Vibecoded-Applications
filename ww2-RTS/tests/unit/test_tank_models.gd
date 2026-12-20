extends "res://tests/framework/test_case.gd"
## Panzermodelle ohne Szene: Baupläne, Materialien, Panzerplatten-Baukasten,
## Kettenverlauf und die Bauteile von T-34, Panzer III und Panzer IV.
## Spezifikation: PANZER_MODELLE.md.

## Mindestzahl der Dreiecke eines Panzers („hoher Low-Poly-Detailgrad";
## zum Vergleich: ein Haus der Grafik-Überarbeitung hat rund 2500).
const MIN_TRIANGLES: int = 4000
## Obergrenze, damit ein Zug Panzer die Bildrate nicht drückt.
const MAX_TRIANGLES: int = 12000


## Zählt die Dreiecke eines Meshes über alle Flächen.
func _triangles(mesh: ArrayMesh) -> int:
	var count := 0
	for surface in mesh.get_surface_count():
		var indices: PackedInt32Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX]
		count += indices.size() / 3
	return count


## Zählt Dreiecke, deren Vorderseite nicht von [param inside] weg zeigt.
func _inward_triangles(mesh: ArrayMesh, inside: Vector3) -> int:
	var wrong := 0
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, indices.size(), 3):
			var a := vertices[indices[t]]
			var c := vertices[indices[t + 1]]
			var d := vertices[indices[t + 2]]
			var front := (d - a).cross(c - a)
			if front.dot(normals[indices[t]]) <= 0.0 or front.dot((a + c + d) / 3.0 - inside) <= 0.0:
				wrong += 1
	return wrong


# --- Baupläne ------------------------------------------------------------------

func test_blueprints_cover_the_three_tanks() -> void:
	var blueprints := TankBlueprint.all()
	assert_eq(blueprints.size(), 3, "T-34, Panzer III, Panzer IV")
	var ids: Dictionary = {}
	for bp in blueprints:
		ids[bp.id] = true
		assert_eq(TankBlueprint.for_kind(bp.kind), bp, "%s: ein Bauplan je Typ (Flyweight)" % bp.display_name)
		assert_between(bp.hull_length, 5.0, 6.5, "%s: Wanne 5 bis 6,5 m lang" % bp.display_name)
		assert_between(bp.hull_width, 2.7, 3.1, "%s: knapp 3 m breit" % bp.display_name)
		assert_between(bp.height, 2.3, 2.8, "%s: rund 2,5 m hoch" % bp.display_name)
		assert_true(bp.length_with_gun() > bp.hull_length, "%s: das Rohr ragt über die Wanne hinaus" % bp.display_name)
		assert_true(bp.elevation_min < 0.0 and bp.elevation_max > 15.0, "%s: Rohr senk- und hebbar" % bp.display_name)
		assert_true(TankMaterials.has_material(bp.paint_hull) and TankMaterials.has_material(bp.paint_top),
				"%s: Lack ist bekannt" % bp.display_name)
		var bounds := bp.hull_bounds()
		assert_almost(bounds.size.x, bp.hull_width, 0.001, "%s: Kasten so breit wie die Wanne" % bp.display_name)
		assert_almost(bounds.position.y, 0.0, 0.001, "%s: Kasten steht am Boden" % bp.display_name)
	assert_eq(ids.size(), 3, "jeder Typ hat eine eigene Kennung")


func test_running_gear_matches_the_originals() -> void:
	var t34 := TankBlueprint.for_kind(TankBlueprint.Kind.T34)
	assert_eq(t34.faction, TankBlueprint.FACTION_SOVIET, "T-34 ist sowjetisch")
	assert_eq(t34.road_wheels.size(), 5, "T-34: fünf große Laufrollen")
	assert_eq(t34.return_rollers.size(), 0, "T-34: keine Stützrollen")
	assert_true(t34.sprocket.x > 0.0 and t34.idler.x < 0.0, "T-34: Treibrad hinten, Leitrad vorn")
	var p3 := TankBlueprint.for_kind(TankBlueprint.Kind.PANZER_3)
	assert_eq(p3.faction, TankBlueprint.FACTION_GERMAN, "Panzer III ist deutsch")
	assert_eq(p3.road_wheels.size(), 6, "Panzer III: sechs Laufrollen")
	assert_eq(p3.return_rollers.size(), 3, "Panzer III: drei Stützrollen")
	assert_true(p3.sprocket.x < 0.0 and p3.idler.x > 0.0, "Panzer III: Treibrad vorn")
	var p4 := TankBlueprint.for_kind(TankBlueprint.Kind.PANZER_4)
	assert_eq(p4.road_wheels.size(), 8, "Panzer IV: acht Laufrollen")
	assert_eq(p4.return_rollers.size(), 4, "Panzer IV: vier Stützrollen")
	assert_true(t34.road_wheel_radius > p3.road_wheel_radius * 1.4, "die Rollen des T-34 sind deutlich größer")
	assert_true(t34.track_width > p4.track_width, "und seine Ketten breiter")
	for bp in TankBlueprint.all():
		for i in bp.road_wheels.size() - 1:
			assert_true(bp.road_wheels[i + 1] - bp.road_wheels[i] >= bp.road_wheel_radius * 2.0,
					"%s: Laufrollen %d und %d überschneiden sich nicht" % [bp.display_name, i, i + 1])
		assert_almost(bp.road_wheel_height() - bp.road_wheel_radius, bp.track_thickness, 0.0001,
				"%s: die Rollen stehen auf der Kette" % bp.display_name)


# --- Materialien ---------------------------------------------------------------

func test_materials_use_the_environment_shader() -> void:
	for key: StringName in TankMaterials.DEFINITIONS:
		var material := TankMaterials.get_material(key)
		assert_not_null(material, "%s wird gebaut" % key)
		assert_eq(material.shader, PropMaterials.SURFACE_SHADER, "%s nutzt pixel_surface.gdshader wie die Umgebung" % key)
		assert_almost(float(material.get_shader_parameter(&"texel_density")), PropMaterials.TEXEL_DENSITY, 0.001,
				"%s: gleiche Pixeldichte wie die Umgebung" % key)
		assert_eq(TankMaterials.get_material(key), material, "%s: zweiter Abruf liefert dasselbe Material" % key)
	assert_eq(TankMaterials.get_material(&"wood_beam"), PropMaterials.get_material(&"wood_beam"),
			"Holz kommt aus den Materialien der Umgebung")
	assert_true(TankMaterials.has_material(&"burlap_dark"), "Sackleinen ist über PropMaterials bekannt")
	assert_false(TankMaterials.has_material(&"gibt_es_nicht"), "unbekannter Schlüssel")


func test_mud_only_on_the_hull_and_wrecks_lose_their_paint() -> void:
	for pair: Array in [[&"tank_4bo_hull", &"tank_4bo_top"], [&"tank_grey_hull", &"tank_grey_top"]]:
		var hull := TankMaterials.get_material(pair[0])
		var top := TankMaterials.get_material(pair[1])
		assert_true(float(hull.get_shader_parameter(&"dirt_height")) > 0.3, "%s: Schlamm an der Wanne" % pair[0])
		assert_almost(float(top.get_shader_parameter(&"dirt_height")), 0.0, 0.0001, "%s: kein Schlamm am Turm" % pair[1])
		assert_eq(hull.get_shader_parameter(&"albedo"), top.get_shader_parameter(&"albedo"), "gleicher Lack an Wanne und Turm")
	for key: StringName in TankMaterials.WRECKED:
		assert_true(TankMaterials.has_material(TankMaterials.wrecked_key(key)), "Wrack-Ersatz für %s gibt es" % key)
	assert_eq(TankMaterials.wrecked_key(&"tank_rubber"), &"tank_burnt_track", "Gummi verbrennt")
	assert_eq(TankMaterials.wrecked_key(&"void"), &"void", "unbekannte Schlüssel bleiben")
	assert_eq(TankMaterials.get_wrecked_material(&"tank_4bo_top"), TankMaterials.get_material(&"tank_burnt_top"),
			"Lack wird zu verbranntem Stahl")


# --- Panzerplatten-Baukasten ---------------------------------------------------

func test_plates_face_away_from_the_inside_whatever_the_winding() -> void:
	var square := PackedVector3Array([Vector3(-1, 2, -1), Vector3(1, 2, -1), Vector3(1, 2, 1), Vector3(-1, 2, 1)])
	var reversed := square.duplicate()
	reversed.reverse()
	for points: PackedVector3Array in [square, reversed]:
		var b := PropMeshBuilder.new()
		ArmorKit.plate(b, &"tank_steel", points, Vector3.ZERO)
		assert_eq(b.triangle_count(), 2, "Viereck = zwei Dreiecke")
		assert_eq(_inward_triangles(b.commit(TankMaterials.get_material), Vector3.ZERO), 0, "Platte zeigt nach außen")
	var five := PropMeshBuilder.new()
	ArmorKit.plate(five, &"tank_steel", PackedVector3Array([Vector3(0, 0, 3), Vector3(1, 0, 3), Vector3(1.5, 1, 3),
			Vector3(0.5, 2, 3), Vector3(-0.5, 1, 3)]), Vector3.ZERO)
	assert_eq(five.triangle_count(), 3, "Fünfeck = drei Dreiecke")
	var pair := PropMeshBuilder.new()
	ArmorKit.plate_pair(pair, &"tank_steel", PackedVector3Array([Vector3(2, 0, -1), Vector3(2, 0, 1), Vector3(2, 1, 1), Vector3(2, 1, -1)]),
			Vector3(0, 0.5, 0))
	var box := pair.commit(TankMaterials.get_material).get_aabb()
	assert_almost(box.position.x, -2.0, 0.001, "gespiegelte Platte links")
	assert_almost(box.end.x, 2.0, 0.001, "und rechts")
	assert_eq(_inward_triangles(pair.commit(TankMaterials.get_material), Vector3(0, 0.5, 0)), 0, "beide zeigen nach außen")


func test_loft_builds_a_closed_body() -> void:
	var lower := PackedVector3Array([Vector3(-1, 0, -2), Vector3(1, 0, -2), Vector3(1, 0, 2), Vector3(-1, 0, 2)])
	var upper := PackedVector3Array([Vector3(-0.6, 1, -1.5), Vector3(0.6, 1, -1.5), Vector3(0.6, 1, 1.5), Vector3(-0.6, 1, 1.5)])
	var b := PropMeshBuilder.new()
	ArmorKit.loft(b, &"tank_steel", [lower, upper])
	assert_eq(b.triangle_count(), 12, "vier Wände, Boden und Deckel")
	assert_eq(_inward_triangles(b.commit(TankMaterials.get_material), Vector3(0, 0.5, 0)), 0, "alle Flächen zeigen nach außen")
	var open := PropMeshBuilder.new()
	ArmorKit.loft(open, &"tank_steel", [lower, upper], false, true)
	assert_eq(open.triangle_count(), 10, "ohne Boden")
	var sheet := PropMeshBuilder.new()
	ArmorKit.slab(sheet, &"tank_steel", lower, 0.02)
	assert_almost(sheet.commit(TankMaterials.get_material).get_aabb().size.y, 0.02, 0.0001, "Blech hat seine Dicke")
	assert_eq(ArmorKit.symmetric_outline(PackedVector2Array([Vector2(0.5, -1), Vector2(1, 0), Vector2(0.5, 1)])).size(), 6,
			"halber Grundriss wird gespiegelt")


func test_markings_sit_just_above_the_plate() -> void:
	var b := PropMeshBuilder.new()
	ArmorKit.star(b, &"tank_mark_red", Vector3(1, 1, 0), Vector3.RIGHT, Vector3.UP, 0.2)
	assert_eq(b.triangle_count(), 10, "Stern aus zehn Dreiecken")
	var star := b.commit(TankMaterials.get_material).get_aabb()
	assert_between(star.position.x, 1.0, 1.02, "Stern liegt knapp vor der Platte")
	assert_almost(star.end.y, 1.2, 0.001, "obere Zacke zeigt nach oben")
	var cross := PropMeshBuilder.new()
	ArmorKit.balkenkreuz(cross, Vector3(0, 1, 2), Vector3.BACK, Vector3.UP, 0.3)
	assert_eq(cross.material_keys().size(), 2, "Balkenkreuz: weiß und schwarz")
	var box := cross.commit(TankMaterials.get_material).get_aabb()
	assert_almost(box.size.x, 0.3, 0.001, "Balken 30 cm lang")
	assert_almost(box.size.y, 0.3, 0.001, "und gleich hoch")
	assert_between(box.position.z, 2.0, 2.02, "liegt knapp vor der Platte")


# --- Ketten --------------------------------------------------------------------

func test_track_wraps_all_wheels() -> void:
	for bp in TankBlueprint.all():
		var layout := bp.track_layout()
		assert_almost(float(layout.link_count()) * layout.link_pitch(), layout.length(), 0.001,
				"%s: ganze Zahl Glieder" % bp.display_name)
		assert_between(layout.link_pitch(), bp.track_pitch * 0.9, bp.track_pitch * 1.1, "%s: Gliedlänge wie geplant" % bp.display_name)
		assert_between(float(layout.link_count()), 50.0, 110.0, "%s: plausible Gliederzahl" % bp.display_name)
		var centers := layout.link_centers()
		assert_eq(centers.size(), layout.link_count(), "%s: eine Mitte je Glied" % bp.display_name)
		var lowest := INF
		var front := INF
		var rear := -INF
		for p in centers:
			lowest = minf(lowest, p.y)
			front = minf(front, p.x)
			rear = maxf(rear, p.x)
		assert_almost(lowest, bp.track_thickness * 0.5, 0.01, "%s: das untere Trum liegt am Boden" % bp.display_name)
		assert_true(front < minf(bp.sprocket.x, bp.idler.x) and rear > maxf(bp.sprocket.x, bp.idler.x),
				"%s: die Kette umschließt Treib- und Leitrad" % bp.display_name)
		assert_true(layout.top_height() < bp.turret_pivot.y, "%s: die Kette bleibt unter dem Wannendach" % bp.display_name)
		for wheel in bp.track_wheels():
			var hub := Vector2(wheel.x, wheel.y)
			for p in centers:
				assert_true(p.distance_to(hub) > wheel.z - 0.03 or p.y > wheel.y,
						"%s: kein Glied steckt in einem Rad" % bp.display_name)


func test_track_phase_moves_the_links_like_driving_forward() -> void:
	var bp := TankBlueprint.for_kind(TankBlueprint.Kind.T34)
	var layout := bp.track_layout()
	var still := layout.link_centers(0.0)
	var moved := layout.link_centers(0.5)
	var checked := 0
	for i in still.size():
		if still[i].y < 0.1 and absf(still[i].x) < 1.5:
			checked += 1
			assert_almost(moved[i].x - still[i].x, layout.link_pitch() * 0.5, 0.01, "unten wandern die Glieder nach hinten")
	assert_true(checked > 5, "das untere Trum wurde geprüft (%d Glieder)" % checked)
	var full := layout.link_centers(1.0)
	assert_almost(full[0].distance_to(still[1]), 0.0, 0.001, "eine ganze Phase = ein Glied weiter")
	var links := PropMeshBuilder.new()
	layout.build_links(links, &"tank_track", bp.track_width)
	assert_eq(links.triangle_count(), layout.link_count() * 10, "jedes Glied ein Kasten ohne Innenseite")
	var ground_only := PropMeshBuilder.new()
	layout.build_links(ground_only, &"tank_track", bp.track_width, 0.0, bp.road_wheel_height())
	assert_true(ground_only.triangle_count() < links.triangle_count() * 0.7, "abgeworfene Kette: nur das untere Trum")
	assert_true(ground_only.triangle_count() > 0, "aber nicht leer")


# --- Bauteile ------------------------------------------------------------------

func test_every_tank_is_detailed_and_complete() -> void:
	for bp in TankBlueprint.all():
		for variant in TankMeshBuilder.VARIANTS:
			var parts := TankMeshLibrary.get_parts(bp.kind, variant)
			var label := "%s Ausführung %d" % [bp.display_name, variant]
			assert_between(float(parts.triangle_count), float(MIN_TRIANGLES), float(MAX_TRIANGLES), "%s: Dreiecke" % label)
			for mesh: ArrayMesh in [parts.hull, parts.turret, parts.mantlet, parts.barrel]:
				assert_not_null(mesh, "%s: Bauteil vorhanden" % label)
				assert_true(mesh.get_surface_count() >= 1, "%s: Bauteil hat Flächen" % label)
			assert_eq(parts.track_phases.size(), TankMeshBuilder.TRACK_PHASES, "%s: Kettenphasen" % label)
			assert_null(parts.track_broken, "%s: fahrbereit, keine abgeworfene Kette" % label)
			assert_eq(parts.triangle_count, _triangles(parts.hull) + _triangles(parts.turret) + _triangles(parts.mantlet)
					+ _triangles(parts.barrel) + 2 * _triangles(parts.track_phases[0]), "%s: Zählung stimmt" % label)
			assert_almost(parts.track_pitch, bp.track_layout().link_pitch(), 0.0001, "%s: Gliedlänge gemerkt" % label)


func test_tanks_have_the_size_of_their_blueprint() -> void:
	for bp in TankBlueprint.all():
		for variant in TankMeshBuilder.VARIANTS:
			var parts := TankMeshLibrary.get_parts(bp.kind, variant)
			var label := "%s Ausführung %d" % [bp.display_name, variant]
			var hull := parts.hull.get_aabb()
			assert_between(hull.size.x, bp.hull_width - 0.15, bp.hull_width + 0.25, "%s: Breite" % label)
			assert_between(hull.size.z, bp.hull_length - 0.15, bp.hull_length + 0.35, "%s: Länge" % label)
			assert_between(hull.position.y, 0.0, 0.1, "%s: nichts unter dem Boden" % label)
			assert_almost(hull.get_center().x, 0.0, 0.06, "%s: mittig" % label)
			var turret := parts.turret.get_aabb()
			assert_between(bp.turret_pivot.y + turret.end.y, bp.height - 0.3, bp.height + 0.3, "%s: Höhe mit Turm" % label)
			assert_true(turret.size.x < bp.hull_width, "%s: Turm schmaler als die Wanne" % label)
			var barrel := parts.barrel.get_aabb()
			assert_almost(barrel.position.z, -bp.muzzle_distance, 0.02, "%s: Mündung dort, wo der Bauplan sie nennt" % label)
			assert_true(barrel.size.x >= bp.caliber, "%s: Rohr dicker als das Kaliber" % label)
			assert_almost(barrel.get_center().x, 0.0, 0.01, "%s: Rohr auf der Achse" % label)
			var track := parts.track_phases[0].get_aabb()
			assert_almost(track.size.x, bp.track_width, 0.001, "%s: Kettenbreite" % label)
			assert_almost(track.get_center().x, 0.0, 0.001, "%s: Kette um x = 0 gebaut" % label)
			assert_true(bp.track_center + bp.track_width * 0.5 <= hull.end.x + 0.05, "%s: Kette steht nicht über" % label)


func test_tank_meshes_use_only_known_materials() -> void:
	var fallback := PropMaterials.get_material(PropMaterials.FALLBACK)
	for bp in TankBlueprint.all():
		for wrecked: bool in [false, true]:
			var parts := TankMeshLibrary.get_parts(bp.kind, 0, wrecked)
			var meshes: Array[ArrayMesh] = [parts.hull, parts.turret, parts.mantlet, parts.barrel, parts.track_phases[0]]
			for mesh in meshes:
				for surface in mesh.get_surface_count():
					var material := mesh.surface_get_material(surface) as ShaderMaterial
					assert_not_null(material, "%s: Fläche hat ein Material" % bp.display_name)
					assert_ne(material, fallback, "%s: kein Ersatzmaterial (Schlüssel fehlt)" % bp.display_name)
					if wrecked:
						assert_false(String(material.resource_name).contains("4bo") or String(material.resource_name).contains("grey"),
								"%s: am Wrack ist kein Lack mehr (%s)" % [bp.display_name, material.resource_name])


func test_parts_are_shared_and_reproducible() -> void:
	var a := TankMeshLibrary.get_parts(TankBlueprint.Kind.PANZER_4, 1)
	assert_eq(TankMeshLibrary.get_parts(TankBlueprint.Kind.PANZER_4, 1), a, "dieselben Bauteile für alle Panzer IV dieser Ausführung")
	assert_eq(TankMeshLibrary.get_parts(TankBlueprint.Kind.PANZER_4, 1 + TankMeshBuilder.VARIANTS), a, "Ausführung läuft im Kreis")
	assert_ne(TankMeshLibrary.get_parts(TankBlueprint.Kind.PANZER_4, 1, true), a, "Wrack ist ein eigener Satz")
	assert_ne(TankMeshLibrary.get_parts(TankBlueprint.Kind.PANZER_3, 1), a, "anderer Typ, andere Bauteile")
	for bp in TankBlueprint.all():
		var first := TankMeshLibrary.create_builder(bp.kind, 2).build()
		var second := TankMeshLibrary.create_builder(bp.kind, 2).build()
		assert_eq(first.triangle_count, second.triangle_count, "%s: gleicher Bauplan, gleicher Panzer" % bp.display_name)
		assert_eq(first.hull.get_aabb(), second.hull.get_aabb(), "%s: gleiche Ausdehnung" % bp.display_name)
		var counts: Dictionary = {}
		for variant in TankMeshBuilder.VARIANTS:
			counts[TankMeshLibrary.get_parts(bp.kind, variant).triangle_count] = true
		assert_eq(counts.size(), TankMeshBuilder.VARIANTS, "%s: die Ausführungen unterscheiden sich" % bp.display_name)
	var p := Vector3(31.0, 0.0, -12.0)
	assert_eq(TankMeshLibrary.choose_variant(p), TankMeshLibrary.choose_variant(p), "gleiche Stelle, gleiche Ausführung")
	var seen: Dictionary = {}
	for i in 40:
		var variant := TankMeshLibrary.choose_variant(Vector3(float(i) * 9.1, 0.0, float(i) * -4.3))
		assert_between(float(variant), 0.0, float(TankMeshBuilder.VARIANTS - 1), "gültige Ausführung")
		seen[variant] = true
	assert_eq(seen.size(), TankMeshBuilder.VARIANTS, "über die Karte kommen alle Ausführungen vor")


func test_track_phases_differ_and_wrecks_throw_a_track() -> void:
	for bp in TankBlueprint.all():
		var parts := TankMeshLibrary.get_parts(bp.kind, 0)
		var first: PackedVector3Array = parts.track_phases[0].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var second: PackedVector3Array = parts.track_phases[1].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		assert_eq(first.size(), second.size(), "%s: jede Phase hat gleich viele Punkte" % bp.display_name)
		assert_true(first[0].distance_to(second[0]) > 0.01, "%s: die Phasen sind gegeneinander verschoben" % bp.display_name)
		var wreck := TankMeshLibrary.get_parts(bp.kind, 0, true)
		assert_true(wreck.wrecked, "%s: als Wrack gebaut" % bp.display_name)
		assert_not_null(wreck.track_broken, "%s: Wrack hat eine abgeworfene Kette" % bp.display_name)
		assert_true(_triangles(wreck.track_broken) < _triangles(wreck.track_phases[0]), "%s: ihr fehlt das obere Trum" % bp.display_name)
		assert_true(wreck.track_broken.get_aabb().end.y < bp.road_wheel_height() + bp.track_thickness,
				"%s: sie liegt am Boden" % bp.display_name)
		assert_true(absf(wreck.rest_turret_yaw) > deg_to_rad(20.0), "%s: der Turm des Wracks ist verdreht" % bp.display_name)
		assert_almost(wreck.rest_gun_elevation, deg_to_rad(bp.elevation_min), 0.0001, "%s: das Rohr hängt" % bp.display_name)
		assert_almost(parts.rest_turret_yaw, 0.0, 0.0001, "%s: fahrbereit schaut der Turm nach vorn" % bp.display_name)
