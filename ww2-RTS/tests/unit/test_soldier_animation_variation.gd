extends "res://tests/framework/test_case.gd"
## Soldatenmodell: Animationen eines Trupps laufen nicht synchron.
## Jeder Soldat würfelt beim Bauen eigene Eigenheiten (Schrittphase, Schritttakt,
## Atem, Gewicht verlagern, Haltung, Reaktionszeit). Spezifikation: Kopf von
## scripts/units/soldier_model.gd, build(faction, weapon, variation_seed).

const DT: float = 1.0 / 60.0
const SEEDS: Array[int] = [1, 2, 3, 4, 5, 6, 7, 8]

var _nodes: Array[Node] = []


func after_each() -> void:
	for node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _model(variation_seed: int, weapon: StringName = &"kar98k") -> SoldierModel:
	var model := SoldierModel.new()
	add_child(model)
	_nodes.append(model)
	model.build(Faction.Id.GERMAN, weapon, variation_seed)
	return model


## Ein Trupp aus Modellen, alle mit demselben Befehl (gleiche Haltung, gleiches Tempo).
func _squad() -> Array[SoldierModel]:
	var squad: Array[SoldierModel] = []
	for s in SEEDS:
		squad.append(_model(s))
	return squad


func _step(squad: Array[SoldierModel], stance: int, speed: float, frames: int) -> void:
	for i in frames:
		for model in squad:
			model.update_pose(stance, speed, DT)


func _left_thigh(model: SoldierModel) -> float:
	return (model.get(&"_thighs") as Array)[0].rotation.x


func _spread(values: Array[float]) -> float:
	var lo := INF
	var hi := -INF
	for v in values:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	return hi - lo


func test_walking_squad_is_not_in_lockstep() -> void:
	var squad := _squad()
	_step(squad, Stance.Id.STAND, 1.5, 90)
	var thighs: Array[float] = []
	for model in squad:
		thighs.append(_left_thigh(model))
	assert_true(_spread(thighs) > 0.4, "Beinstellungen im Trupp streuen beim Gehen: Spanne %.2f rad" % _spread(thighs))


func test_walking_squad_has_different_step_cadence() -> void:
	var squad := _squad()
	_step(squad, Stance.Id.STAND, 1.5, 1)
	var before: Array[float] = []
	for model in squad:
		before.append(model.get(&"_walk_phase"))
	_step(squad, Stance.Id.STAND, 1.5, 120)
	var advance: Array[float] = []
	for i in squad.size():
		advance.append(float(squad[i].get(&"_walk_phase")) - before[i])
	var mean := 0.0
	for a in advance:
		mean += a / advance.size()
	assert_true(_spread(advance) > mean * 0.05,
			"Schritttakt unterscheidet sich bei gleichem Tempo: Spanne %.2f bei Mittel %.2f" % [_spread(advance), mean])
	for a in advance:
		assert_between(a / mean, 0.85, 1.15, "Takt bleibt nah am Tempo (keine Ausreißer)")


func test_idle_squad_breathes_out_of_sync() -> void:
	var squad := _squad()
	_step(squad, Stance.Id.STAND, 0.0, 120)
	var torso_x: Array[float] = []
	var hips_x: Array[float] = []
	for model in squad:
		torso_x.append((model.get(&"_torso") as Node3D).rotation.x)
		hips_x.append((model.get(&"_hips") as Node3D).position.x)
	assert_true(_spread(torso_x) > 0.01, "Oberkörper atmen/neigen sich nicht im Gleichtakt: Spanne %.3f" % _spread(torso_x))
	assert_true(_spread(hips_x) > 0.005, "Gewicht wird nicht gleichzeitig verlagert: Spanne %.3f" % _spread(hips_x))


func test_idle_squad_does_not_look_around_together() -> void:
	var squad := _squad()
	var first_look: Array[float] = []
	for model in squad:
		first_look.append(model.get(&"_next_look"))
	assert_true(_spread(first_look) > 1.0, "Erstes Umsehen zu verschiedenen Zeiten: Spanne %.2f s" % _spread(first_look))


func test_same_seed_gives_same_animation() -> void:
	var a := _model(42)
	var b := _model(42)
	var c := _model(43)
	for i in 100:
		a.update_pose(Stance.Id.STAND, 1.5, DT)
		b.update_pose(Stance.Id.STAND, 1.5, DT)
		c.update_pose(Stance.Id.STAND, 1.5, DT)
	assert_almost(_left_thigh(a), _left_thigh(b), 0.00001, "gleicher Seed: gleiche Pose")
	assert_ne(snappedf(_left_thigh(a), 0.0001), snappedf(_left_thigh(c), 0.0001), "anderer Seed: andere Pose")


func test_random_build_still_varies() -> void:
	var phases: Array[float] = []
	for i in 6:
		var model := SoldierModel.new()
		add_child(model)
		_nodes.append(model)
		model.build(Faction.Id.SOVIET, &"mosin")
		phases.append(model.get(&"_walk_phase"))
	assert_true(_spread(phases) > 0.1, "ohne Seed zufällige Schrittphasen")


func test_first_stance_is_shown_immediately() -> void:
	var model := _model(3)
	assert_eq(model.get_shown_stance(), -1, "vor dem ersten Bild keine Haltung")
	model.update_pose(Stance.Id.PRONE, 0.0, DT)
	assert_eq(model.get_shown_stance(), Stance.Id.PRONE, "erste Haltung gilt sofort (Spawn im Liegen)")


func test_stance_change_arrives_with_individual_delay() -> void:
	var squad := _squad()
	_step(squad, Stance.Id.STAND, 0.0, 30)
	var switch_frame: Array[float] = []
	for model in squad:
		switch_frame.append(-1.0)
	for frame in 40:
		for i in squad.size():
			squad[i].update_pose(Stance.Id.PRONE, 0.0, DT)
			if switch_frame[i] < 0.0 and squad[i].get_shown_stance() == Stance.Id.PRONE:
				switch_frame[i] = frame
	for i in squad.size():
		assert_true(switch_frame[i] >= 1.0, "Soldat %d wirft sich nicht im selben Bild hin" % i)
		assert_true(switch_frame[i] <= SoldierModel.STANCE_DELAY_RANGE.y * 60.0 + 1.0,
				"Soldat %d liegt spätestens nach %.2f s (Bild %d)" % [i, SoldierModel.STANCE_DELAY_RANGE.y, switch_frame[i]])
	assert_true(_spread(switch_frame) >= 3.0, "Trupp fällt nicht gleichzeitig zu Boden: Spanne %d Bilder" % _spread(switch_frame))


func test_stance_flicker_keeps_last_wish() -> void:
	var model := _model(5)
	model.update_pose(Stance.Id.STAND, 0.0, DT)
	model.update_pose(Stance.Id.CROUCH, 0.0, DT)
	model.update_pose(Stance.Id.STAND, 0.0, DT)
	for i in 30:
		model.update_pose(Stance.Id.STAND, 0.0, DT)
	assert_eq(model.get_shown_stance(), Stance.Id.STAND, "kurzes Flackern: bleibt stehen")
	for i in 30:
		model.update_pose(Stance.Id.CROUCH, 0.0, DT)
	assert_eq(model.get_shown_stance(), Stance.Id.CROUCH, "dauerhafter Wechsel kommt an")


func test_aiming_squad_shoulders_weapons_alike() -> void:
	var squad := _squad()
	for model in squad:
		model.set_aiming(true)
	_step(squad, Stance.Id.STAND, 0.0, 120)
	var ref := squad[0].to_local(squad[0].get_muzzle_position())
	for model in squad:
		var local := model.to_local(model.get_muzzle_position())
		assert_finite(local, "Mündung endlich")
		assert_true(local.distance_to(ref) < 0.12,
				"im Anschlag ähnliche Mündungsposition (Abstand %.3f m)" % local.distance_to(ref))


func test_variation_keeps_muzzle_valid_in_all_stances() -> void:
	for s in SEEDS:
		var model := _model(s, &"mg34")
		var heights: Array[float] = []
		for stance: int in [Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
			for i in 120:
				model.update_pose(stance, 0.0, DT)
			var local := model.to_local(model.get_muzzle_position())
			assert_finite(local, "Seed %d: Mündung endlich in Haltung %d" % [s, stance])
			assert_true(local.z < 0.0, "Seed %d: Mündung vorn in Haltung %d" % [s, stance])
			heights.append(local.y)
		assert_true(heights[0] > heights[1] and heights[1] > heights[2],
				"Seed %d: Mündung stehend > hockend > liegend (%.2f, %.2f, %.2f)" % [s, heights[0], heights[1], heights[2]])
