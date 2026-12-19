extends "res://tests/framework/test_case.gd"
## Unit-Tests für RealisticHitChance.distance_factor (Reichweitenmodell seit 19.12.2026 abends):
## bis effective_range quadratisch von 1,0 auf 0,5, danach exponentiell bis 0,04 bei max_range,
## darüber 0.

const IDS: Array[StringName] = [&"kar98k", &"mp40", &"mg34", &"mosin", &"ppsh41", &"dp28"]


func test_key_points() -> void:
	for id in IDS:
		var w := Weapons.get_weapon(id)
		assert_almost(RealisticHitChance.distance_factor(0.0, w), 1.0, 0.0001, "%s bei 0 m" % id)
		assert_almost(RealisticHitChance.distance_factor(w.effective_range, w), RealisticHitChance.FACTOR_AT_EFFECTIVE, 0.0001, "%s an wirksamer Reichweite" % id)
		assert_almost(RealisticHitChance.distance_factor(w.max_range, w), RealisticHitChance.FACTOR_AT_MAX, 0.0001, "%s an größter Reichweite" % id)
		assert_eq(RealisticHitChance.distance_factor(w.max_range + 0.01, w), 0.0, "%s knapp jenseits" % id)
		assert_eq(RealisticHitChance.distance_factor(w.max_range * 10.0, w), 0.0, "%s weit jenseits" % id)


func test_quadratic_part() -> void:
	var w := Weapons.get_weapon(&"kar98k")
	var half := w.effective_range / 2.0
	assert_almost(RealisticHitChance.distance_factor(half, w), 1.0 - 0.5 * 0.25, 0.0001, "halbe wirksame Reichweite → 0,875")


func test_exponential_part_midpoint() -> void:
	var w := Weapons.get_weapon(&"mg34")
	var mid := (w.effective_range + w.max_range) / 2.0
	assert_almost(RealisticHitChance.distance_factor(mid, w), 0.5 * sqrt(0.04 / 0.5), 0.0001, "geometrisches Mittel in der Mitte")


func test_monotonic_and_continuous() -> void:
	for id in IDS:
		var w := Weapons.get_weapon(id)
		var last := 1.0 + 1e-6
		var steps := 400
		for i in steps + 1:
			var d := w.max_range * i / steps
			var f := RealisticHitChance.distance_factor(d, w)
			assert_true(f <= last + 1e-9, "%s fällt monoton (%.1f m)" % [id, d])
			assert_true(last - f < 0.02, "%s ohne Sprung bis zur größten Reichweite (%.1f m: %.3f → %.3f)" % [id, d, last, f])
			assert_between(f, 0.0, 1.0, "%s im Bereich" % id)
			last = f


func test_negative_distance_is_safe() -> void:
	var w := Weapons.get_weapon(&"mp40")
	var f := RealisticHitChance.distance_factor(-5.0, w)
	assert_true(is_finite(f) and f <= 1.0, "negative Entfernung liefert keinen Wert > 1 (%.3f)" % f)
