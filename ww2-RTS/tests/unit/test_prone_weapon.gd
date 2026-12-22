extends "res://tests/framework/test_case.gd"
## Liegende Soldaten: Die Waffe bleibt über dem Boden sichtbar, in Ruhe, im
## Anschlag, beim Feuern, beim Robben und beim Nachladen. Der Boden liegt bei
## y = 0 des Modells (ebenes Gelände). Regression: Früher steckte die Waffe im
## Liegen komplett 10 bis 30 cm tief im Boden, Mündung eingeschlossen.

const WEAPON_IDS: Array[StringName] = [&"kar98k", &"kar98k_scope", &"g43", &"mosin", &"mosin_scope",
	&"mp40", &"ppsh41", &"pps43", &"stg44", &"fg42", &"mg34", &"mg42", &"dp28", &"ptrd41", &"panzerfaust"]
## Lange Gewehre und MGs ohne Magazin oder Zweibein nach unten: ganz über dem Boden.
const FLAT_WEAPONS: Array[StringName] = [&"kar98k", &"g43", &"mosin", &"mg34", &"mg42", &"fg42", &"panzerfaust"]
const FRAME: float = 1.0 / 60.0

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
	model.build(faction, weapon, 3)
	return model


## Liegt den Soldaten hin und lässt die Haltung einschwingen.
func _lie_down(model: SoldierModel, aiming: bool, speed := 0.0) -> void:
	model.set_aiming(aiming)
	for i in 180:
		model.update_pose(Stance.Id.PRONE, speed, FRAME)


## Tiefster Punkt der Waffe (alle Eckpunkte ihres Meshes) im Raum des Modells.
func _weapon_lowest(model: SoldierModel) -> float:
	var holder: Node3D = model.get(&"_weapon_holder")
	var to_model := model.global_transform.affine_inverse()
	var lowest := INF
	for child in holder.get_children():
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf := to_model * mi.global_transform
		for s in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				lowest = minf(lowest, (xf * v).y)
	return lowest


func _muzzle_height(model: SoldierModel) -> float:
	return model.to_local(model.get_muzzle_position()).y


func _grip_height(model: SoldierModel) -> float:
	var holder: Node3D = model.get(&"_weapon_holder")
	return model.to_local(holder.global_position).y


func test_prone_muzzle_and_grip_above_ground_for_all_weapons() -> void:
	for faction: int in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		for weapon in WEAPON_IDS:
			for aiming: bool in [false, true]:
				var model := _model(faction, weapon)
				_lie_down(model, aiming)
				var label := "%s, Partei %d, %s" % [weapon, faction, "Anschlag" if aiming else "Ruhe"]
				assert_true(_muzzle_height(model) > 0.0, "Mündung über dem Boden (%s): %.3f" % [label, _muzzle_height(model)])
				assert_true(_grip_height(model) > 0.08, "Griff über dem Boden (%s): %.3f" % [label, _grip_height(model)])


func test_prone_aim_muzzle_at_shoulder_height() -> void:
	for weapon in WEAPON_IDS:
		var model := _model(Faction.Id.GERMAN, weapon)
		_lie_down(model, true)
		assert_between(_muzzle_height(model), 0.08, 0.35, "Mündung im Anschlag etwa auf Schulterhöhe (%s)" % weapon)


func test_prone_flat_weapons_stay_entirely_above_ground() -> void:
	for weapon in FLAT_WEAPONS:
		for aiming: bool in [false, true]:
			var model := _model(Faction.Id.SOVIET, weapon)
			_lie_down(model, aiming)
			assert_true(_weapon_lowest(model) > -0.03,
					"%s ganz sichtbar (%s): tiefster Punkt %.3f" % [weapon, "Anschlag" if aiming else "Ruhe", _weapon_lowest(model)])


func test_prone_weapons_never_sink_deep() -> void:
	# Magazine und Zweibeine dürfen den Boden berühren, aber nicht tief einsinken.
	for weapon in WEAPON_IDS:
		var model := _model(Faction.Id.GERMAN, weapon)
		_lie_down(model, true)
		assert_true(_weapon_lowest(model) > -0.25, "%s sinkt nicht tief ein: %.3f" % [weapon, _weapon_lowest(model)])


func test_prone_firing_keeps_weapon_above_ground() -> void:
	var model := _model(Faction.Id.GERMAN, &"kar98k")
	_lie_down(model, true)
	var lowest_muzzle := INF
	var lowest_weapon := INF
	for i in 120:
		if i % 15 == 0:
			model.play_fire()
		model.update_pose(Stance.Id.PRONE, 0.0, FRAME)
		lowest_muzzle = minf(lowest_muzzle, _muzzle_height(model))
		lowest_weapon = minf(lowest_weapon, _weapon_lowest(model))
	assert_true(lowest_muzzle > 0.08, "Mündung bleibt beim Feuern über dem Boden: %.3f" % lowest_muzzle)
	assert_true(lowest_weapon > -0.03, "Gewehr bleibt beim Feuern sichtbar: %.3f" % lowest_weapon)


func test_prone_crawl_and_reload_keep_muzzle_above_ground() -> void:
	var model := _model(Faction.Id.SOVIET, &"mosin")
	_lie_down(model, false, 0.8)
	var lowest := INF
	for i in 120:
		model.update_pose(Stance.Id.PRONE, 0.8, FRAME)
		lowest = minf(lowest, _muzzle_height(model))
	assert_true(lowest > 0.0, "Mündung beim Robben über dem Boden: %.3f" % lowest)
	model.play_reload()
	lowest = INF
	for i in 150:
		model.update_pose(Stance.Id.PRONE, 0.0, FRAME)
		lowest = minf(lowest, _muzzle_height(model))
	assert_true(lowest > 0.0, "Mündung beim Nachladen über dem Boden: %.3f" % lowest)
