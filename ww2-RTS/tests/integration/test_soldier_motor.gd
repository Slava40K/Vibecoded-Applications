extends "res://tests/framework/integration_case.gd"
## Block E: SoldierMotor und SoldierMovingState direkt.

func _moving(soldier: Soldier) -> bool:
	return soldier.get_state() is SoldierMovingState


func _idle_soldier(pos: Vector3) -> Soldier:
	var s := lone_soldier(Faction.Id.GERMAN, pos)
	return s


# --- SoldierMotor ------------------------------------------------------------

func test_motor_constants() -> void:
	assert_almost(SoldierMotor.ARRIVE_DISTANCE, 0.2, 0.001, "Ankunft ab 0,2 m")
	assert_almost(SoldierMotor.STUCK_TIMEOUT, 1.0, 0.001, "Festhängen nach 1 s")


func test_motor_inactive_by_default() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	var motor := s.get_motor()
	assert_false(motor.is_active(), "ohne Ziel nicht aktiv")
	assert_eq(motor.compute_velocity(1.0 / 60.0, 3.0), Vector3.ZERO, "ohne Ziel keine Geschwindigkeit")


func test_set_destination_activates_and_stores() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	var motor := s.get_motor()
	motor.set_destination(Vector3(10, 0, 50))
	assert_true(motor.is_active(), "aktiv")
	assert_eq(motor.get_destination(), Vector3(10, 0, 50), "Ziel gemerkt")
	motor.stop()


func test_compute_velocity_points_to_destination_with_max_speed() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	await wait_frames(5)
	var motor := s.get_motor()
	motor.set_destination(Vector3(20, 0, 50))
	await wait_frames(3)
	var v := motor.compute_velocity(1.0 / 60.0, 3.0)
	assert_almost(v.length(), 3.0, 0.01, "volle Geschwindigkeit fern vom Ziel")
	assert_true(v.normalized().dot(Vector3.RIGHT) > 0.98, "Richtung zum Ziel (+X)")
	assert_almost(v.y, 0.0, 0.001, "nur waagerecht")
	var half := motor.compute_velocity(1.0 / 60.0, 1.0)
	assert_almost(half.length(), 1.0, 0.01, "Tempo folgt max_speed")
	motor.stop()


func test_compute_velocity_slows_down_near_destination() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	await wait_frames(5)
	var motor := s.get_motor()
	motor.set_destination(s.global_position + Vector3(0.5, 0, 0))
	await wait_frames(2)
	var v := motor.compute_velocity(1.0 / 60.0, 3.0)
	assert_true(v.length() < 3.0 and v.length() > 0.3, "bremst kurz vor dem Ziel weich ab (%.2f m/s)" % v.length())
	motor.stop()


func test_arrived_signal_within_arrive_distance() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	var motor := s.get_motor()
	var arrived := watch(motor.arrived)
	var stuck := watch(motor.stuck)
	motor.set_destination(s.global_position + Vector3(0.1, 0, 0))
	var v := motor.compute_velocity(1.0 / 60.0, 3.0)
	assert_eq(v, Vector3.ZERO, "am Ziel: keine Geschwindigkeit")
	assert_eq(arrived.count, 1, "arrived gemeldet")
	assert_eq(stuck.count, 0, "kein stuck")
	assert_false(motor.is_active(), "danach nicht mehr aktiv")
	motor.compute_velocity(1.0 / 60.0, 3.0)
	assert_eq(arrived.count, 1, "arrived nur einmal")


func test_height_difference_does_not_prevent_arrival() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	var motor := s.get_motor()
	var arrived := watch(motor.arrived)
	motor.set_destination(s.global_position + Vector3(0.05, 3.0, 0))
	motor.compute_velocity(1.0 / 60.0, 3.0)
	assert_eq(arrived.count, 1, "Ankunft zählt nur waagerecht")


func test_stop_deactivates_without_signal() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	var motor := s.get_motor()
	var arrived := watch(motor.arrived)
	motor.set_destination(Vector3(20, 0, 50))
	motor.stop()
	assert_false(motor.is_active(), "gestoppt")
	assert_eq(motor.compute_velocity(1.0 / 60.0, 3.0), Vector3.ZERO, "keine Geschwindigkeit")
	assert_eq(arrived.count, 0, "stop meldet keine Ankunft")


func test_stuck_signal_when_blocked() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	await wait_frames(5)
	var motor := s.get_motor()
	var stuck := watch(motor.stuck)
	motor.set_destination(Vector3(20, 0, 50))
	# Der Körper wird nicht bewegt (niemand wendet die Geschwindigkeit an): er hängt fest.
	s.set_physics_process(false)
	# Seit 20.12.: Vor dem Aufgeben weicht der Soldat MAX_RECOVERIES-mal kurz zurück
	# (BACKOFF_DURATION) und setzt neu an; erst dann kommt stuck.
	var expected := (SoldierMotor.MAX_RECOVERIES + 1) * SoldierMotor.STUCK_TIMEOUT
	var steps := 0
	while stuck.count == 0 and steps < int(expected * 60.0) + 120:
		motor.compute_velocity(1.0 / 60.0, 3.0)
		steps += 1
	assert_eq(stuck.count, 1, "stuck nach den Befreiungsversuchen")
	assert_between(steps / 60.0, expected - 0.05, expected + 0.15 + SoldierMotor.MAX_RECOVERIES * SoldierMotor.BACKOFF_DURATION, "nach (MAX_RECOVERIES + 1) × STUCK_TIMEOUT (%.2f s)" % (steps / 60.0))
	assert_almost(stuck.args[0][0], 20.0, 0.5, "meldet die Restentfernung")
	assert_false(motor.is_active(), "danach nicht mehr aktiv")
	s.set_physics_process(true)


func test_set_destination_resets_stuck_timer() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	await wait_frames(5)
	var motor := s.get_motor()
	var stuck := watch(motor.stuck)
	s.set_physics_process(false)
	motor.set_destination(Vector3(20, 0, 50))
	for i in 50:
		motor.compute_velocity(1.0 / 60.0, 3.0)
	motor.set_destination(Vector3(-20, 0, 50))
	for i in 50:
		motor.compute_velocity(1.0 / 60.0, 3.0)
	assert_eq(stuck.count, 0, "neues Ziel setzt die Festhänge-Uhr zurück")
	motor.stop()
	s.set_physics_process(true)


# --- SoldierMovingState --------------------------------------------------------

func test_moving_state_properties() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	s.move_to(Vector3(0, 0, 20), Vector3.FORWARD)
	var state := s.get_state()
	assert_true(state is SoldierMovingState, "Zustand: Marsch")
	assert_true(state.is_moving(), "is_moving")
	assert_eq(state.get_automatic_stance(), Stance.Id.STAND, "im Marsch automatisch stehend")
	assert_true(state.can_engage(), "darf im Gehen kämpfen")
	assert_false(state.get_state_name().is_empty(), "hat einen Namen")
	assert_true(s.get_motor().is_active(), "enter startet den Motor")
	assert_eq(s.get_motor().get_destination(), Vector3(0, 0, 20), "mit dem Ziel")
	assert_true(s.get_motor().arrived.is_connected(state._on_arrived), "hört auf arrived")
	assert_true(s.get_motor().stuck.is_connected(state._on_stuck), "hört auf stuck")


func test_moving_state_exit_disconnects_and_stops() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	s.move_to(Vector3(0, 0, 20), Vector3.FORWARD)
	var state: SoldierMovingState = s.get_state()
	s.change_state(SoldierIdleState.new(s))
	assert_false(s.get_motor().is_active(), "exit hält den Motor an")
	assert_false(s.get_motor().arrived.is_connected(state._on_arrived), "von arrived abgemeldet")
	assert_false(s.get_motor().stuck.is_connected(state._on_stuck), "von stuck abgemeldet")


func test_new_move_replaces_old_state_cleanly() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	s.move_to(Vector3(0, 0, 20), Vector3.FORWARD)
	var first: SoldierMovingState = s.get_state()
	s.move_to(Vector3(8, 0, 50), Vector3.FORWARD)
	assert_ne(s.get_state(), first, "neuer Zustand")
	assert_eq(s.get_motor().get_destination(), Vector3(8, 0, 50), "neues Ziel")
	assert_eq(s.get_motor().arrived.get_connections().size(), 1, "nur der neue Zustand hört zu")
	await wait_until(func() -> bool: return not _moving(s), 20.0)
	assert_almost(s.global_position.x, 8.0, 0.5, "kommt am neuen Ziel an")


func test_arrival_without_cover_goes_idle() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	s.move_to(Vector3(5, 0, 50), Vector3.FORWARD)
	await wait_until(func() -> bool: return not _moving(s), 20.0)
	assert_true(s.get_state() is SoldierIdleState, "ohne Deckung: bereit")
	assert_almost(s.global_position.distance_to(Vector3(5, s.global_position.y, 50)), 0.0, 0.3, "am Ziel")


func test_arrival_with_reserved_cover_occupies_it() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	var cover := sandbox.add_cover(Vector3(5, 0, 50), Vector3.FORWARD)
	s.move_to(cover.global_position, Vector3.FORWARD, cover)
	assert_eq(s.get_cover_reservation().get_reserved(), cover, "reserviert")
	await wait_until(func() -> bool: return not _moving(s), 20.0)
	assert_true(s.get_state() is SoldierInCoverState, "in Deckung")
	assert_eq(s.get_cover_reservation().get_occupied(), cover, "Platz besetzt")
	assert_true(cover.is_held_by(s), "Platz gehört dem Soldaten")


func test_stuck_far_from_cover_releases_reservation() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	var cover := sandbox.add_cover(Vector3(30, 0, 50), Vector3.FORWARD)
	s.move_to(cover.global_position, Vector3.FORWARD, cover)
	await wait_frames(3)
	s.get_motor().stuck.emit(12.0)
	assert_true(s.get_state() is SoldierIdleState, "festgehangen fern vom Ziel: bereit")
	assert_true(cover.is_free(), "Reservierung freigegeben")


func test_stuck_close_to_cover_counts_as_arrival() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	var cover := sandbox.add_cover(Vector3(30, 0, 50), Vector3.FORWARD)
	s.move_to(cover.global_position, Vector3.FORWARD, cover)
	await wait_frames(3)
	s.get_motor().stuck.emit(SoldierMovingState.COVER_REACH - 0.1)
	assert_true(s.get_state() is SoldierInCoverState, "festgehangen knapp vor dem Platz: gilt als angekommen")
	assert_true(cover.is_held_by(s), "Platz besetzt")


func test_death_on_the_march_ignores_late_arrival() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	var cover := sandbox.add_cover(Vector3(30, 0, 50), Vector3.FORWARD)
	s.move_to(cover.global_position, Vector3.FORWARD, cover)
	var state: SoldierMovingState = s.get_state()
	await wait_frames(3)
	kill(s)
	state._on_arrived()
	state._on_stuck(0.1)
	assert_true(s.get_state() is SoldierDeadState, "bleibt gefallen")
	assert_true(cover.is_free(), "Platz des Gefallenen ist frei")


func test_wall_in_the_way_ends_march_without_hanging() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	sandbox.add_wall(Vector3(0, 0, 45), Vector3(40, 3, 1))
	await wait_frames(3)
	s.move_to(Vector3(0, 0, 30), Vector3.FORWARD)
	await wait_until(func() -> bool: return not _moving(s), 40.0)
	assert_false(_moving(s), "Marsch endet (Ankunft oder Festhängen), kein Dauerlauf gegen die Mauer")
	assert_finite(s.global_position, "Position gültig")


# --- Stillstand kurz vor dem Ziel (seit 21.12.2026, Fix "hängen vor belegten Plätzen") -------

func test_stall_constants() -> void:
	assert_almost(SoldierMotor.STALL_TIMEOUT, 6.0, 0.001, "6 s ohne Annäherung")
	assert_almost(SoldierMotor.PROGRESS_STEP, 0.5, 0.001, "Fortschritt ab 0,5 m")
	assert_almost(SoldierMotor.STALL_ARRIVE_DISTANCE, 3.0, 0.001, "als Ankunft nur bis 3 m")
	assert_true(SoldierMotor.STALL_TIMEOUT > SoldierMotor.STUCK_TIMEOUT, "erst greift die Festhäng-Erkennung")


func test_stall_counts_only_time_without_progress() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	var motor := s.get_motor()
	motor.set_destination(Vector3(10, 0, 50))
	assert_false(motor._update_stall(1.0, 10.0), "erste Messung ist Fortschritt")
	assert_false(motor._update_stall(3.0, 9.8), "0,2 m sind kein Fortschritt (3 s)")
	assert_false(motor._update_stall(2.9, 9.7), "5,9 s ohne Fortschritt: noch nicht")
	assert_true(motor._update_stall(0.2, 9.7), "über 6 s: Stillstand")
	assert_false(motor._update_stall(0.1, 9.0), "0,7 m näher: Uhr beginnt neu")
	motor.set_destination(Vector3(20, 0, 50))
	assert_eq(motor._stall_time, 0.0, "neues Ziel setzt die Uhr zurück")
	assert_eq(motor._best_distance, INF, "und die beste Entfernung")
	motor.stop()


func test_two_soldiers_with_the_same_spot_both_arrive() -> void:
	# Zwei Soldaten wollen auf denselben Punkt und weichen einander ständig aus: Ohne
	# Stillstandsregel liefen beide ewig weiter. Nach STALL_TIMEOUT gelten beide als angekommen.
	var a := _idle_soldier(Vector3(-4, 0, 50))
	var b := lone_soldier(Faction.Id.GERMAN, Vector3(4, 0, 50))
	await wait_frames(5)
	var spot := Vector3(0, 0, 44)
	var arrived_a := watch(a.get_motor().arrived)
	var arrived_b := watch(b.get_motor().arrived)
	var stuck_a := watch(a.get_motor().stuck)
	var stuck_b := watch(b.get_motor().stuck)
	a.move_to(spot, Vector3.FORWARD)
	b.move_to(spot, Vector3.FORWARD)
	await wait_seconds(SoldierMotor.STALL_TIMEOUT + 4.0)
	assert_eq(arrived_a.count + arrived_b.count, 2, "beide gelten als angekommen")
	assert_eq(stuck_a.count + stuck_b.count, 0, "keiner meldet Festhängen")
	assert_false(a.get_motor().is_active() or b.get_motor().is_active(), "beide stehen")
	for s: Soldier in [a, b]:
		assert_true(Vector2(s.global_position.x - spot.x, s.global_position.z - spot.z).length() <= SoldierMotor.STALL_ARRIVE_DISTANCE, "nah am Ziel")


func test_far_stall_is_not_an_arrival() -> void:
	var s := _idle_soldier(Vector3(0, 0, 50))
	var motor := s.get_motor()
	motor.set_destination(Vector3(0, 0, 30))
	motor._best_distance = 20.0
	motor._stall_time = SoldierMotor.STALL_TIMEOUT + 1.0
	var arrived := watch(motor.arrived)
	motor.compute_velocity(1.0 / 60.0, 3.0)
	assert_eq(arrived.count, 0, "20 m entfernt: Stillstand ist keine Ankunft (Warteschlange an der Tür)")
	assert_true(motor.is_active(), "läuft weiter")
	motor.stop()
