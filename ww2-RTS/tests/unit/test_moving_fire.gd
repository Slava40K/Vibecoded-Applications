extends "res://tests/framework/test_case.gd"
## Runde 6: Schießen in Bewegung je Waffengattung ([constant Weapons.MOVING_FIRE],
## [method WeaponData.moving_fire_factor], [method WeaponData.can_fire_moving],
## [member WeaponData.moving_range]). Spezifikation: scripts/data/weapons.gd und
## HELP_TEXT ("MGs schießen nur im Stand, MPs auch in Bewegung, Gewehre in
## Bewegung kaum (nur bis ca. 100 m)").

const WEAPON_IDS: Array[StringName] = [&"kar98k", &"mp40", &"mg34", &"mosin", &"ppsh41", &"dp28"]


func _kind(id: StringName) -> StringName:
	return Weapons.get_data(id)["kind"]


func test_every_kind_has_complete_moving_fire_values() -> void:
	for kind: StringName in Weapons.MOVING_FIRE:
		var values: Dictionary = Weapons.MOVING_FIRE[kind]
		for key in ["walk_fire", "run_fire", "moving_reach"]:
			assert_true(values.has(key), "%s hat %s" % [kind, key])
			assert_between(float(values.get(key, -1.0)), 0.0, 1.0, "%s.%s zwischen 0 und 1" % [kind, key])
		assert_true(values["run_fire"] <= values["walk_fire"], "%s: Rennen trifft nicht besser als Gehen" % kind)


func test_every_weapon_kind_is_listed() -> void:
	for id in WEAPON_IDS:
		assert_true(Weapons.MOVING_FIRE.has(_kind(id)), "%s (%s) hat Werte" % [id, _kind(id)])


func test_machine_guns_fire_only_when_stationary() -> void:
	for id in WEAPON_IDS:
		if _kind(id) != &"mg":
			continue
		var w := Weapons.get_weapon(id)
		assert_false(w.can_fire_moving(false), "%s schießt nicht im Gehen" % id)
		assert_false(w.can_fire_moving(true), "%s schießt nicht im Rennen" % id)
		assert_eq(w.moving_range, 0.0, "%s: keine Reichweite in Bewegung" % id)


func test_factors_come_from_the_kind() -> void:
	for id in WEAPON_IDS:
		var w := Weapons.get_weapon(id)
		var values: Dictionary = Weapons.MOVING_FIRE[_kind(id)]
		assert_eq(w.moving_fire_factor(false), values["walk_fire"], "%s: Gehen" % id)
		assert_eq(w.moving_fire_factor(true), values["run_fire"], "%s: Rennen" % id)
		assert_eq(w.can_fire_moving(true), values["run_fire"] > 0.0, "%s: darf im Rennen schießen" % id)


func test_moving_range_is_share_of_effective_range() -> void:
	for id in WEAPON_IDS:
		var w := Weapons.get_weapon(id)
		var reach: float = Weapons.MOVING_FIRE[_kind(id)]["moving_reach"]
		assert_almost(w.moving_range, w.effective_range * reach, 0.001, "%s: wirksame Reichweite × Anteil" % id)
		assert_true(w.moving_range <= w.max_range, "%s: nie weiter als die größte Reichweite" % id)


func test_submachine_guns_lose_least_on_the_move() -> void:
	var smg := Weapons.get_weapon(&"mp40")
	var rifle := Weapons.get_weapon(&"kar98k")
	assert_true(smg.moving_fire_factor(false) > rifle.moving_fire_factor(false), "MP trifft im Gehen besser als Gewehr")
	assert_true(smg.moving_fire_factor(true) > rifle.moving_fire_factor(true), "MP trifft im Rennen besser als Gewehr")
	assert_eq(smg.moving_range, smg.effective_range, "MP schießt in Bewegung bis zur wirksamen Reichweite")
	assert_eq(Weapons.get_weapon(&"ppsh41").moving_fire_factor(false), smg.moving_fire_factor(false), "PPSch wie MP 40")


func test_rifles_on_the_move_only_up_to_about_100_m() -> void:
	for id: StringName in [&"kar98k", &"mosin"]:
		var w := Weapons.get_weapon(id)
		assert_between(w.moving_range, 90.0, 110.0, "%s: ca. 100 m (Hilfetext), ist %.1f" % [id, w.moving_range])
		assert_true(w.moving_fire_factor(true) < 0.05, "%s: im Rennen fast nie" % id)
