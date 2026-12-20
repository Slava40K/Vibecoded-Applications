extends "res://tests/framework/integration_case.gd"
## Integrationstests für das Stufensteigen von Soldier (_try_step_up, seit 19.12.2026 abends):
## Kanten bis MAX_STEP_HEIGHT (0,35 m) werden überstiegen, höhere Wände nicht.


func get_timeout_seconds() -> float:
	return 60.0


## Läuft von z=8 nach z=0 und merkt sich die größte erreichte Höhe.
func _walk(s: Soldier, to: Vector3, seconds: float) -> float:
	s.move_to(to, Vector3.FORWARD)
	var max_y := s.global_position.y
	for i in int(seconds * 60):
		await get_tree().physics_frame
		max_y = maxf(max_y, s.global_position.y)
	return max_y


func test_climbs_low_step() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 8))
	sandbox.add_wall(Vector3(0, 0, 4), Vector3(6, 0.3, 1.0))  # Kante 0,3 m, 1 m tief
	await wait_frames(2)
	var max_y := await _walk(s, Vector3(0, 0, 0), 10.0)
	assert_true(max_y > 0.25, "steigt auf die 0,3-m-Kante (größte Höhe %.2f m)" % max_y)
	assert_true(Vector2(s.global_position.x, s.global_position.z).distance_to(Vector2.ZERO) < 0.5, "kommt dahinter am Ziel an (%s)" % s.global_position)
	assert_between(s.global_position.y, -0.1, 0.1, "steht danach wieder auf dem Boden")
	assert_true(s.get_state() is SoldierIdleState, "Zustand Bereit, nicht festgehangen")


func test_climbs_onto_platform_and_stays_there() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 8))
	sandbox.add_wall(Vector3(0, 0, 0), Vector3(8, 0.3, 8))  # Plattform z = -4 … 4, 0,3 m hoch
	await wait_frames(2)
	await _walk(s, Vector3(0, 0, 0), 10.0)
	assert_between(s.global_position.y, 0.25, 0.4, "steht auf der Plattform")
	assert_true(Vector2(s.global_position.x, s.global_position.z).length() < 0.5, "am Ziel")


func test_does_not_climb_high_wall() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 8))
	# Runde 5: Höhe aus MAX_STEP_HEIGHT (seit 20.12. 0,5 m statt 0,35 m) plus 0,2 m.
	sandbox.add_wall(Vector3(0, 0, 4), Vector3(30, Soldier.MAX_STEP_HEIGHT + 0.2, 1.0))
	await wait_frames(2)
	var max_y := await _walk(s, Vector3(0, 0, 0), 8.0)
	assert_true(max_y < 0.1, "bleibt unten (größte Höhe %.2f m)" % max_y)
	assert_true(s.global_position.z > 4.4, "kommt nicht durch/über die Mauer (z=%.2f)" % s.global_position.z)
	assert_true(s.get_state() is SoldierIdleState, "festgehangen → Bereit")


func test_climbs_step_just_below_max_height() -> void:
	# Grenzwert: knapp unter MAX_STEP_HEIGHT muss der Soldat noch hinaufkommen
	# (die Wegfindung führt laut Soldier über Kanten bis rund 0,4 m).
	var h := Soldier.MAX_STEP_HEIGHT - 0.05
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 8))
	sandbox.add_wall(Vector3(0, 0, 2), Vector3(30, h, 4.0))
	await wait_frames(2)
	var max_y := await _walk(s, Vector3(0, 0, 2), 10.0)
	assert_true(max_y > h - 0.1, "steigt auf %.2f m hohe Kante (größte Höhe %.2f m)" % [h, max_y])
	assert_true(s.global_position.z < 3.5, "kommt oben an (z=%.2f)" % s.global_position.z)


func test_does_not_climb_by_repeated_steps() -> void:
	# Zwei 0,3-m-Kanten direkt hintereinander (0,3 m und 0,6 m) = Treppe: erlaubt.
	# Eine 0,6-m-Kante mit nur 5 cm Vorsprung darf nicht in zwei Bildern „erklommen“ werden.
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 8))
	sandbox.add_wall(Vector3(0, 0, 4.0), Vector3(30, 0.3, 0.05))
	sandbox.add_wall(Vector3(0, 0, 3.5), Vector3(30, 0.6, 1.0))
	await wait_frames(2)
	var max_y := await _walk(s, Vector3(0, 0, 0), 8.0)
	assert_true(max_y < 0.45, "kein Klettern über 0,6 m durch Mini-Absatz (größte Höhe %.2f m)" % max_y)


func test_climbs_stairs() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 10))
	for i in 4:  # Treppe mit 4 Stufen à 0,25 m, Auftritt 0,6 m
		sandbox.add_wall(Vector3(0, 0, 6.0 - i * 0.6 - (3 - i) * 0.3), Vector3(6, 0.25 * (i + 1), 0.6 + (3 - i) * 0.6))
	await wait_frames(2)
	var max_y := await _walk(s, Vector3(0, 0, 4.2), 12.0)
	assert_true(max_y > 0.9, "Treppe hinauf bis 1,0 m (größte Höhe %.2f m)" % max_y)
	assert_between(s.global_position.y, 0.9, 1.1, "steht oben auf der letzten Stufe")


func test_no_step_under_low_ceiling() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 8))
	sandbox.add_wall(Vector3(0, 0, 4), Vector3(30, 0.3, 1.0))
	var ceiling := sandbox.add_wall(Vector3(0, 1.95, 5), Vector3(30, 0.3, 8))  # Decke 1,95 m über dem Boden
	await wait_frames(2)
	var max_y := await _walk(s, Vector3(0, 0, 0), 8.0)
	assert_true(max_y < 0.1, "unter niedriger Decke kein Stufensteigen (größte Höhe %.2f m)" % max_y)
	assert_true(s.global_position.y > -0.2, "nicht durch den Boden gedrückt")
	assert_not_null(ceiling, "Decke vorhanden")


func test_all_movement_speeds_climb_step() -> void:
	# Jede Haltung/Verwundung muss die 0,3-m-Kante schaffen (langsamstes Tempo 0,36 m/s).
	# Sechs Soldaten laufen gleichzeitig nebeneinander (Soldaten kollidieren nicht miteinander).
	sandbox.add_wall(Vector3(0, 0, 3), Vector3(40, 0.3, 1.0))
	var runners := []
	var x := -15.0
	for stance in [Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
		for wounded in [false, true]:
			var s := lone_soldier(Faction.Id.GERMAN, Vector3(x, 0, 6))
			if wounded:
				wound(s)
			s.set_stance_override(stance)
			runners.append([s, stance, wounded, x, 0.0])
			x += 6.0
	await wait_frames(2)
	for r in runners:
		(r[0] as Soldier).move_to(Vector3(r[3], 0, 0), Vector3.FORWARD)
	for i in 60 * 22:
		await get_tree().physics_frame
		for r in runners:
			r[4] = maxf(r[4], (r[0] as Soldier).global_position.y)
	for r in runners:
		var s: Soldier = r[0]
		var arrived := Vector2(s.global_position.x - r[3], s.global_position.z).length() < 0.5
		assert_true(arrived and r[4] > 0.25, "Haltung %s%s kommt über die Kante (größte Höhe %.2f m, Endposition z=%.2f)" % [
			Stance.display_name(r[1]), ", verwundet" if r[2] else "", r[4], s.global_position.z])


func test_standing_soldier_against_step_does_not_climb() -> void:
	# Ohne Bewegungswunsch kein Stufensteigen (z. B. Soldat steht/stirbt direkt an einer Kante).
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 3.8))
	sandbox.add_wall(Vector3(0, 0, 3), Vector3(6, 0.3, 1.0))
	await wait_seconds(2.0)
	assert_true(s.global_position.y < 0.1, "steht still unten")
	kill(s)
	await wait_seconds(2.0)
	assert_true(s.global_position.y < 0.1, "Gefallener bleibt unten")
