extends "res://tests/framework/test_case.gd"
## Fahrwerte ([TankMobility]) und Wegplanung ([TankRoutePlanner]) der Panzer.
## Spezifikation: PANZER_FAHREN.md.

const KINDS: Array[TankBlueprint.Kind] = [TankBlueprint.Kind.T34, TankBlueprint.Kind.PANZER_3, TankBlueprint.Kind.PANZER_4]


func test_mobility_values_are_plausible_and_shared() -> void:
	for kind in KINDS:
		var mobility := TankMobility.for_kind(kind)
		var name := TankBlueprint.for_kind(kind).display_name
		assert_true(TankMobility.for_kind(kind) == mobility, "%s: Fahrwerte werden geteilt" % name)
		assert_between(mobility.max_speed, 4.0, 9.0, "%s: Geländetempo 15 bis 32 km/h" % name)
		assert_true(mobility.braking > mobility.acceleration, "%s: bremst schneller als er beschleunigt" % name)
		assert_between(mobility.turn_rate, 15.0, 45.0, "%s: Wenden" % name)
		assert_almost(mobility.track_center, TankBlueprint.for_kind(kind).track_center, 0.0001, "%s: Spur vom Modell" % name)
	assert_true(TankMobility.for_kind(TankBlueprint.Kind.T34).max_speed > TankMobility.for_kind(TankBlueprint.Kind.PANZER_4).max_speed,
		"der T-34 ist der schnellste")


func test_straight_path_keeps_its_points() -> void:
	var path := PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0, -10), Vector3(0, 0, -20), Vector3(0, 0, -30)])
	var widened := TankRoutePlanner.widen_corners(path, 2.4)
	for i in path.size():
		assert_almost(widened[i], path[i], 0.0001, "gerade durchfahrener Punkt %d bleibt" % i)


func test_corner_moves_to_the_outside_of_the_turn() -> void:
	# Weg nach Norden, dann nach Osten: das Hindernis liegt im Nordosten der Ecke.
	var path := PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0, -20), Vector3(20, 0, -20)])
	var widened := TankRoutePlanner.widen_corners(path, 2.4)
	assert_almost(widened[0], path[0], 0.0001, "Start bleibt")
	assert_almost(widened[2], path[2], 0.0001, "Ziel bleibt")
	var shift := widened[1] - path[1]
	assert_almost(shift.length(), 2.4, 0.001, "Ecke um den vollen Abstand verschoben")
	assert_true(shift.x < -1.0 and shift.z < -1.0, "nach außen (Nordwesten), weg vom Hindernis: %s" % shift)
	assert_almost(shift.y, 0.0, 0.0001, "ohne Höhenänderung")


func test_gentle_bend_moves_less_than_a_sharp_corner() -> void:
	var gentle := PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0, -20), Vector3(5, 0, -40)])
	var sharp := PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0, -20), Vector3(20, 0, -20)])
	var gentle_shift := (TankRoutePlanner.widen_corners(gentle, 2.4)[1] - gentle[1]).length()
	var sharp_shift := (TankRoutePlanner.widen_corners(sharp, 2.4)[1] - sharp[1]).length()
	assert_true(gentle_shift < sharp_shift, "flacher Knick %.2f m, scharfe Ecke %.2f m" % [gentle_shift, sharp_shift])


func test_simplify_drops_crowded_points_but_keeps_start_and_goal() -> void:
	var path := PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0, -0.5), Vector3(0, 0, -1.0), Vector3(0, 0, -10), Vector3(0, 0, -10.4), Vector3(0, 0, -11)])
	var simple := TankRoutePlanner.simplify(path, 1.5)
	assert_almost(simple[0], path[0], 0.0001, "Start bleibt")
	assert_almost(simple[simple.size() - 1], path[path.size() - 1], 0.0001, "Ziel bleibt")
	assert_eq(simple.size(), 2, "dicht gedrängte Zwischenpunkte entfallen: %s" % simple)
	for i in range(1, simple.size()):
		assert_true(simple[i].distance_to(simple[i - 1]) >= 1.5, "Abstand zwischen den Punkten")


func test_straighten_takes_the_direct_line_when_it_is_free() -> void:
	var path := PackedVector3Array([Vector3(0, 0, 0), Vector3(10, 0, -10), Vector3(10, 0, -30), Vector3(0, 0, -40)])
	var always := func(_a: Vector3, _b: Vector3) -> bool: return true
	var never := func(_a: Vector3, _b: Vector3) -> bool: return false
	var direct := TankRoutePlanner.straighten(path, always)
	assert_eq(direct.size(), 2, "freie Strecke: nur Start und Ziel")
	assert_almost(direct[0], path[0], 0.0001, "Start bleibt")
	assert_almost(direct[1], path[3], 0.0001, "Ziel bleibt")
	assert_eq(TankRoutePlanner.straighten(path, never), path, "versperrt: der Weg des Wegenetzes bleibt")


func test_straighten_keeps_the_corner_that_avoids_an_obstacle() -> void:
	var path := PackedVector3Array([Vector3(0, 0, 0), Vector3(10, 0, -10), Vector3(10, 0, -30), Vector3(0, 0, -40)])
	# Nur die gerade Strecke vom Start zum Ziel ist versperrt.
	var blocked := func(a: Vector3, b: Vector3) -> bool: return not (a.is_equal_approx(path[0]) and b.is_equal_approx(path[3]))
	var route := TankRoutePlanner.straighten(path, blocked)
	assert_eq(route, PackedVector3Array([path[0], path[2], path[3]]), "weitester freier Punkt, dann das Ziel")
	var two := PackedVector3Array([Vector3.ZERO, Vector3(0, 0, -5)])
	assert_eq(TankRoutePlanner.straighten(two, blocked), two, "ohne Zwischenpunkte unverändert")


func test_plan_always_ends_with_a_reachable_goal() -> void:
	var node := Node3D.new()
	add_child(node)
	var map := node.get_world_3d().navigation_map
	var route := TankRoutePlanner.new().plan(node, Vector3(1000, 0, 1000), Vector3(1010, 0, 1000))
	var has_navigation := not NavigationServer3D.map_get_path(map, Vector3(1000, 0, 1000), Vector3(1010, 0, 1000), true).is_empty()
	node.free()
	assert_true(route.size() >= 1, "mindestens das Ziel")
	for point in route:
		assert_finite(point, "Wegpunkt")
	if not has_navigation:
		assert_eq(route.size(), 1, "ohne Wegenetz: die gerade Strecke")
		assert_almost(route[0], Vector3(1010, 0, 1000), 0.0001, "der einzige Punkt ist das Ziel")
