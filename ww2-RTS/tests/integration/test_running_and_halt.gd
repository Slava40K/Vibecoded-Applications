extends "res://tests/integration/qa_scene_case.gd"
## Integrationstests für Rennen (MoveCommand mit run, Soldier.is_running, RUN_SPEED) und
## Halt (StopCommand, Soldier.halt, Squad.execute_stop).
##
## Spezifikation (HANDOFF.md „Rennen und Icons“; docs/ARCHITEKTUR.md „Rennen“, „Halt“):
## Rennende sind aufrecht, 4,5 m/s schnell (Gehen stehend 3,0 m/s) und schießen unterwegs
## nicht; bei Ankunft endet das Rennen. order_issued kennt die Befehlsarten run und stop.
## Halt: Marsch abbrechen, nur reservierte Deckung freigeben.

var squad: Squad
var runner: Soldier


func get_timeout_seconds() -> float:
	return 60.0


func before_each() -> void:
	await super()
	blind_vision()
	runner = german(Vector3(0, 0, 90))
	squad = runner.get_squad()
	await wait_frames(3)


## Lässt den Läufer nach Norden marschieren (150 m, ohne Deckungssuche).
func _go(run: bool, target: Vector3 = Vector3(0, 0, -60)) -> void:
	squad.execute_member_move(runner, target, Vector3.FORWARD, false, run)


## Mittlere Geschwindigkeit des Läufers über [param seconds] in m/s (waagerecht).
func _measure_speed(seconds: float = 2.0) -> float:
	await wait_seconds(0.5)  # anlaufen und ausrichten
	var start := runner.global_position
	await wait_seconds(seconds)
	var moved := runner.global_position - start
	moved.y = 0.0
	return moved.length() / seconds


# ---------------------------------------------------------------- Geschwindigkeit

func test_speed_constants() -> void:
	assert_eq(Soldier.RUN_SPEED, 4.5, "Rennen 4,5 m/s")
	assert_eq(Stance.speed_of(Stance.Id.STAND), 3.0, "Gehen stehend 3,0 m/s")
	assert_true(Soldier.RUN_SPEED > Stance.speed_of(Stance.Id.STAND), "Rennen ist schneller als Gehen")


func test_running_soldier_moves_at_4_5_m_per_s() -> void:
	_go(true)
	assert_true(runner.is_running(), "rennt sofort nach dem Befehl")
	var speed := await _measure_speed()
	assert_almost(speed, 4.5, 0.1, "gemessene Geschwindigkeit beim Rennen")
	assert_almost(Vector2(runner.get_real_velocity().x, runner.get_real_velocity().z).length(), 4.5, 0.1, "Momentangeschwindigkeit")
	assert_true(runner.is_running(), "rennt unterwegs weiter")


func test_walking_soldier_moves_at_3_m_per_s() -> void:
	_go(false)
	assert_false(runner.is_running(), "Gehen ist kein Rennen")
	var speed := await _measure_speed()
	assert_almost(speed, 3.0, 0.1, "gemessene Geschwindigkeit beim Gehen")
	assert_false(runner.is_running(), "auch unterwegs nicht")


func test_max_speed_while_running_ignores_stance() -> void:
	assert_almost(runner.get_max_speed(Stance.Id.STAND), 3.0, 0.001, "stehend gehen 3,0")
	assert_almost(runner.get_max_speed(Stance.Id.CROUCH), 1.6, 0.001, "hockend gehen 1,6")
	assert_almost(runner.get_max_speed(Stance.Id.PRONE), 0.6, 0.001, "kriechen 0,6")
	_go(true)
	for stance: Stance.Id in [Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
		assert_almost(runner.get_max_speed(stance), 4.5, 0.001, "beim Rennen 4,5 unabhängig von der Haltung (%d)" % stance)


func test_wounded_soldier_runs_slower() -> void:
	wound(runner)
	assert_true(runner.is_wounded(), "Vorbedingung: verwundet")
	_go(true)
	var speed := await _measure_speed()
	assert_almost(speed, 4.5 * Soldier.WOUNDED_SPEED_FACTOR, 0.1, "Verwundete rennen langsamer (× 0,6)")
	assert_true(speed > 1.0, "aber sie kommen voran")


# ---------------------------------------------------------------- Haltung

func test_running_soldier_is_upright_despite_crouch_order() -> void:
	await set_stance(runner, Stance.Id.CROUCH)
	_go(true)
	await wait_seconds(0.5)
	assert_eq(runner.get_stance(), Stance.Id.STAND, "Rennende sind aufrecht")
	var speed := await _measure_speed(1.0)
	assert_almost(speed, 4.5, 0.1, "und rennen mit 4,5 m/s statt hockend 1,6 m/s")


func test_running_soldier_is_upright_despite_prone_order() -> void:
	await set_stance(runner, Stance.Id.PRONE)
	_go(true)
	await wait_seconds(0.5)
	assert_eq(runner.get_stance(), Stance.Id.STAND, "auch aus dem Liegen: aufrecht")


func test_stance_order_returns_after_arrival() -> void:
	await set_stance(runner, Stance.Id.CROUCH)
	_go(true, Vector3(0, 0, 75))  # 15 m
	var arrived := await wait_until(func() -> bool: return not runner.is_moving(), 10.0)
	assert_true(arrived, "kommt an")
	await wait_frames(3)
	assert_false(runner.is_running(), "bei Ankunft endet das Rennen")
	assert_eq(runner.get_stance(), Stance.Id.CROUCH, "die befohlene Haltung gilt wieder")
	assert_true(runner.global_position.distance_to(Vector3(0, 0, 75)) < 0.5, "am Ziel")


func test_walking_keeps_stance_order() -> void:
	await set_stance(runner, Stance.Id.CROUCH)
	_go(false)
	await wait_seconds(0.5)
	assert_eq(runner.get_stance(), Stance.Id.CROUCH, "beim Gehen bleibt die befohlene Haltung")
	var speed := await _measure_speed(1.0)
	assert_almost(speed, 1.6, 0.1, "hockend 1,6 m/s")


# ---------------------------------------------------------------- Ende des Rennens

func test_running_ends_on_arrival() -> void:
	_go(true, Vector3(0, 0, 70))  # 20 m
	var seen_running := false
	var arrived := false
	for i in 600:
		await get_tree().physics_frame
		if runner.is_running():
			seen_running = true
		if not runner.is_moving():
			arrived = true
			break
	assert_true(seen_running, "unterwegs gerannt")
	assert_true(arrived, "angekommen")
	assert_false(runner.is_running(), "nach der Ankunft kein Rennen mehr")
	assert_almost(runner.get_max_speed(Stance.Id.STAND), 3.0, 0.001, "Höchsttempo wieder 3,0")


func test_walk_order_replaces_running() -> void:
	_go(true)
	await wait_seconds(0.5)
	_go(false)
	assert_false(runner.is_running(), "neuer Gehbefehl beendet das Rennen")
	var speed := await _measure_speed(1.0)
	assert_almost(speed, 3.0, 0.1, "geht mit 3,0 m/s weiter")


func test_run_order_replaces_walking() -> void:
	_go(false)
	await wait_seconds(0.5)
	_go(true)
	assert_true(runner.is_running(), "Rennbefehl auf denselben Weg: rennt")
	var speed := await _measure_speed(1.0)
	assert_almost(speed, 4.5, 0.1, "rennt mit 4,5 m/s weiter")


func test_death_ends_running() -> void:
	_go(true)
	await wait_seconds(0.5)
	kill(runner)
	assert_false(runner.is_running(), "ein Gefallener rennt nicht")
	var position := runner.global_position
	await wait_seconds(1.0)
	assert_true(runner.global_position.distance_to(position) < 0.5, "und bleibt liegen")


func test_dead_soldier_ignores_run_order() -> void:
	kill(runner)
	runner.move_to(Vector3(0, 0, 0), Vector3.FORWARD, null, true)
	assert_false(runner.is_running(), "Gefallener nimmt keinen Rennbefehl an")
	assert_false(runner.is_moving(), "und marschiert nicht")


# ---------------------------------------------------------------- Rennen und Kampf

func test_running_soldier_does_not_shoot() -> void:
	VisionService.set_detection_model(RealisticDetection.new())
	var shooter := lone_soldier(Faction.Id.GERMAN, Vector3(-40, 0, 60), Vector3.FORWARD, 2, false)  # Feuer frei
	var enemy := soviet(Vector3(0, 0, 0))  # steht offen, rund 70 m entfernt
	var shots := watch(GameEvents.shot_fired)
	shooter.get_squad().execute_member_move(shooter, Vector3(40, 0, 60), Vector3.FORWARD, false, true)
	var targeted_while_running := false
	var known_while_running := false
	while shooter.is_running():
		await get_tree().physics_frame
		if shooter.is_running() and shooter.get_combat().get_target() != null:
			targeted_while_running = true
		if sees(shooter, enemy):
			known_while_running = true
	assert_true(known_while_running, "Vorbedingung: der Gegner war unterwegs entdeckt")
	assert_false(targeted_while_running, "Rennende bekämpfen kein Ziel")
	assert_eq(shots["count"], 0, "und schießen unterwegs nicht")
	var engaged := await wait_until(func() -> bool: return shooter.get_combat().get_target() == enemy, 2.0)
	assert_true(engaged, "nach der Ankunft nimmt er das Ziel auf")


# ---------------------------------------------------------------- Befehle und Meldungen

func test_squad_run_order_makes_everyone_run() -> void:
	var full := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(60, 0, 90), Vector3.FORWARD, 8, true)
	var issued := watch(GameEvents.order_issued)
	var invoker := CommandInvoker.new()
	invoker.execute(MoveCommand.new(Vector3(60, 0, 0), Vector3.FORWARD, false, true), full.as_order_receiver())
	assert_eq(issued["count"], 1, "eine Meldung")
	if issued["count"] == 1:
		assert_eq(issued["args"][0], [&"run", Faction.Id.GERMAN, Vector3(60, 0, 0)], "order_issued mit run am Ziel")
	for soldier in full.alive_soldiers():
		assert_true(soldier.is_running(), "%s rennt" % soldier.name)
	await wait_seconds(1.0)
	for soldier in full.alive_soldiers():
		assert_eq(soldier.get_stance(), Stance.Id.STAND, "%s ist aufrecht" % soldier.name)
	invoker.execute(MoveCommand.new(Vector3(60, 0, 0), Vector3.FORWARD, false, false), full.as_order_receiver())
	assert_eq(issued["args"][1][0], &"move", "Gehen meldet move")
	for soldier in full.alive_soldiers():
		assert_false(soldier.is_running(), "%s geht wieder" % soldier.name)


func test_running_into_cover_occupies_it() -> void:
	var cover := sandbox.add_cover(Vector3(0, 0, 70), Vector3.FORWARD)
	squad.execute_member_move(runner, Vector3(0, 0, 71), Vector3.FORWARD, true, true)
	assert_true(runner.is_running(), "rennt zur Deckung")
	var arrived := await wait_until(func() -> bool: return runner.get_current_cover() == cover, 10.0)
	assert_true(arrived, "bezieht die Deckung")
	assert_false(runner.is_running(), "in Deckung rennt er nicht mehr")
	await wait_frames(3)
	assert_eq(runner.get_stance(), Stance.Id.CROUCH, "und hockt hinter niedriger Deckung")


# ---------------------------------------------------------------- Halt

func test_halt_stops_march() -> void:
	_go(false)
	await wait_seconds(1.0)
	runner.halt()
	assert_false(runner.is_moving(), "nach Halt nicht mehr unterwegs")
	assert_eq(runner.get_state().get_state_name(), "Bereit", "Zustand Bereit")
	assert_false(runner.get_motor().is_active(), "Antrieb aus")
	var position := runner.global_position
	await wait_seconds(1.0)
	assert_true(runner.global_position.distance_to(position) < 0.3, "bleibt stehen (%.2f m)" % runner.global_position.distance_to(position))


func test_halt_ends_running() -> void:
	_go(true)
	await wait_seconds(1.0)
	runner.halt()
	assert_false(runner.is_running(), "Halt beendet das Rennen")
	assert_false(runner.is_moving(), "und den Marsch")


func test_halt_releases_reserved_cover() -> void:
	var cover := sandbox.add_cover(Vector3(0, 0, 20), Vector3.FORWARD)
	squad.execute_member_move(runner, Vector3(0, 0, 21), Vector3.FORWARD, true, false)
	assert_eq(runner.get_cover_reservation().get_reserved(), cover, "Vorbedingung: Deckung reserviert")
	assert_false(cover.is_free(), "Vorbedingung: Platz belegt")
	await wait_seconds(0.5)
	runner.halt()
	assert_null(runner.get_cover_reservation().get_reserved(), "Reservierung aufgehoben")
	assert_true(cover.is_free(), "Platz wieder frei")


func test_halt_keeps_occupied_cover() -> void:
	var cover := sandbox.add_cover(Vector3(0, 0, 90), Vector3.FORWARD)
	put_in_cover(runner, cover)
	await wait_frames(2)
	runner.halt()
	assert_eq(runner.get_current_cover(), cover, "bezogene Deckung bleibt besetzt")
	assert_false(cover.is_free(), "Platz bleibt belegt")
	assert_eq(runner.get_state().get_state_name(), "In Deckung", "Zustand unverändert")


func test_halt_when_idle_or_dead_does_nothing() -> void:
	var state := runner.get_state()
	runner.halt()
	assert_eq(runner.get_state(), state, "Halt im Stand ändert den Zustand nicht")
	kill(runner)
	var dead_state := runner.get_state()
	runner.halt()
	assert_false(runner.is_alive(), "Halt für Gefallene ohne Fehler")
	assert_eq(runner.get_state(), dead_state, "Halt für Gefallene ändert den Zustand nicht")


func test_squad_stop_halts_all_attached() -> void:
	var full := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(60, 0, 90), Vector3.FORWARD, 8, true)
	full.execute_move(Vector3(60, 0, 0), Vector3.FORWARD, false, true)
	await wait_seconds(1.0)
	var issued := watch(GameEvents.order_issued)
	var invoker := CommandInvoker.new()
	var center := full.get_center()
	invoker.execute(StopCommand.new(), full.as_order_receiver())
	assert_eq(issued["count"], 1, "eine Meldung")
	if issued["count"] == 1:
		assert_eq(issued["args"][0][0], &"stop", "order_issued mit stop")
		assert_eq(issued["args"][0][1], Faction.Id.GERMAN, "Partei")
		assert_almost(issued["args"][0][2], center, 0.01, "Ort = Mitte des Trupps")
	for soldier in full.alive_soldiers():
		assert_false(soldier.is_moving(), "%s steht" % soldier.name)
		assert_false(soldier.is_running(), "%s rennt nicht mehr" % soldier.name)
	var positions := {}
	for soldier in full.alive_soldiers():
		positions[soldier] = soldier.global_position
	await wait_seconds(1.0)
	for soldier in full.alive_soldiers():
		assert_true(soldier.global_position.distance_to(positions[soldier]) < 0.3, "%s bleibt stehen" % soldier.name)
	assert_true(invoker.get_history().back() is StopCommand, "StopCommand im Protokoll")
