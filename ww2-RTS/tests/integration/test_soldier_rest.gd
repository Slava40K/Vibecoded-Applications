extends "res://tests/framework/integration_case.gd"
## Leistungsrunde (22.12.): Ruhende Soldaten sparen den Bewegungsschritt, und wer nicht im
## Bild ist, wird seltener animiert.
##
## Spezifikation: [method Soldier._may_rest] und [method Soldier._pose_is_due]. Wichtig ist,
## dass das Sparen nichts am Verhalten ändert: Ein ruhender Soldat merkt weiterhin, wenn der
## Boden unter ihm verschwindet, und läuft auf Befehl sofort los.


## Wartet, bis [param soldier] als ruhend gilt.
func _wait_for_rest(soldier: Soldier) -> bool:
	return await wait_until(func() -> bool: return soldier._at_rest, 3.0)


func test_standing_soldier_comes_to_rest_and_stays_put() -> void:
	var soldier := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 0))
	assert_true(await _wait_for_rest(soldier), "steht nach kurzer Zeit ruhig")
	var before := soldier.global_position
	await wait_frames(30)
	assert_true(soldier.global_position.distance_to(before) < 0.01, "rührt sich im Stand nicht")
	assert_true(soldier.is_on_floor(), "steht weiter auf dem Boden")


func test_resting_soldier_falls_when_the_ground_below_disappears() -> void:
	var platform := sandbox.add_wall(Vector3(20, 0.5, 20), Vector3(3, 1, 3))
	var soldier := lone_soldier(Faction.Id.GERMAN, Vector3(40, 0, 40))
	soldier.global_position = Vector3(20, 1.05, 20)
	await wait_frames(2)
	assert_true(await _wait_for_rest(soldier), "steht ruhig auf dem Podest")
	assert_true(soldier.global_position.y > 0.9, "oben auf dem Podest (y = %.2f)" % soldier.global_position.y)
	platform.free()
	assert_true(await wait_until(func() -> bool: return soldier.global_position.y < 0.2, 2.0),
		"fällt auf den Boden, obwohl er ruhte (y = %.2f)" % soldier.global_position.y)


func test_resting_soldier_starts_moving_on_order() -> void:
	var soldier := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 0))
	assert_true(await _wait_for_rest(soldier), "steht ruhig")
	soldier.get_squad().execute_move(Vector3(0, 0, -15), Vector3.FORWARD, false)
	assert_true(await wait_until(func() -> bool: return soldier.global_position.z < -2.0, 6.0),
		"läuft auf Befehl los (z = %.2f)" % soldier.global_position.z)


func test_pose_is_due_every_frame_in_view_and_every_fourth_out_of_view() -> void:
	var soldier := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, -20))
	var camera := Camera3D.new()
	sandbox.add_child(camera)
	camera.global_position = Vector3(0, 2, 0)  # blickt nach -z, auf den Soldaten
	camera.make_current()
	await wait_frames(2)
	var in_view := 0
	for i in 8:
		await get_tree().physics_frame
		in_view += int(soldier._pose_is_due())
	assert_eq(in_view, 8, "im Bild: in jedem Physikschritt")
	camera.rotate_y(PI)  # blickt jetzt weg
	await wait_frames(2)
	var out_of_view := 0
	for i in 8:
		await get_tree().physics_frame
		out_of_view += int(soldier._pose_is_due())
	assert_eq(out_of_view, 8 / Soldier.UNSEEN_POSE_INTERVAL, "außerhalb des Bilds: nur in jedem vierten Schritt")
