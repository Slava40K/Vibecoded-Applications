extends "res://tests/framework/test_case.gd"
## Unit-Tests für LineFormation (Strategy). SlotAssignment: siehe integration/test_squad.gd.

var f: LineFormation


func before_each() -> void:
	f = LineFormation.new()


func _no_nav() -> RID:
	return RID()


func test_zero_and_one() -> void:
	assert_eq(f.compute_slots(Vector3.ZERO, Vector3.FORWARD, 0, _no_nav()).size(), 0, "0 Plätze")
	var one := f.compute_slots(Vector3(3, 0, 4), Vector3.FORWARD, 1, _no_nav())
	assert_eq(one, [Vector3(3, 0, 4)] as Array[Vector3], "1 Platz = Mitte")


func test_single_row_centered_and_spaced() -> void:
	var slots := f.compute_slots(Vector3.ZERO, Vector3.FORWARD, 5, _no_nav())
	assert_eq(slots.size(), 5, "5 Plätze")
	var sum := Vector3.ZERO
	for s in slots:
		sum += s
		assert_almost(s.z, 0.0, 0.0001, "eine Reihe")
	assert_almost(sum / 5.0, Vector3.ZERO, 0.0001, "zentriert")
	for i in 4:
		assert_almost(slots[i].distance_to(slots[i + 1]), f.spacing, 0.0001, "Abstand")


func test_two_rows_for_ten() -> void:
	var slots := f.compute_slots(Vector3.ZERO, Vector3.FORWARD, 10, _no_nav())
	var front := slots.filter(func(s: Vector3) -> bool: return absf(s.z) < 0.01)
	var back := slots.filter(func(s: Vector3) -> bool: return absf(s.z - f.spacing) < 0.01)
	assert_eq(front.size(), 5, "5 vorne")
	assert_eq(back.size(), 5, "5 hinten (entgegen der Blickrichtung)")


func test_odd_count_rows() -> void:
	var slots := f.compute_slots(Vector3.ZERO, Vector3.FORWARD, 7, _no_nav())
	var back := slots.filter(func(s: Vector3) -> bool: return s.z > 0.01)
	assert_eq(back.size(), 3, "7 → 4 vorne, 3 hinten")
	var back_sum := Vector3.ZERO
	for s: Vector3 in back:
		back_sum += s
	assert_almost(back_sum.x / 3.0, 0.0, 0.0001, "hintere Reihe zentriert")


func test_all_slots_unique_for_all_squad_sizes() -> void:
	for count in range(1, 13):
		for facing in [Vector3.FORWARD, Vector3(1, 0, 1), Vector3(-3, 0, 0.5)]:
			var slots := f.compute_slots(Vector3(10, 0, -5), facing, count, _no_nav())
			assert_eq(slots.size(), count, "Anzahl %d" % count)
			for i in count:
				for j in range(i + 1, count):
					assert_true(slots[i].distance_to(slots[j]) > 1.0, "Plätze %d/%d getrennt (n=%d, facing=%s)" % [i, j, count, facing])


func test_facing_rotates_formation() -> void:
	var slots := f.compute_slots(Vector3.ZERO, Vector3.RIGHT, 3, _no_nav())
	for s in slots:
		assert_almost(s.x, 0.0, 0.0001, "Reihe quer zur Blickrichtung +X")


func test_zero_facing_does_not_collapse() -> void:
	# Edge-Case: Blickrichtung (0,0,0) → alle Plätze auf einem Punkt.
	var slots := f.compute_slots(Vector3.ZERO, Vector3.ZERO, 4, _no_nav())
	var distinct := {}
	for s in slots:
		assert_finite(s, "kein NaN")
		distinct[s.snapped(Vector3.ONE * 0.01)] = true
	assert_eq(distinct.size(), 4, "4 verschiedene Plätze trotz Blickrichtung 0")
