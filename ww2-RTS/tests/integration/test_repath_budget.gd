extends "res://tests/framework/integration_case.gd"
## Leistungsrunde (22.12.): Ändert sich das Navigationsnetz, rechnen nicht alle laufenden
## Soldaten im selben Physikschritt ihren Weg neu, sondern höchstens
## [constant SoldierMotor.REPATHS_PER_STEP] je Schritt ([method SoldierMotor._may_update_agent]).
## Auf der großen Karte stand das Bild sonst für über 100 ms.


## Zahl der Soldaten, deren Motor den Netzstand [param iteration] schon gesehen hat.
func _up_to_date(iteration: int) -> int:
	var count := 0
	for soldier in sandbox.all_soldiers():
		if soldier.get_motor()._map_iteration == iteration:
			count += 1
	return count


func test_after_a_navmesh_change_only_a_few_soldiers_repath_per_step() -> void:
	var total := 0
	for i in 2:
		var x := 20.0 * i
		var squad := sandbox.spawn_squad("Marsch%d" % i, Faction.Id.GERMAN, Vector3(x, 0, 0), Vector3.FORWARD, 8)
		squad.execute_move(Vector3(x, 0, -150), Vector3.FORWARD, false)
		total += 8
	await wait_seconds(1.0)
	var map := sandbox.get_world_3d().navigation_map
	var before := NavigationServer3D.map_get_iteration_id(map)
	assert_eq(_up_to_date(before), total, "Vorbedingung: alle laufen und kennen den Netzstand")
	# Wie nach dem Neuberechnen einer Kachel: Die Region bekommt ein neues Netz.
	sandbox._nav_region.navigation_mesh = sandbox._nav_region.navigation_mesh.duplicate()
	assert_true(await wait_until(func() -> bool: return NavigationServer3D.map_get_iteration_id(map) != before, 2.0),
		"der NavigationServer meldet einen neuen Netzstand")
	var now := NavigationServer3D.map_get_iteration_id(map)
	var seen := _up_to_date(now)
	var largest_step := seen
	var steps := 0
	while seen < total and steps < 30:
		await get_tree().physics_frame
		var next := _up_to_date(now)
		largest_step = maxi(largest_step, next - seen)
		seen = next
		steps += 1
	assert_eq(seen, total, "nach wenigen Schritten kennen alle den neuen Netzstand")
	assert_true(largest_step <= SoldierMotor.REPATHS_PER_STEP,
		"je Schritt höchstens %d Soldaten (größter Schritt: %d)" % [SoldierMotor.REPATHS_PER_STEP, largest_step])
	assert_true(steps >= total / SoldierMotor.REPATHS_PER_STEP - 1, "verteilt über mehrere Schritte (%d)" % steps)
	for soldier in sandbox.all_soldiers():
		assert_true(soldier.get_motor().is_active(), "alle laufen dabei weiter")


func test_new_destination_is_pathed_at_once_even_when_the_budget_is_spent() -> void:
	var soldier := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 0))
	await wait_frames(2)
	await get_tree().physics_frame
	for i in SoldierMotor.REPATHS_PER_STEP:
		SoldierMotor._take_repath_slot()
	assert_false(SoldierMotor._take_repath_slot(), "Plätze dieses Schritts sind vergeben")
	soldier.get_squad().execute_move(Vector3(0, 0, -30), Vector3.FORWARD, false)
	assert_true(await wait_until(func() -> bool: return soldier.global_position.z < -2.0, 6.0),
		"läuft trotzdem sofort los (z = %.2f)" % soldier.global_position.z)
