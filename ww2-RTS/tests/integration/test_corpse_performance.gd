extends "res://tests/framework/integration_case.gd"
## Leichen-Performance (22.12.2026): Gefallene werden nach [constant SoldierModel.CORPSE_BAKE_DELAY]
## zu einem Mesh zusammengefasst ([CorpseBaker]), höchstens [constant CorpseBaker.BAKES_PER_FRAME]
## je Bild; ihr Physikschritt endet, wenn sie [constant Soldier.CORPSE_REST_TIME] s ruhig liegen;
## abgerissene Teile werden nach [constant SoldierModel.GIB_REST_TIME] eingefroren und zählen nicht
## mehr zur Höchstzahl; Blutlachen unter Leichen bleiben liegen (zählen nicht zu
## [constant PixelFX.MAX_DECALS]).
## Spezifikation: Kopfkommentare von corpse_baker.gd, soldier_model.gd und soldier.gd.

## Zusätzlich erzeugte Knoten (Decals, abgerissene Teile), die nach dem Test weg müssen.
var _extra: Array[Node] = []


func after_each() -> void:
	for node in _extra:
		if is_instance_valid(node):
			node.queue_free()
	_extra.clear()
	PixelFX._decals.clear()
	SoldierModel._gibs.clear()
	await super()


func _visible_meshes(model: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.is_visible_in_tree() and mi.mesh and not mi.is_queued_for_deletion():
			out.append(mi)
	return out


func _corpse(model: Node) -> MeshInstance3D:
	for node in model.find_children("Corpse", "MeshInstance3D", true, false):
		return node as MeshInstance3D
	return null


## Weltweite Hülle aller sichtbaren Teile.
func _world_aabb(model: Node) -> AABB:
	var box := AABB()
	var first := true
	for mi in _visible_meshes(model):
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _soldier() -> Soldier:
	return lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 60))


# --- Zusammenfassen -------------------------------------------------------------------------

func test_living_soldier_keeps_his_moving_parts() -> void:
	var s := _soldier()
	await wait_seconds(SoldierModel.CORPSE_BAKE_DELAY + 0.5)
	assert_null(_corpse(s._model), "lebende Soldaten werden nicht zusammengefasst")
	assert_true(_visible_meshes(s._model).size() > 8, "viele bewegliche Teile")


func test_corpse_becomes_one_mesh_after_the_fall() -> void:
	var s := _soldier()
	var parts_alive := _visible_meshes(s._model).size()
	kill(s)
	await wait_seconds(SoldierModel.CORPSE_BAKE_DELAY - 0.5)
	assert_null(_corpse(s._model), "vor Ablauf der Wartezeit noch nicht zusammengefasst (Fallen)")
	var before := _world_aabb(s._model)
	await wait_seconds(1.0)
	var corpse := _corpse(s._model)
	assert_not_null(corpse, "Leiche zusammengefasst")
	if corpse == null:
		return
	var meshes := _visible_meshes(s._model)
	assert_true(meshes.size() <= 3, "höchstens drei Zeichenaufrufe statt %d (jetzt %d)" % [parts_alive, meshes.size()])
	assert_true(CorpseBaker.triangle_count(corpse) > 200, "Leiche hat ihre Form behalten (%d Dreiecke)" % CorpseBaker.triangle_count(corpse))
	assert_eq(corpse.cast_shadow, SoldierModel.CORPSE_SHADOW, "Schatten der Leiche wie festgelegt")
	assert_true(corpse.mesh.get_surface_count() == 1, "eine Fläche")
	var after := _world_aabb(s._model)
	assert_true(after.get_center().distance_to(before.get_center()) < 0.3,
			"Leiche liegt dort, wo der Körper lag (%s / %s)" % [before.get_center(), after.get_center()])
	assert_true(absf(after.size.length() - before.size.length()) < 0.4, "gleiche Größe wie der Körper")


func test_only_one_corpse_is_baked_per_frame() -> void:
	# Zähler auf ein neues Bild setzen
	await get_tree().process_frame
	assert_true(CorpseBaker.take_frame_slot(), "erste Leiche in diesem Bild")
	for i in CorpseBaker.BAKES_PER_FRAME - 1:
		assert_true(CorpseBaker.take_frame_slot(), "weitere bis zur Höchstzahl")
	assert_false(CorpseBaker.take_frame_slot(), "danach erst im nächsten Bild")
	await get_tree().process_frame
	assert_true(CorpseBaker.take_frame_slot(), "nächstes Bild: wieder frei")


func test_many_deaths_at_once_are_all_baked_over_several_frames() -> void:
	var squad := sandbox.spawn_squad("Granate", Faction.Id.SOVIET, Vector3(0, 0, 40), Vector3.BACK, 8)
	var soldiers := squad.alive_soldiers()
	for s in soldiers:
		kill(s)
	await wait_seconds(SoldierModel.CORPSE_BAKE_DELAY)
	var baked_right_away := 0
	for s in soldiers:
		if _corpse(s._model):
			baked_right_away += 1
	await wait_seconds(0.5)
	var baked := 0
	for s in soldiers:
		if _corpse(s._model):
			baked += 1
	assert_true(baked_right_away < soldiers.size(), "nicht alle im selben Bild (%d)" % baked_right_away)
	assert_eq(baked, soldiers.size(), "nach kurzer Zeit sind alle Leichen zusammengefasst")


func test_lost_limbs_stay_lost_in_the_corpse() -> void:
	var s := _soldier()
	kill(s)
	assert_true(s._model.dismember(&"arm_l", Vector3.LEFT), "Arm abgerissen")
	for gib in SoldierModel._gibs:
		_extra.append(gib)
	var arm: Node3D = s._model._upper_arms[0]
	await wait_seconds(SoldierModel.CORPSE_BAKE_DELAY + 0.5)
	assert_not_null(_corpse(s._model), "Leiche zusammengefasst")
	assert_true(not is_instance_valid(arm) or not arm.is_visible_in_tree(), "abgerissener Arm taucht in der Leiche nicht wieder auf")


func test_corpse_of_removed_soldier_does_not_error() -> void:
	var s := _soldier()
	kill(s)
	await wait_seconds(0.5)
	s.get_parent().remove_child(s)
	await wait_seconds(SoldierModel.CORPSE_BAKE_DELAY)
	assert_null(_corpse(s._model), "außerhalb des Baums wird nichts zusammengefasst")
	s.free()


# --- Physik ---------------------------------------------------------------------------------

func test_corpse_stops_physics_after_resting() -> void:
	var s := _soldier()
	var alive := lone_soldier(Faction.Id.GERMAN, Vector3(20, 0, 60))
	kill(s)
	assert_true(s.is_physics_processing(), "direkt nach dem Tod noch Physik (Fallen)")
	var stopped := await wait_until(func() -> bool: return not s.is_physics_processing(), Soldier.CORPSE_REST_TIME + 3.0)
	assert_true(stopped, "nach %.0f s Ruhe kein Physikschritt mehr" % Soldier.CORPSE_REST_TIME)
	var pos := s.global_position
	await wait_seconds(1.0)
	assert_true(s.global_position.distance_to(pos) < 0.01, "Leiche bewegt sich nicht mehr")
	assert_true(alive.is_physics_processing(), "lebende Soldaten rechnen weiter")


func test_falling_corpse_keeps_physics_until_it_lands() -> void:
	var s := _soldier()
	sandbox.place(s, Vector3(0, 30, 60))
	kill(s)
	await wait_seconds(Soldier.CORPSE_REST_TIME + 0.2)
	assert_true(s.is_physics_processing() or s.global_position.y < 0.5,
			"ein fallender Toter wird nicht mitten in der Luft angehalten (y = %.2f)" % s.global_position.y)
	await wait_until(func() -> bool: return not s.is_physics_processing(), 8.0)
	assert_true(s.global_position.y < 0.5, "liegt am Ende auf dem Boden (y = %.2f)" % s.global_position.y)


# --- Abgerissene Teile und Blutlachen ----------------------------------------------------------

func test_resting_gibs_are_frozen_and_leave_the_limit() -> void:
	var s := _soldier()
	kill(s)
	assert_true(s._model.dismember(&"head", Vector3.FORWARD), "Kopf abgerissen")
	assert_eq(SoldierModel._gibs.size(), 1, "fliegendes Teil zählt zur Höchstzahl")
	var gib := SoldierModel._gibs[0] as RigidBody3D
	_extra.append(gib)
	await wait_seconds(SoldierModel.GIB_REST_TIME + 0.3)
	assert_true(is_instance_valid(gib), "liegendes Teil bleibt liegen")
	if is_instance_valid(gib):
		assert_true(gib.freeze, "eingefroren")
		assert_true(gib.is_inside_tree(), "noch in der Welt")
	assert_eq(SoldierModel._gibs.size(), 0, "zählt nicht mehr zur Höchstzahl")


func test_flying_gibs_are_still_limited() -> void:
	var s := _soldier()
	kill(s)
	var first: Node = null
	# Mehr fliegende Teile als erlaubt: die ältesten verschwinden
	for i in SoldierModel.MAX_GIBS + 2:
		var gib := RigidBody3D.new()
		add_child(gib)
		_extra.append(gib)
		if first == null:
			first = gib
		SoldierModel._register_gib(gib)
	assert_eq(SoldierModel._gibs.size(), SoldierModel.MAX_GIBS, "höchstens MAX_GIBS fliegende Teile")
	assert_true(first.is_queued_for_deletion(), "das älteste verschwindet")


func test_blood_pool_under_corpse_is_persistent() -> void:
	var s := _soldier()
	kill(s)
	await wait_seconds(1.6)
	var pool: Decal = null
	for node in get_tree().current_scene.find_children("*", "Decal", true, false):
		var d := node as Decal
		if Vector2(d.global_position.x, d.global_position.z).distance_to(Vector2(s.global_position.x, s.global_position.z)) < 1.5:
			pool = d
	assert_not_null(pool, "Blutlache unter dem Toten")
	if pool == null:
		return
	_extra.append(pool)
	assert_false(PixelFX._decals.has(pool), "Blutlache zählt nicht zur Höchstzahl")
	for i in PixelFX.MAX_DECALS + 5:
		var d := PixelFX.decal(sandbox, Vector3(randf_range(-50, 50), 0, randf_range(-50, 50)), 0.5, &"blood")
		_extra.append(d)
	await wait_frames(1)
	assert_true(is_instance_valid(pool) and not pool.is_queued_for_deletion(), "Blutlache bleibt, auch wenn viele Flecken dazukommen")
	assert_eq(PixelFX._decals.size(), PixelFX.MAX_DECALS, "andere Flecken bleiben begrenzt")
