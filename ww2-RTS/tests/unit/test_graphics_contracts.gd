extends "res://tests/framework/test_case.gd"
## Block G: Grafik-Verträge ohne Karte (TerrainData, SoldierModel).
## Spezifikation: HANDOFF.md, Verträge „Gelände" und „Soldatenmodell".

const CONTRACT_METHODS: Array[StringName] = [&"build", &"update_pose", &"set_running", &"set_aiming",
	&"play_reload", &"play_fire", &"play_hit", &"play_death", &"get_muzzle_position"]
const WEAPON_IDS: Array[StringName] = [&"kar98k", &"mp40", &"mg34", &"mosin", &"ppsh41", &"dp28"]

var _nodes: Array[Node] = []


func after_each() -> void:
	for node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


## 3 × 3 Rasterpunkte auf 2 × 2 m: Höhe = Spalte + 10 × Zeile.
func _data() -> TerrainData:
	var data := TerrainData.new()
	data.size = 2.0
	data.resolution = 3
	data.heights = PackedFloat32Array([0, 1, 2, 10, 11, 12, 20, 21, 22])
	return data


func _model(faction: int, weapon: StringName) -> SoldierModel:
	var model := SoldierModel.new()
	add_child(model)
	_nodes.append(model)
	model.build(faction, weapon)
	return model


# --- TerrainData ---------------------------------------------------------------

func test_terrain_data_step() -> void:
	assert_almost(_data().get_step(), 1.0, 0.0001, "Rasterweite = Größe / (Auflösung − 1)")
	var real := TerrainData.new()
	assert_almost(real.get_step(), 1.0, 0.0001, "Standard: 400 m bei 401 Punkten = 1-m-Raster")


func test_terrain_data_exact_grid_points() -> void:
	var d := _data()
	assert_almost(d.height_at(-1.0, -1.0), 0.0, 0.001, "Ecke links oben")
	assert_almost(d.height_at(0.0, -1.0), 1.0, 0.001, "ganzzahliger Punkt in x")
	assert_almost(d.height_at(0.0, 0.0), 11.0, 0.001, "Mitte")
	assert_almost(d.height_at(-1.0, 0.0), 10.0, 0.001, "ganzzahliger Punkt in z")
	assert_almost(d.height_at(1.0, 1.0), 22.0, 0.02, "letzter Rasterpunkt (Kartenrand)")
	assert_almost(d.height_at(1.0, -1.0), 2.0, 0.02, "rechter Rand")


func test_terrain_data_interpolates_bilinear() -> void:
	var d := _data()
	assert_almost(d.height_at(-0.5, -1.0), 0.5, 0.001, "halb zwischen zwei Punkten in x")
	assert_almost(d.height_at(-1.0, -0.5), 5.0, 0.001, "halb zwischen zwei Punkten in z")
	assert_almost(d.height_at(-0.5, -0.5), 5.5, 0.001, "Zellenmitte")
	assert_almost(d.height_at(0.25, 0.75), 1.25 + 17.5, 0.001, "beliebiger Punkt")


func test_terrain_data_outside_is_clamped_to_edge() -> void:
	var d := _data()
	assert_almost(d.height_at(-50.0, -50.0), 0.0, 0.001, "weit außerhalb: Randhöhe der Ecke")
	assert_almost(d.height_at(50.0, 50.0), 22.0, 0.02, "gegenüberliegende Ecke")
	assert_almost(d.height_at(0.0, -50.0), 1.0, 0.001, "außerhalb in z: Rand")
	assert_almost(d.height_at(50.0, 0.0), 12.0, 0.02, "außerhalb in x: Rand")
	assert_true(is_finite(d.height_at(INF, 0.0)), "auch bei unendlich endlich")


func test_terrain_data_without_heights_is_flat() -> void:
	var d := TerrainData.new()
	assert_almost(d.height_at(3.0, 4.0), 0.0, 0.0001, "ohne Höhendaten: 0")
	d.heights = PackedFloat32Array([1, 2, 3])
	assert_almost(d.height_at(3.0, 4.0), 0.0, 0.0001, "falsche Datenlänge: 0 statt Fehler")


func test_terrain_data_is_continuous_across_cells() -> void:
	var d := _data()
	assert_almost(d.height_at(-0.0001, -0.3), d.height_at(0.0001, -0.3), 0.01, "kein Sprung an der Zellgrenze in x")
	assert_almost(d.height_at(0.3, -0.0001), d.height_at(0.3, 0.0001), 0.01, "kein Sprung an der Zellgrenze in z")


# --- SoldierModel ----------------------------------------------------------------

func test_model_has_all_contract_methods() -> void:
	var model := _model(Faction.Id.GERMAN, &"kar98k")
	for method in CONTRACT_METHODS:
		assert_true(model.has_method(method), "Vertragsmethode vorhanden: %s" % method)


func test_model_builds_for_both_factions_and_all_weapons() -> void:
	for faction: int in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		for weapon in WEAPON_IDS:
			var model := _model(faction, weapon)
			assert_true(model.get_child_count() > 0, "Modell gebaut: Partei %d, %s" % [faction, weapon])
	for weapon in WEAPON_IDS:
		assert_true(Weapons.has_weapon(weapon), "Waffe im Katalog: %s" % weapon)


func test_model_muzzle_is_finite_and_in_front() -> void:
	for faction: int in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		for weapon in WEAPON_IDS:
			var model := _model(faction, weapon)
			model.update_pose(Stance.Id.STAND, 0.0, 0.1)
			var muzzle: Vector3 = model.get_muzzle_position()
			assert_finite(muzzle, "Mündung endlich (%s)" % weapon)
			var local := model.to_local(muzzle)
			assert_true(local.z < 0.0, "Mündung vor dem Modell (−Z) bei %s: z = %.2f" % [weapon, local.z])
			assert_between(local.y, 0.0, 2.0, "Mündung auf Körperhöhe (%s)" % weapon)


func test_model_muzzle_in_front_in_all_stances() -> void:
	var model := _model(Faction.Id.SOVIET, &"dp28")
	for stance: int in [Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
		for i in 60:
			model.update_pose(stance, 0.0, 1.0 / 60.0)
		var local := model.to_local(model.get_muzzle_position())
		assert_finite(local, "Mündung endlich in Haltung %d" % stance)
		assert_true(local.z < 0.0, "Mündung vorn in Haltung %d" % stance)


func test_model_muzzle_lowers_with_stance() -> void:
	var model := _model(Faction.Id.GERMAN, &"kar98k")
	var heights: Array[float] = []
	for stance: int in [Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
		for i in 120:
			model.update_pose(stance, 0.0, 1.0 / 60.0)
		heights.append(model.to_local(model.get_muzzle_position()).y)
	assert_true(heights[0] > heights[1] and heights[1] > heights[2],
			"Mündung: stehend %.2f > hockend %.2f > liegend %.2f" % heights)


func test_model_update_pose_all_stances_and_speeds() -> void:
	var model := _model(Faction.Id.GERMAN, &"mp40")
	for stance: int in [Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
		for speed: float in [0.0, 0.5, 3.0, 4.5]:
			for i in 10:
				model.update_pose(stance, speed, 1.0 / 60.0)
	model.update_pose(Stance.Id.STAND, 3.0, 0.0)
	model.update_pose(Stance.Id.STAND, 3.0, 1.0)
	assert_finite(model.get_muzzle_position(), "nach allen Haltungen und Tempi gültig")


func test_model_hooks_run_without_error() -> void:
	var model := _model(Faction.Id.SOVIET, &"ppsh41")
	model.set_running(true)
	model.update_pose(Stance.Id.STAND, 4.5, 0.1)
	model.set_running(false)
	model.set_aiming(true)
	model.update_pose(Stance.Id.CROUCH, 0.0, 0.1)
	model.play_fire()
	model.play_reload()
	model.play_hit()
	for i in 30:
		model.update_pose(Stance.Id.CROUCH, 0.0, 1.0 / 60.0)
	model.set_aiming(false)
	assert_finite(model.get_muzzle_position(), "Mündung nach allen Hooks gültig")


func test_model_play_death_without_follow_up_errors() -> void:
	for direction: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.RIGHT, Vector3.ZERO, Vector3.UP]:
		var model := _model(Faction.Id.GERMAN, &"mg34")
		model.update_pose(Stance.Id.STAND, 0.0, 0.1)
		model.play_death(direction)
		for i in 90:
			model.update_pose(Stance.Id.STAND, 0.0, 1.0 / 60.0)
		model.play_fire()
		model.play_hit()
		model.play_reload()
		model.set_running(true)
		model.set_aiming(true)
		model.play_death(direction)
		assert_finite(model.get_muzzle_position(), "nach dem Tod bleibt die Mündung gültig (Richtung %s)" % direction)
	await wait_seconds(2.5)  # etwaige Tweens der Todesanimation auslaufen lassen


# --- Runde 6: Fahne am Eroberungspunkt (scenes/objectives/flag.tscn) -------------------------

func _flag_visual() -> Node3D:
	var visual := (load(CapturePoint.VISUAL_SCENE) as PackedScene).instantiate() as Node3D
	add_child(visual)
	_nodes.append(visual)
	return visual


func test_flag_scene_fulfils_the_contract() -> void:
	assert_true(ResourceLoader.exists(CapturePoint.VISUAL_SCENE), "flag.tscn vorhanden")
	var visual := _flag_visual()
	assert_not_null(visual, "Wurzel ist ein Node3D")
	assert_true(visual.has_method(&"set_owner_faction"), "set_owner_faction(int)")
	assert_true(visual.has_method(&"set_progress"), "set_progress(float)")


func test_flag_cloth_rises_with_progress() -> void:
	var visual := _flag_visual()
	var cloth: MeshInstance3D = visual.get(&"_cloth")
	var low := cloth.position.y
	visual.call(&"set_progress", 1.0)
	for i in 120:
		visual._process(1.0 / 60.0)
	assert_true(cloth.position.y > low + 3.0, "Tuch steigt von %.2f auf %.2f" % [low, cloth.position.y])
	assert_true(cloth.position.y < visual.get(&"POLE_HEIGHT"), "nicht über die Mastspitze")
	visual.call(&"set_progress", -1.0)
	for i in 120:
		visual._process(1.0 / 60.0)
	assert_true(cloth.position.y > low + 3.0, "Betrag zählt: auch ganz sowjetisch oben")


func test_flag_colour_follows_leading_side() -> void:
	var visual := _flag_visual()
	var mat: ShaderMaterial = visual.get(&"_mat")
	var styles: Dictionary = visual.get(&"STYLES")
	assert_eq(mat.get_shader_parameter(&"base_color"), styles[-1]["base"], "neutral")
	visual.call(&"set_progress", 0.5)
	assert_eq(mat.get_shader_parameter(&"base_color"), styles[Faction.Id.GERMAN]["base"], "deutsch führt")
	visual.call(&"set_progress", -0.5)
	assert_eq(mat.get_shader_parameter(&"base_color"), styles[Faction.Id.SOVIET]["base"], "sowjetisch führt")
	visual.call(&"set_progress", 0.0)
	visual.call(&"set_owner_faction", CapturePoint.NEUTRAL)
	assert_eq(mat.get_shader_parameter(&"base_color"), styles[-1]["base"], "zurück auf neutral")
	visual.call(&"set_progress", 7.0)
	assert_eq(visual.get(&"_control"), 1.0, "Fortschritt wird auf ±1 begrenzt")
