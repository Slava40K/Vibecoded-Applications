extends "res://tests/framework/test_case.gd"
## Soldaten- und Waffenmodelle (SoldierMeshes, MeshKit) nach der Überarbeitung vom 21.12.2026:
## mehr Polygone und Details in der Nahansicht, drei Detailstufen (LOD) und ein Draw-Call je
## Körperteil, damit Szenen mit vielen Soldaten flüssig bleiben.
## Spezifikation: HANDOFF.md (Soldatenmodell), Kopfkommentar von soldier_meshes.gd.

## Dreiecke und Flächen eines Soldaten mit Kar98k vor der Überarbeitung (gemessen am 21.12.2026).
const OLD_SOLDIER_TRIANGLES: int = 9852
const OLD_SOLDIER_SURFACES: int = 37
const PARTS: Array[StringName] = [&"hips", &"torso", &"head", &"thigh", &"shin", &"upper_arm", &"forearm_l", &"forearm_r"]
const MAIN_WEAPONS: Array[StringName] = [&"kar98k", &"mp40", &"mg34", &"mosin", &"ppsh41", &"dp28"]
const ALL_WEAPONS: Array[StringName] = [&"kar98k", &"mp40", &"mg34", &"mosin", &"ppsh41", &"dp28", &"mg42", &"stg44",
	&"g43", &"fg42", &"pps43", &"panzerfaust", &"ptrd41", &"kar98k_scope", &"mosin_scope"]

var _nodes: Array[Node] = []


func after_each() -> void:
	for node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _model(faction: int, weapon: StringName) -> SoldierModel:
	var model := SoldierModel.new()
	add_child(model)
	_nodes.append(model)
	model.build(faction, weapon, 5)
	return model


func _meshes(model: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.visible and mi.mesh:
			out.append(mi)
	return out


func _soldier_triangles(model: Node, lod: int) -> int:
	var n := 0
	for mi in _meshes(model):
		n += SoldierMeshes.triangle_count(mi.mesh, lod)
	return n


func _part(faction: int, name: StringName) -> ArrayMesh:
	return SoldierMeshes.part(faction, name, SoldierModel.UNIFORMS[faction])


# --- Detailstufen und Draw-Calls ---------------------------------------------------------

func test_every_part_is_one_surface_with_two_coarser_lods() -> void:
	for faction: int in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		for name in PARTS:
			var mesh := _part(faction, name)
			assert_eq(mesh.get_surface_count(), 1, "eine Fläche (ein Draw-Call): %d %s" % [faction, name])
			assert_eq(SoldierMeshes.lod_count(mesh), 2, "zwei gröbere Stufen: %d %s" % [faction, name])
			var t0 := SoldierMeshes.triangle_count(mesh, 0)
			var t1 := SoldierMeshes.triangle_count(mesh, 1)
			var t2 := SoldierMeshes.triangle_count(mesh, 2)
			assert_true(t0 > t1 and t1 > t2 and t2 > 0, "Stufen werden gröber: %d %s %d > %d > %d" % [faction, name, t0, t1, t2])


func test_every_weapon_is_one_surface_with_lods() -> void:
	for id in ALL_WEAPONS:
		var mesh := SoldierMeshes.weapon(id, SoldierModel.weapon_length(id))
		assert_eq(mesh.get_surface_count(), 1, "eine Fläche: %s" % id)
		assert_eq(SoldierMeshes.lod_count(mesh), 2, "zwei gröbere Stufen: %s" % id)
		assert_true(SoldierMeshes.triangle_count(mesh, 2) < SoldierMeshes.triangle_count(mesh, 0), "grobe Stufe leichter: %s" % id)


func test_grenades_and_stump_have_lods() -> void:
	for kind in 2:
		var mesh := SoldierMeshes.grenade(kind)
		assert_eq(mesh.get_surface_count(), 1, "Granate %d: eine Fläche" % kind)
		assert_true(SoldierMeshes.triangle_count(mesh) > 100, "Granate %d gebaut" % kind)
	assert_eq(SoldierMeshes.lod_count(SoldierMeshes.part(0, &"stump", {})), 2, "Wundfläche mit Stufen")


func test_soldier_needs_far_fewer_draw_calls_than_before() -> void:
	for faction: int in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		var model := _model(faction, &"kar98k" if faction == Faction.Id.GERMAN else &"mosin")
		var surfaces := 0
		for mi in _meshes(model):
			surfaces += mi.mesh.get_surface_count()
		assert_eq(surfaces, 12, "12 Teile mit je einer Fläche (Partei %d)" % faction)
		assert_true(surfaces * 3 <= OLD_SOLDIER_SURFACES, "höchstens ein Drittel der %d Draw-Calls von vorher" % OLD_SOLDIER_SURFACES)


func test_close_up_has_much_more_polygons_than_before() -> void:
	for faction: int in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		var model := _model(faction, &"kar98k" if faction == Faction.Id.GERMAN else &"mosin")
		var near := _soldier_triangles(model, 0)
		assert_true(near >= OLD_SOLDIER_TRIANGLES * 2, "Nahansicht mindestens doppelt so fein: %d (vorher %d)" % [near, OLD_SOLDIER_TRIANGLES])


func test_distant_soldier_is_cheaper_than_before() -> void:
	# Aus RTS-Entfernung zeichnet Godot die gröbste Stufe: sie darf nicht teurer sein als das alte Modell.
	for faction: int in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		for weapon in MAIN_WEAPONS:
			var model := _model(faction, weapon)
			var far := _soldier_triangles(model, 2)
			assert_true(far < OLD_SOLDIER_TRIANGLES, "grobe Stufe %d < %d Dreiecke (Partei %d, %s)" % [far, OLD_SOLDIER_TRIANGLES, faction, weapon])


func test_head_and_hands_are_finely_rounded() -> void:
	for faction: int in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		assert_true(SoldierMeshes.triangle_count(_part(faction, &"head")) >= 5000, "Kopf mit Gesicht und Helm fein (Partei %d)" % faction)
		for hand: StringName in [&"forearm_l", &"forearm_r"]:
			assert_true(SoldierMeshes.triangle_count(_part(faction, hand)) >= 1500, "Hand mit Fingern fein: %s" % hand)


func test_main_weapons_are_detailed() -> void:
	for id in MAIN_WEAPONS:
		var t := SoldierMeshes.triangle_count(SoldierMeshes.weapon(id, SoldierModel.weapon_length(id)))
		assert_true(t >= 2000, "%s mit Visier, Ringen, Abzug usw.: %d Dreiecke" % [id, t])


# --- Form und Lage ------------------------------------------------------------------------

## Dreiecke mit Vorderseite nach außen: Godot zeichnet nur Vorderseiten, verkehrt herum
## gewickelte Flächen wären von außen unsichtbar oder falsch beleuchtet.
func test_part_normals_point_outward() -> void:
	for faction: int in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		for name: StringName in [&"head", &"torso", &"thigh", &"upper_arm", &"forearm_l", &"forearm_r", &"shin"]:
			var arrays := _part(faction, name).surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			# Divergenzsatz: zeigen die Flächen nach außen, ist das eingeschlossene
			# Volumen positiv (Vorderseite im Uhrzeigersinn, wie Godot es erwartet).
			var volume := 0.0
			var wound := 0
			for t in range(0, indices.size(), 3):
				var a := vertices[indices[t]]
				var b := vertices[indices[t + 1]]
				var c := vertices[indices[t + 2]]
				var face := (c - a).cross(b - a)
				if face.length_squared() < 1e-14:
					continue
				volume += face.dot(a) / 6.0
				if face.dot(normals[indices[t]] + normals[indices[t + 1]] + normals[indices[t + 2]]) > 0.0:
					wound += 1
			var total := indices.size() / 3
			var box := _part(faction, name).get_aabb()
			var box_volume := box.size.x * box.size.y * box.size.z
			assert_true(volume > box_volume * 0.1, "%d %s: Flächen zeigen nach außen (Volumen %.5f, Box %.5f)" % [faction, name, volume, box_volume])
			assert_true(wound > total * 0.95, "%d %s: Normalen passen zur Wicklung (%d von %d)" % [faction, name, wound, total])


func test_parts_fit_the_skeleton() -> void:
	for faction: int in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		var head := _part(faction, &"head").get_aabb()
		assert_between(head.end.y, 0.2, 0.3, "Helm oben über dem Kopfgelenk (Partei %d)" % faction)
		assert_between(head.position.y, -0.08, 0.0, "Kinn und Kinnriemen am Hals (Partei %d)" % faction)
		var shin := _part(faction, &"shin").get_aabb()
		assert_almost(shin.position.y, -0.46, 0.01, "Sohle bei y −0.46 (Partei %d)" % faction)
		assert_true(shin.position.z < -0.2, "Fußspitze zeigt nach vorne (−Z)")
		for hand: StringName in [&"forearm_l", &"forearm_r"]:
			var box := _part(faction, hand).get_aabb()
			# Die Faust umschließt das IK-Ziel am Ende des Unterarms (y −0.28).
			assert_between(box.position.y, -0.36, -0.3, "Faust reicht über das Ende des Unterarms: %s" % hand)
			assert_true(box.has_point(Vector3(0.0, -SoldierModel.FOREARM, 0.0)), "Griffpunkt liegt in der Faust: %s" % hand)


func test_left_and_right_hands_are_mirrored_meshes() -> void:
	var model := _model(Faction.Id.GERMAN, &"kar98k")
	var forearms: Array = model.get(&"_forearms")
	var left := (forearms[0] as Node3D).get_child(0) as MeshInstance3D
	var right := (forearms[1] as Node3D).get_child(0) as MeshInstance3D
	assert_ne(left.mesh, right.mesh, "linke und rechte Hand sind eigene Meshes")
	# Seit der Uniform-Variation (22.12.2026) trägt jeder Soldat seine eigene Ausprägung
	var u := model.get_uniform()
	assert_eq(right.mesh, SoldierMeshes.part(Faction.Id.GERMAN, &"forearm_r", u), "rechte Hand aus forearm_r")
	assert_eq(SoldierMeshes.part(Faction.Id.GERMAN, &"forearm", u).get_aabb(), right.mesh.get_aabb(),
			"forearm ohne Seite baut wie bisher eine (rechte) Hand")


func test_weapon_mesh_reaches_the_muzzle() -> void:
	for id in ALL_WEAPONS:
		var length := SoldierModel.weapon_length(id)
		var box := SoldierMeshes.weapon(id, length).get_aabb()
		var muzzle_z := 0.25 - length
		assert_between(box.position.z, muzzle_z - 0.03, muzzle_z + 0.03, "%s: Mündung am vorderen Ende (z %.2f)" % [id, muzzle_z])
		assert_between(box.end.z, 0.2, 0.3, "%s: Kolbenende hinter dem Halter" % id)


# --- Material und Baukasten ---------------------------------------------------------------

func test_soldier_uses_the_shared_vertex_colour_material() -> void:
	var material := SoldierMeshes.vertex_material()
	assert_eq(material.get_shader_parameter(&"vertex_albedo"), true, "Farbe aus der Vertex-Farbe")
	var names: Array[StringName] = []
	for u in material.shader.get_shader_uniform_list():
		names.append(StringName(u["name"]))
	assert_has(names, &"vertex_albedo", "grime.gdshader kennt vertex_albedo")
	var model := _model(Faction.Id.SOVIET, &"ppsh41")
	for mi in _meshes(model):
		assert_eq(mi.mesh.surface_get_material(0), material, "gemeinsames Material: %s" % mi.get_parent().name)


func test_vertex_colours_carry_colour_and_tone() -> void:
	var k := MeshKit.new()
	k.vertex_albedo = true
	k.tube(Color(0.4, 0.2, 0.1), [[0.0, 0.1, 0.1, 0.0, 0.5], [1.0, 0.1, 0.1, 0.0, 1.0]], Transform3D.IDENTITY, 8, 2.0, false, false)
	k.tube(Color(0.1, 0.3, 0.5), [[0.0, 0.1, 0.1, 0.0, 0.8], [1.0, 0.1, 0.1, 0.0, 0.8]], Transform3D(Basis.IDENTITY, Vector3(1, 0, 0)), 8, 2.0, false, false)
	var arrays := k.commit_single_arrays()
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	assert_eq(colors.size(), 32, "beide Röhren in einer Fläche")
	assert_almost(colors[0].r, 0.4, 0.002, "Farbe im RGB-Kanal")
	assert_almost(colors[0].a, 0.5, 0.002, "Helligkeit im Alpha-Kanal")
	assert_almost(colors[31].b, 0.5, 0.002, "zweite Farbe in derselben Fläche")


func test_meshkit_default_mode_keeps_one_surface_per_colour() -> void:
	# Gräben und Fahnenmast nutzen MeshKit weiter mit einer Fläche je Farbe.
	var k := MeshKit.new()
	k.rbox(Color.RED, Vector3.ZERO, Vector3.ONE)
	k.rbox(Color.BLUE, Vector3(2, 0, 0), Vector3.ONE)
	k.rbox(Color.RED, Vector3(4, 0, 0), Vector3.ONE)
	var mesh := k.commit(SoldierMeshes.material_for)
	assert_eq(mesh.get_surface_count(), 2, "zwei Farben = zwei Flächen")
	var tone: Color = (mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] as PackedColorArray)[0]
	assert_almost(tone.r, tone.g, 0.0001, "Helligkeit als Grauwert wie bisher")


func test_meshkit_segment_scaling() -> void:
	var k := MeshKit.new()
	assert_eq(k.seg(13), 13, "Qualität 1: Bauplan unverändert")
	k.quality = 0.3
	assert_eq(k.seg(40), 12, "Qualität 0.3: 40 → 12")
	assert_eq(k.seg(10, 8), 8, "nie unter dem Minimum")
	assert_eq(k.seg(6, 8), 6, "und nie über dem Bauplan")


func test_lod_mesh_keeps_all_levels_in_one_vertex_buffer() -> void:
	var builder := func(k: MeshKit) -> void:
		k.ellipsoid(Color.WHITE, Vector3.ZERO, Vector3.ONE, Transform3D.IDENTITY, 32, 16)
		if k.fine:
			k.rbox(Color.GRAY, Vector3(0, 1, 0), Vector3(0.2, 0.2, 0.2))
	var mesh := MeshKit.build_lod_mesh(builder, [[1.0, true, 0.0], [0.5, true, 0.01], [0.25, false, 0.03]], SoldierMeshes.vertex_material())
	assert_eq(mesh.get_surface_count(), 1, "eine Fläche")
	assert_eq(SoldierMeshes.lod_count(mesh), 2, "zwei LODs")
	var lods: Array = RenderingServer.mesh_get_surface(mesh.get_rid(), 0)["lods"]
	assert_true(float(lods[0]["edge_length"]) < float(lods[1]["edge_length"]), "Fehler der Stufen steigt")
	assert_true(SoldierMeshes.triangle_count(mesh, 1) < SoldierMeshes.triangle_count(mesh, 0), "LOD 1 gröber")
	assert_true(SoldierMeshes.triangle_count(mesh, 2) < SoldierMeshes.triangle_count(mesh, 1), "LOD 2 noch gröber")


func test_meshes_are_built_once_and_shared() -> void:
	var a := _model(Faction.Id.GERMAN, &"mg34")
	var b := _model(Faction.Id.GERMAN, &"mg34")
	var ma := _meshes(a)
	var mb := _meshes(b)
	assert_eq(ma.size(), mb.size(), "gleich viele Teile")
	for i in ma.size():
		assert_eq(ma[i].mesh, mb[i].mesh, "Teil %d geteilt" % i)


func test_dismembered_parts_still_use_the_detailed_meshes() -> void:
	var world := Node3D.new()
	add_child(world)
	_nodes.append(world)
	var model := SoldierModel.new()
	world.add_child(model)
	model.build(Faction.Id.SOVIET, &"dp28", 5)
	model.update_pose(Stance.Id.STAND, 0.0, 0.1)
	var head_mesh := SoldierMeshes.part(Faction.Id.SOVIET, &"head", model.get_uniform())
	assert_true(model.dismember(&"head", Vector3.FORWARD), "Kopf abgerissen")
	var found := false
	for gib in SoldierModel._gibs:
		if is_instance_valid(gib):
			for mi in (gib as Node).find_children("*", "MeshInstance3D", true, false):
				if (mi as MeshInstance3D).mesh == head_mesh:
					found = true
			(gib as Node).queue_free()
	SoldierModel._gibs.clear()
	assert_true(found, "das abgerissene Teil zeigt den detaillierten Kopf")
