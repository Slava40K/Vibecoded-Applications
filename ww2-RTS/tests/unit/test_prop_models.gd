extends "res://tests/framework/test_case.gd"
## Grafik-Überarbeitung: Modelle der Umgebung ohne Karte (PropMeshBuilder,
## PropMaterials, PropRandom, Bäume, Zäune, Sandsäcke, Häuser, Streu-Regeln,
## Einschlag-Profile, Geländemasken). Spezifikation: GRAFIK_UPDATE.md.

## Dreiecke der alten Platzhalter-Modelle (zum Vergleich: „drastisch mehr Polygone").
const OLD_TREE_TRIANGLES: int = 40
const OLD_FENCE_TRIANGLES: int = 48
const OLD_SANDBAG_TRIANGLES: int = 168
const OLD_HOUSE_TRIANGLES: int = 250


# --- PropMeshBuilder -----------------------------------------------------------

func test_builder_box_has_twelve_triangles_and_skips_faces() -> void:
	var b := PropMeshBuilder.new()
	b.box(&"rock", Vector3.ZERO, Vector3(2, 1, 3))
	assert_eq(b.triangle_count(), 12, "Quader: 6 Flächen × 2 Dreiecke")
	var open := PropMeshBuilder.new()
	open.box(&"rock", Vector3.ZERO, Vector3(2, 1, 3), Transform3D.IDENTITY, 1.0, PropMeshBuilder.FACE_BOTTOM)
	assert_eq(open.triangle_count(), 10, "ohne Boden: 5 Flächen")
	var sides_only := PropMeshBuilder.new()
	sides_only.box(&"rock", Vector3.ZERO, Vector3(2, 1, 3), Transform3D.IDENTITY, 1.0,
			PropMeshBuilder.FACE_BOTTOM | PropMeshBuilder.FACE_TOP)
	assert_eq(sides_only.triangle_count(), 8, "nur die vier Seiten")


## Jedes Dreieck muss so gewickelt sein, dass seine Vorderseite (Uhrzeigersinn
## in Godot) in Richtung der gespeicherten Normale zeigt, und beim Quader vom
## Mittelpunkt weg. Sonst wären Flächen von außen unsichtbar.
func test_builder_box_faces_point_outward() -> void:
	var b := PropMeshBuilder.new()
	var center := Vector3(1, 2, 3)
	b.box(&"rock", center, Vector3(2, 1, 3))
	var mesh := b.commit(PropMaterials.get_material)
	assert_eq(mesh.get_surface_count(), 1, "ein Material = eine Fläche")
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	assert_eq(indices.size(), 36, "12 Dreiecke")
	var wrong := 0
	for t in range(0, indices.size(), 3):
		var a := vertices[indices[t]]
		var c := vertices[indices[t + 1]]
		var d := vertices[indices[t + 2]]
		var front := (d - a).cross(c - a)
		if front.dot(normals[indices[t]]) <= 0.0 or front.dot((a + c + d) / 3.0 - center) <= 0.0:
			wrong += 1
	assert_eq(wrong, 0, "alle Dreiecke zeigen nach außen")


func test_builder_tube_and_blob_face_outward() -> void:
	var b := PropMeshBuilder.new()
	b.cylinder(&"bark_pine", Vector3.ZERO, Vector3(0, 3, 0), 0.4, 0.3, 8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	b.blob(&"rock", Vector3(5, 0, 0), Vector3(1, 0.6, 0.8), rng, 0.1, 8, 5)
	var mesh := b.commit(PropMaterials.get_material)
	assert_eq(mesh.get_surface_count(), 2, "zwei Materialien = zwei Flächen")
	var centers: Array[Vector3] = [Vector3(0, 1.5, 0), Vector3(5, 0, 0)]
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var middle := centers[0] if vertices[0].x < 2.5 else centers[1]
		var wrong := 0
		var total := 0
		for t in range(0, indices.size(), 3):
			var a := vertices[indices[t]]
			var c := vertices[indices[t + 1]]
			var d := vertices[indices[t + 2]]
			var front := (d - a).cross(c - a)
			if front.length_squared() < 1e-10:
				continue   # entartetes Dreieck an einer Spitze
			total += 1
			if front.dot((a + c + d) / 3.0 - middle) <= 0.0:
				wrong += 1
		assert_true(total > 10, "Fläche %d hat Dreiecke" % surface)
		assert_eq(wrong, 0, "Fläche %d: alle Dreiecke zeigen nach außen" % surface)


func test_builder_transform_moves_shapes() -> void:
	var b := PropMeshBuilder.new()
	b.box(&"rock", Vector3.ZERO, Vector3.ONE, Transform3D(Basis.IDENTITY, Vector3(10, 0, 0)))
	var box := b.commit(PropMaterials.get_material).get_aabb()
	assert_almost(box.get_center().x, 10.0, 0.001, "Quader liegt an der verschobenen Stelle")
	assert_almost(box.size.x, 1.0, 0.001, "Größe bleibt")
	assert_true(PropMeshBuilder.new().is_empty(), "neuer Sammler ist leer")
	assert_false(b.is_empty(), "nach dem Quader nicht mehr")


# --- PropMaterials und PropRandom ----------------------------------------------

func test_materials_are_shared_and_fall_back() -> void:
	assert_true(PropMaterials.has_material(&"wall_brick"), "Ziegelwand ist bekannt")
	assert_false(PropMaterials.has_material(&"gibt_es_nicht"), "unbekannter Schlüssel")
	var a := PropMaterials.get_material(&"wall_brick")
	assert_not_null(a, "Material wird gebaut")
	assert_eq(PropMaterials.get_material(&"wall_brick"), a, "zweiter Abruf liefert dasselbe Material (Flyweight)")
	allow_errors()
	var fallback := PropMaterials.get_material(&"gibt_es_nicht")
	assert_eq(fallback, PropMaterials.get_material(PropMaterials.FALLBACK), "unbekannt -> Ersatzmaterial statt Absturz")


func test_materials_use_finer_pixels_than_the_old_look() -> void:
	var wall := PropMaterials.get_material(&"wall_plaster_white") as ShaderMaterial
	assert_true(float(wall.get_shader_parameter(&"texel_density")) >= 20.0, "mindestens 20 Pixel je Meter (alt: 8)")
	assert_true(PropMaterials.is_foliage(&"needles_spruce"), "Nadeln nutzen den Laub-Shader")
	assert_false(PropMaterials.is_foliage(&"wall_brick"), "Mauern nicht")


func test_random_depends_only_on_position() -> void:
	var p := Vector3(12.3, 0.0, -45.6)
	assert_eq(PropRandom.seed_at(p, 1), PropRandom.seed_at(p, 1), "gleiche Stelle, gleicher Startwert")
	assert_eq(PropRandom.seed_at(p + Vector3(0, 5, 0), 1), PropRandom.seed_at(p, 1), "die Höhe spielt keine Rolle")
	assert_ne(PropRandom.seed_at(p, 1), PropRandom.seed_at(p, 2), "anderes Salz, anderer Startwert")
	assert_ne(PropRandom.seed_at(p, 1), PropRandom.seed_at(p + Vector3(1, 0, 0), 1), "andere Stelle, anderer Startwert")
	for i in 50:
		var value := PropRandom.noise(float(i) * 3.7, float(i) * -2.1, 20.0, 3)
		assert_between(value, 0.0, 1.0, "Rauschen bleibt in 0..1")


# --- Bäume ---------------------------------------------------------------------

func test_every_tree_has_far_more_triangles_than_the_placeholder() -> void:
	for species in TreeMeshLibrary.Species.values():
		for variant in TreeMeshLibrary.VARIANTS:
			var count := TreeMeshLibrary.build(species, variant).triangle_count()
			assert_true(count >= OLD_TREE_TRIANGLES * 4,
					"Baumart %d Form %d: %d Dreiecke (alt: %d)" % [species, variant, count, OLD_TREE_TRIANGLES])


func test_tree_meshes_are_shared() -> void:
	var a := TreeMeshLibrary.get_mesh(TreeMeshLibrary.Species.SPRUCE, 0)
	assert_eq(TreeMeshLibrary.get_mesh(TreeMeshLibrary.Species.SPRUCE, 0), a, "dasselbe Mesh für alle Fichten dieser Form")
	assert_eq(TreeMeshLibrary.get_mesh(TreeMeshLibrary.Species.SPRUCE, TreeMeshLibrary.VARIANTS), a, "Form läuft im Kreis")
	assert_ne(TreeMeshLibrary.get_mesh(TreeMeshLibrary.Species.PINE, 0), a, "andere Art, anderes Mesh")


func test_tree_choice_is_reproducible_and_reacts_to_damage() -> void:
	var destroyed_without := 0
	for i in 300:
		var p := Vector3(float(i) * 7.3 - 900.0, 0.0, float(i % 17) * 11.9)
		var choice := TreeMeshLibrary.choose(p, 0.0)
		assert_eq(TreeMeshLibrary.choose(p, 0.0), choice, "gleiche Stelle, gleicher Baum")
		assert_between(float(choice.y), 0.0, float(TreeMeshLibrary.VARIANTS - 1), "gültige Form")
		if choice.x == TreeMeshLibrary.Species.SNAPPED or choice.x == TreeMeshLibrary.Species.BURNT:
			destroyed_without += 1
		var hit := TreeMeshLibrary.choose(p, 1.0)
		assert_true(hit.x == TreeMeshLibrary.Species.SNAPPED or hit.x == TreeMeshLibrary.Species.BURNT,
				"voller Schaden: der Baum ist abgebrochen oder verbrannt")
	assert_true(destroyed_without < 30, "ohne Krater sind nur einzelne Bäume zerstört (%d von 300)" % destroyed_without)


func test_snapped_trees_stay_tall_enough_for_the_collision() -> void:
	for variant in TreeMeshLibrary.VARIANTS:
		var box := TreeMeshLibrary.get_mesh(TreeMeshLibrary.Species.SNAPPED, variant).get_aabb()
		assert_true(box.end.y >= TreeMeshLibrary.MIN_SNAPPED_HEIGHT, "abgebrochener Stamm Form %d ist %.2f m hoch" % [variant, box.end.y])
	for variant in TreeMeshLibrary.VARIANTS:
		var box := TreeMeshLibrary.get_mesh(TreeMeshLibrary.Species.SPRUCE, variant).get_aabb()
		assert_between(box.end.y, 8.0, 12.0, "Fichte etwa so hoch wie der alte Baum (9,5 m)")
		assert_true(box.position.y <= 0.05, "Fuß steht im Ursprung")


# --- Zäune und Sandsäcke -------------------------------------------------------

func test_fences_fit_the_collision_and_are_detailed() -> void:
	for kind in FenceMeshLibrary.Kind.values():
		for variant in FenceMeshLibrary.VARIANTS:
			var builder := FenceMeshLibrary.build(kind, variant)
			assert_true(builder.triangle_count() >= OLD_FENCE_TRIANGLES * 3,
					"Zaun %d/%d: %d Dreiecke (alt: %d)" % [kind, variant, builder.triangle_count(), OLD_FENCE_TRIANGLES])
			var box := FenceMeshLibrary.get_mesh(kind, variant).get_aabb()
			assert_true(box.position.x >= -1.7 and box.end.x <= 1.7, "Zaun %d/%d bleibt in 3 m Länge" % [kind, variant])
			assert_true(box.end.y <= 1.5, "Zaun %d/%d höchstens 1,5 m hoch (Kollision 1,2 m)" % [kind, variant])
			assert_true(box.position.z >= -0.6 and box.end.z <= 0.6, "Zaun %d/%d bleibt schmal" % [kind, variant])


func test_fence_rows_share_one_style() -> void:
	var first := FenceMeshLibrary.choose(Vector3(10, 0, 10))
	assert_eq(FenceMeshLibrary.choose(Vector3(10, 0, 10)), first, "gleiche Stelle, gleicher Zaun")
	var styles: Dictionary = {}
	for i in 12:
		# Eine Zaunreihe: Stücke im Abstand von 3 m innerhalb eines Flecks
		var choice := FenceMeshLibrary.choose(Vector3(3.0 + float(i) * 3.0, 0, 20))
		if choice.x != FenceMeshLibrary.Kind.BROKEN:
			styles[choice.x] = true
	assert_eq(styles.size(), 1, "heile Stücke einer Reihe haben dieselbe Bauart")


func test_sandbags_fit_the_collision_and_are_detailed() -> void:
	for variant in SandbagMeshLibrary.VARIANTS:
		var builder := SandbagMeshLibrary.build(variant)
		assert_true(builder.triangle_count() >= OLD_SANDBAG_TRIANGLES * 4,
				"Sandsäcke %d: %d Dreiecke (alt: %d)" % [variant, builder.triangle_count(), OLD_SANDBAG_TRIANGLES])
		var box := SandbagMeshLibrary.get_mesh(variant).get_aabb()
		assert_between(box.size.x, 2.6, 3.6, "rund 3 m breit")
		assert_between(box.end.y, 0.75, 1.05, "rund 0,9 m hoch (Kollision und Deckung)")


# --- Häuser --------------------------------------------------------------------

func test_house_styles_use_known_materials() -> void:
	var styles := HouseStyle.all()
	assert_true(styles.size() >= 6, "mindestens sechs Bauweisen (alt: eine)")
	var names: Dictionary = {}
	for style in styles:
		names[style.name] = true
		for key: StringName in [style.wall, style.wall_burnt, style.roof, style.trim, style.door]:
			assert_true(PropMaterials.has_material(key), "%s: Material %s gibt es" % [style.name, key])
		for optional: StringName in [style.gable, style.shutter]:
			assert_true(optional == &"" or PropMaterials.has_material(optional), "%s: Material %s gibt es" % [style.name, optional])
		assert_true(style.roof_thickness > 0.0, "%s: Dach hat eine Dicke" % style.name)
	assert_eq(names.size(), styles.size(), "jede Bauweise hat einen eigenen Namen")
	var p := Vector3(40, 0, 2)
	assert_eq(HouseStyle.choose(p), HouseStyle.choose(p), "gleiche Stelle, gleiche Bauweise")


func test_every_house_is_detailed_and_stays_on_its_plot() -> void:
	for style in HouseStyle.all():
		for damage in HouseMeshBuilder.Damage.values():
			var builder := HouseMeshBuilder.new(style, damage, 4711).build()
			assert_true(builder.triangle_count() >= OLD_HOUSE_TRIANGLES * 6,
					"%s Schaden %d: %d Dreiecke (alt: %d)" % [style.name, damage, builder.triangle_count(), OLD_HOUSE_TRIANGLES])
			var box := builder.commit(PropMaterials.get_material).get_aabb()
			assert_true(absf(box.position.x) <= 5.3 and absf(box.end.x) <= 5.3, "%s Schaden %d: bleibt in x auf dem Grundstück" % [style.name, damage])
			assert_true(absf(box.position.z) <= 6.3 and absf(box.end.z) <= 6.3, "%s Schaden %d: bleibt in z auf dem Grundstück" % [style.name, damage])
			assert_true(box.position.y >= -0.5, "%s Schaden %d: nichts unter dem Boden" % [style.name, damage])


func test_house_is_reproducible() -> void:
	var style := HouseStyle.all()[2]
	var a := HouseMeshBuilder.new(style, HouseMeshBuilder.Damage.SHELLED, 99).build()
	var b := HouseMeshBuilder.new(style, HouseMeshBuilder.Damage.SHELLED, 99).build()
	assert_eq(a.triangle_count(), b.triangle_count(), "gleicher Bauplan, gleiches Haus")
	assert_eq(a.commit(PropMaterials.get_material).get_aabb(), b.commit(PropMaterials.get_material).get_aabb(), "gleiche Ausdehnung")


func test_house_roof_follows_the_damage() -> void:
	var style := HouseStyle.all()[0]
	var cells := 2 * HouseMeshBuilder.ROOF_CELLS_X * HouseMeshBuilder.ROOF_CELLS_Z
	var counts: Array[int] = []
	for damage in HouseMeshBuilder.Damage.values():
		var house := HouseMeshBuilder.new(style, damage, 31)
		house.build()
		var present := 0
		for side: int in [-1, 1]:
			for i in HouseMeshBuilder.ROOF_CELLS_X:
				for j in HouseMeshBuilder.ROOF_CELLS_Z:
					if house.has_roof_cell(side, i, j):
						present += 1
		counts.append(present)
	assert_eq(counts[HouseMeshBuilder.Damage.INTACT], cells, "heiles Haus: das Dach ist vollständig")
	assert_true(counts[HouseMeshBuilder.Damage.WORN] > cells * 0.8, "verwittert: nur einzelne Felder fehlen")
	assert_true(counts[HouseMeshBuilder.Damage.SHELLED] < counts[HouseMeshBuilder.Damage.WORN], "Granattreffer: ein Loch im Dach")
	assert_true(counts[HouseMeshBuilder.Damage.SHELLED] > 0, "aber ein Teil des Dachs steht noch")
	assert_eq(counts[HouseMeshBuilder.Damage.BURNT], 0, "ausgebrannt: kein Dach mehr")


func test_house_walls_never_drop_below_the_ruin_minimum() -> void:
	var style := HouseStyle.all()[0]
	var intact := HouseMeshBuilder.new(style, HouseMeshBuilder.Damage.INTACT, 5)
	assert_almost(intact.wall_top_at(3.0, 0.0, 3.0), 3.0, 0.0001, "heil: Mauer in voller Höhe")
	var lowered := 0
	for seed_value in 12:
		var ruin := HouseMeshBuilder.new(style, HouseMeshBuilder.Damage.BURNT, 100 + seed_value)
		for step in 40:
			var x := -3.0 + 6.0 * float(step) / 39.0
			var top := ruin.wall_top_at(x, 4.0, 3.0)
			assert_between(top, HouseMeshBuilder.MIN_RUIN_HEIGHT, 3.0, "Ruine: Mauer zwischen Mindesthöhe und voller Höhe")
			assert_almost(ruin.wall_top_at(x, 4.0, 3.0), top, 0.0001, "gleiche Stelle, gleiche Höhe (Ecken passen zusammen)")
			if top < 2.9:
				lowered += 1
	assert_true(lowered > 20, "Ruinen haben eingerissene Mauern (%d Stellen)" % lowered)


func test_house_openings_match_the_prefab() -> void:
	var walls := HouseMeshBuilder.walls()
	assert_eq(walls.size(), 4, "vier Außenwände")
	var doors := 0
	var windows := 0
	for wall in walls:
		assert_almost(wall.out.length(), 1.0, 0.0001, "Außenrichtung ist ein Einheitsvektor")
		for opening in wall.openings:
			if opening.is_door:
				doors += 1
				assert_almost(opening.width, 1.6, 0.0001, "Tür 1,6 m breit wie in der Kollision")
				assert_almost(opening.top, 2.1, 0.0001, "Tür 2,1 m hoch")
				assert_eq(wall.out, Vector3.BACK, "Tür an der Vorderseite (+Z)")
			else:
				windows += 1
				assert_almost(opening.sill, 0.9, 0.0001, "Brüstung 0,9 m")
				assert_almost(opening.top, 1.9, 0.0001, "Sturz 1,9 m")
			assert_true(absf(opening.center) + opening.width * 0.5 < wall.length * 0.5, "Öffnung liegt in der Wand")
	assert_eq(doors, 1, "eine Tür")
	assert_eq(windows, 8, "acht Fenster (eines je Deckungspunkt)")
	assert_almost(HouseMeshBuilder.roof_height_at(0.0), 5.2, 0.0001, "First 5,2 m hoch wie das alte Dach")


# --- Streu-Regeln ----------------------------------------------------------------

func _sample(road: float = 0.0, field: float = 0.0, crater: float = 0.0, trees: float = 0.0) -> ScatterSample:
	var sample := ScatterSample.new()
	sample.road = road
	sample.field = field
	sample.crater = crater
	sample.trees = trees
	sample.clump = 0.8
	sample.patch = 0.8
	return sample


func _layer(kind: int) -> ScatterLayer:
	for layer in ScatterLayer.standard_layers():
		if layer.kind == kind:
			return layer
	return null


func test_scatter_layers_cover_all_kinds() -> void:
	var layers := ScatterLayer.standard_layers()
	var kinds: Dictionary = {}
	for layer in layers:
		kinds[layer.kind] = true
		assert_true(layer.density > 0.0 and layer.view_distance > 20.0 and layer.chunk_size > 4.0, "Sorte %d hat sinnvolle Werte" % layer.kind)
		assert_true(layer.scale_max >= layer.scale_min, "Sorte %d: Maßstab von klein nach groß" % layer.kind)
		assert_between(layer.weight(_sample()), 0.0, 1.0, "Gewicht bleibt in 0..1")
	assert_eq(kinds.size(), ScatterMeshLibrary.Kind.size(), "jede Modellart wird gestreut")


func test_grass_avoids_roads_fields_and_craters() -> void:
	var grass := _layer(ScatterMeshLibrary.Kind.GRASS)
	assert_true(grass.weight(_sample()) > 0.3, "Gras wächst auf der Wiese")
	assert_eq(grass.weight(_sample(1.0)), 0.0, "nicht auf dem Weg")
	assert_eq(grass.weight(_sample(0.0, 1.0)), 0.0, "nicht auf dem Feld")
	assert_eq(grass.weight(_sample(0.0, 0.0, 1.0)), 0.0, "nicht im Krater")
	assert_false(grass.casts_shadow, "Gras wirft keinen Schatten (Leistung)")


func test_special_layers_need_their_ground() -> void:
	var stubble := _layer(ScatterMeshLibrary.Kind.STUBBLE)
	assert_eq(stubble.weight(_sample()), 0.0, "Stoppeln nicht auf der Wiese")
	assert_true(stubble.weight(_sample(0.0, 1.0)) > 0.3, "Stoppeln auf dem Feld")
	var fern := _layer(ScatterMeshLibrary.Kind.FERN)
	assert_eq(fern.weight(_sample()), 0.0, "Farn nicht ohne Bäume")
	assert_true(fern.weight(_sample(0.0, 0.0, 0.0, 1.0)) > 0.3, "Farn im Wald")
	var debris := _layer(ScatterMeshLibrary.Kind.DEBRIS)
	assert_eq(debris.weight(_sample()), 0.0, "Auswurf nicht ohne Krater")
	assert_true(debris.weight(_sample(0.0, 0.0, 0.4)) > 0.3, "Auswurf am Kraterrand")
	var stump := _layer(ScatterMeshLibrary.Kind.STUMP)
	assert_eq(stump.weight(_sample(1.0, 0.0, 0.0, 1.0)), 0.0, "keine Stümpfe auf dem Weg")


func test_scatter_meshes_exist_for_every_kind() -> void:
	for kind in ScatterMeshLibrary.Kind.values():
		for variant in ScatterMeshLibrary.VARIANTS:
			var builder := ScatterMeshLibrary.build(kind, variant)
			assert_true(builder.triangle_count() >= 12, "Streugut %d/%d hat Geometrie" % [kind, variant])
			var box := ScatterMeshLibrary.get_mesh(kind, variant).get_aabb()
			assert_true(box.size.length() < 8.0, "Streugut %d/%d bleibt klein" % [kind, variant])


# --- Einschlag-Profile ---------------------------------------------------------

func test_every_surface_has_an_impact_profile() -> void:
	for surface: StringName in [Surface.GROUND, Surface.EARTH, Surface.WOOD, Surface.STONE, Surface.METAL, Surface.WATER, Surface.FLESH]:
		var profile := ImpactProfile.for_surface(surface)
		assert_eq(profile.surface, surface, "eigenes Profil für %s" % surface)
		assert_eq(ImpactProfile.for_surface(surface), profile, "Profile werden geteilt (Flyweight)")
		assert_true(profile.lifetime <= ImpactProfile.MAX_LIFETIME, "%s: räumt spätestens nach %.1f s auf" % [surface, ImpactProfile.MAX_LIFETIME])
		assert_true(profile.lifetime >= profile.longest_particle_lifetime(), "%s: Teilchen werden nicht mitten im Flug entfernt" % surface)
		var clouds := 0
		var flying := 0
		for layer in profile.layers:
			if layer.get("cloud", false):
				clouds += 1
			else:
				flying += 1
			assert_true(int(layer["amount"]) > 0 and (layer["tints"] as Array).size() > 0, "%s: Schicht hat Teilchen und Farben" % surface)
		assert_true(clouds >= 1, "%s: eine Wolke" % surface)
		assert_true(flying >= 1, "%s: fliegende Teilchen" % surface)


func test_unknown_surfaces_fall_back_to_ground() -> void:
	var ground := ImpactProfile.for_surface(Surface.GROUND)
	assert_eq(ImpactProfile.for_surface(&"unbekannt"), ground, "unbekannte Oberfläche -> Erdboden")
	assert_eq(ImpactProfile.for_surface(&""), ground, "leere Oberfläche -> Erdboden")


func test_blood_is_red_and_dust_is_not() -> void:
	for layer in ImpactProfile.for_surface(Surface.FLESH).layers:
		for tint: Color in layer["tints"]:
			assert_true(tint.r > tint.g * 4.0 and tint.r > tint.b * 4.0, "Blut ist rot: %s" % tint)
	for surface: StringName in [Surface.GROUND, Surface.EARTH, Surface.STONE]:
		for layer in ImpactProfile.for_surface(surface).layers:
			for tint: Color in layer["tints"]:
				assert_true(tint.r < tint.g * 2.0, "%s: Erde und Stein sind nicht rot: %s" % [surface, tint])


func test_spray_direction() -> void:
	var incoming := Vector3(0.0, -0.2, -1.0).normalized()
	for surface: StringName in [Surface.GROUND, Surface.EARTH, Surface.WOOD, Surface.STONE, Surface.METAL, Surface.WATER, Surface.FLESH]:
		var profile := ImpactProfile.for_surface(surface)
		assert_eq(profile.spray_direction(Vector3.ZERO), Vector3.UP, "%s: ohne Schussrichtung senkrecht nach oben" % surface)
		var spray := profile.spray_direction(incoming)
		assert_almost(spray.length(), 1.0, 0.001, "%s: Einheitsvektor" % surface)
		assert_true(spray.y > 0.1, "%s: nie in den Boden hinein" % surface)
	assert_true(ImpactProfile.for_surface(Surface.STONE).spray_direction(incoming).dot(incoming) < 0.0, "Steinsplitter fliegen zum Schützen zurück")
	assert_true(ImpactProfile.for_surface(Surface.FLESH).spray_direction(incoming).dot(incoming) > 0.0, "Blut tritt in Schussrichtung aus")
	var basis := ImpactEffects.spray_basis(Vector3(1, 1, 0))
	assert_almost(basis.y.dot(Vector3(1, 1, 0).normalized()), 1.0, 0.001, "y-Achse zeigt in Sprührichtung")
	assert_almost(basis.determinant(), 1.0, 0.001, "saubere Drehung ohne Spiegelung")
	assert_almost(ImpactEffects.spray_basis(Vector3.RIGHT).determinant(), 1.0, 0.001, "auch entlang der x-Achse")


# --- Geländemasken ---------------------------------------------------------------

## 3 × 3 Rasterpunkte auf 2 × 2 m.
func _masked(channels: int) -> TerrainData:
	var data := TerrainData.new()
	data.size = 2.0
	data.resolution = 3
	data.heights = PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
	var masks := PackedByteArray()
	for point in 9:
		masks.append(255 if point == 0 else 0)   # Weg nur am ersten Punkt
		masks.append(255 if point == 4 else 0)   # Feld nur in der Mitte
		masks.append(128 if point == 8 else 0)   # halber Krater am letzten Punkt
		if channels == 4:
			masks.append(255 if point == 2 else 0)   # Grabenwand
	data.masks = masks
	return data


func test_terrain_data_mask_at() -> void:
	for channels: int in [3, 4]:
		var data := _masked(channels)
		assert_almost(data.mask_at(-1.0, -1.0).r, 1.0, 0.001, "%d Kanäle: Weg am ersten Punkt" % channels)
		assert_almost(data.mask_at(0.0, 0.0).g, 1.0, 0.001, "%d Kanäle: Feld in der Mitte" % channels)
		assert_almost(data.mask_at(0.0, 0.0).r, 0.0, 0.001, "%d Kanäle: dort kein Weg" % channels)
		assert_almost(data.mask_at(1.0, 1.0).b, 128.0 / 255.0, 0.001, "%d Kanäle: halber Krater" % channels)
		assert_almost(data.mask_at(0.3, 0.4).g, 1.0, 0.001, "%d Kanäle: nächster Rasterpunkt zählt" % channels)
		assert_almost(data.mask_at(50.0, 50.0).b, 128.0 / 255.0, 0.001, "%d Kanäle: außerhalb zählt der Rand" % channels)
	assert_almost(_masked(4).mask_at(1.0, -1.0).a, 1.0, 0.001, "vierter Kanal: Grabenwand")
	assert_almost(_masked(3).mask_at(1.0, -1.0).a, 0.0, 0.001, "ohne vierten Kanal: keine Grabenwand")
	var plain := TerrainData.new()
	assert_eq(plain.mask_at(0.0, 0.0), Color(0, 0, 0, 0), "ohne Masken: alles 0")
