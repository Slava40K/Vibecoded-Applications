extends "res://tests/framework/test_case.gd"
## Unit-Tests für WoundedPose (Bewegung schwer Verwundeter am Boden).


func _pose(seed_value: int, bleeding: float = 0.0) -> WoundedPose:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pose := WoundedPose.new(rng)
	pose.bleeding = bleeding
	return pose


## Größte Drehung um die Längsachse in 20 s.
func _roll_range(pose: WoundedPose) -> float:
	var low := INF
	var high := -INF
	for i in 1200:
		pose.advance(1.0 / 60.0)
		low = minf(low, pose.roll)
		high = maxf(high, pose.roll)
	return high - low


func test_writhes_and_fades() -> void:
	for seed_value in 5:
		var fresh := _roll_range(_pose(seed_value))
		var fading := _roll_range(_pose(seed_value, 1.0))
		assert_true(fresh > 0.8, "wälzt sich deutlich (%.2f rad)" % fresh)
		assert_between(fading, 0.02, fresh * 0.4, "vor dem Verbluten nur noch schwach")


func test_feet_stay_above_ground_and_values_are_bounded() -> void:
	# Auf dem Rücken ist die Höhe des Fußes = sin(Hüfte) + sin(Hüfte + Knie), beide Knochen gleich lang.
	var pose := _pose(7)
	for i in 3600:
		pose.advance(1.0 / 60.0)
		for leg in 2:
			var foot := sin(pose.thigh[leg]) + sin(pose.thigh[leg] + pose.shin[leg])
			if foot * SoldierModel.THIGH < -0.08 or absf(pose.shin[leg]) > 2.8:
				fail("Bein unmöglich gebeugt: Hüfte %.2f, Knie %.2f" % [pose.thigh[leg], pose.shin[leg]])
				return
		if absf(pose.roll) > WoundedPose.MAX_ROLL:
			fail("zu weit gerollt: %.2f" % pose.roll)
			return
	assert_true(true, "alle Haltungen möglich")


func test_soldiers_do_not_move_in_sync() -> void:
	var a := _pose(1)
	var b := _pose(2)
	var difference := 0.0
	for i in 300:
		a.advance(1.0 / 60.0)
		b.advance(1.0 / 60.0)
		difference = maxf(difference, absf(a.roll - b.roll))
	assert_true(difference > 0.2, "eigener Takt je Soldat")
