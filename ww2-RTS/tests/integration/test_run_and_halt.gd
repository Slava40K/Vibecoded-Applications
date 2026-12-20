extends "res://tests/framework/integration_case.gd"
## Block C: Rennen und Halt.
## Spezifikation: docs/ARCHITEKTUR.md, „Rennen" und „Halt".

## Modell-Attrappe, die die Aufrufe der Hooks mitschreibt.
class RecordingModel extends SoldierModel:
	var running_calls: Array[bool] = []
	var aiming_calls: Array[bool] = []
	var reloads: int = 0
	var poses: int = 0

	func update_pose(_stance: int, _speed: float, _delta: float) -> void:
		poses += 1

	func set_running(on: bool) -> void:
		running_calls.append(on)

	func set_aiming(on: bool) -> void:
		aiming_calls.append(on)

	func play_reload() -> void:
		reloads += 1

	func play_fire() -> void:
		pass

	func get_muzzle_position() -> Vector3:
		return global_position + Vector3.UP * 1.4


func _moving(soldier: Soldier) -> bool:
	return soldier.get_state() is SoldierMovingState


func _speed(soldier: Soldier) -> float:
	return Vector2(soldier.velocity.x, soldier.velocity.z).length()


## Ersetzt das Modell des Soldaten durch die mitschreibende Attrappe.
func _swap_model(soldier: Soldier) -> RecordingModel:
	var old: SoldierModel = soldier._model
	soldier.remove_child(old)
	old.free()
	var model := RecordingModel.new()
	soldier._model = model
	soldier.add_child(model)
	return model


# --- Rennen ----------------------------------------------------------------

func test_run_speed_constant() -> void:
	assert_almost(Soldier.RUN_SPEED, 4.5, 0.001, "Rennen: 4,5 m/s")
	assert_almost(Stance.speed_of(Stance.Id.STAND), 3.0, 0.001, "Gehen stehend: 3,0 m/s")


func test_move_command_run_kind_and_describe() -> void:
	var run := MoveCommand.new(Vector3(1, 0, 2), Vector3.FORWARD, true, true)
	var walk := MoveCommand.new(Vector3(1, 0, 2))
	assert_eq(run.get_order_kind(), &"run", "Befehlsart run")
	assert_eq(walk.get_order_kind(), &"move", "Befehlsart move")
	assert_true(run.run, "Eigenschaft run")
	assert_false(walk.run, "Standard: gehen")
	assert_true(run.describe().begins_with("Rennen"), "Beschreibung nennt Rennen")
	assert_true(walk.describe().begins_with("Bewegen"), "Beschreibung nennt Bewegen")


func test_running_soldier_moves_at_4_5() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	s.move_to(Vector3(0, 0, 0), Vector3.FORWARD, null, true)
	assert_true(s.is_running(), "rennt")
	await wait_seconds(1.5)
	assert_almost(_speed(s), 4.5, 0.15, "Geschwindigkeit beim Rennen")
	assert_almost(s.get_max_speed(Stance.Id.PRONE), 4.5, 0.001, "Rennen gilt unabhängig von der Haltung")


func test_walking_soldier_moves_at_3_0() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	s.move_to(Vector3(0, 0, 0), Vector3.FORWARD)
	assert_false(s.is_running(), "geht")
	await wait_seconds(1.5)
	assert_almost(_speed(s), 3.0, 0.15, "Geschwindigkeit beim Gehen")


func test_running_covers_distance_faster() -> void:
	var runner := lone_soldier(Faction.Id.GERMAN, Vector3(-20, 0, 100))
	var walker := lone_soldier(Faction.Id.GERMAN, Vector3(20, 0, 100))
	runner.move_to(Vector3(-20, 0, 0), Vector3.FORWARD, null, true)
	walker.move_to(Vector3(20, 0, 0), Vector3.FORWARD)
	await wait_seconds(6.0)
	var run_dist := 100.0 - runner.global_position.z
	var walk_dist := 100.0 - walker.global_position.z
	assert_almost(run_dist, 27.0, 1.5, "6 s rennen ≈ 27 m")
	assert_almost(walk_dist, 18.0, 1.5, "6 s gehen ≈ 18 m")


func test_wounded_runs_slower() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	wound(s)
	s.move_to(Vector3(0, 0, 0), Vector3.FORWARD, null, true)
	await wait_seconds(1.5)
	assert_almost(_speed(s), 4.5 * Soldier.WOUNDED_SPEED_FACTOR, 0.15, "verwundet: 4,5 × 0,6 m/s")
	assert_true(_speed(s) < 4.0, "deutlich langsamer als unverwundet")


func test_running_is_upright_and_override_rests() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	await set_stance(s, Stance.Id.PRONE)
	assert_eq(s.get_stance(), Stance.Id.PRONE, "Vorbedingung: liegt")
	s.move_to(Vector3(0, 0, 85), Vector3.FORWARD, null, true)
	await wait_seconds(1.0)
	assert_eq(s.get_stance(), Stance.Id.STAND, "rennt aufrecht trotz Vorgabe „Liegen“")
	await wait_until(func() -> bool: return not _moving(s), 20.0)
	await wait_frames(3)
	assert_eq(s.get_stance(), Stance.Id.PRONE, "nach der Ankunft gilt die Vorgabe wieder")


func test_running_ends_on_arrival() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	s.move_to(Vector3(0, 0, 90), Vector3.FORWARD, null, true)
	await wait_until(func() -> bool: return not _moving(s), 20.0)
	assert_false(s.is_running(), "Rennen endet bei Ankunft")
	assert_almost(s.global_position.z, 90.0, 0.5, "am Ziel")
	s.move_to(Vector3(0, 0, 80), Vector3.FORWARD)
	assert_false(s.is_running(), "der nächste Marsch ist wieder Gehen")


func test_running_ends_in_cover() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var cover := sandbox.add_cover(Vector3(0, 0, 90), Vector3.FORWARD)
	s.move_to(cover.global_position, Vector3.FORWARD, cover, true)
	await wait_until(func() -> bool: return not _moving(s), 20.0)
	assert_false(s.is_running(), "Rennen endet in der Deckung")
	assert_true(s.get_state() is SoldierInCoverState, "Deckung bezogen")


func test_running_ends_on_death_and_halt() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	s.move_to(Vector3(0, 0, 0), Vector3.FORWARD, null, true)
	await wait_frames(10)
	s.halt()
	assert_false(s.is_running(), "Halt beendet das Rennen")
	s.move_to(Vector3(0, 0, 0), Vector3.FORWARD, null, true)
	kill(s)
	assert_false(s.is_running(), "ein Gefallener rennt nicht")


func test_runner_does_not_shoot_until_arrival() -> void:
	# Runde 6: Schießen in Bewegung hängt seit 20.12. von der Waffengattung ab
	# (Weapons.MOVING_FIRE). Gewehre und MPs dürfen auch im Rennen schießen, das MG nie.
	# Der Test nimmt deshalb den MG-Schützen (Rolle 1).
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 60), Vector3.FORWARD, 1, false)
	assert_false(s.get_weapon().can_fire_moving(true), "Vorbedingung: MG schießt im Rennen nicht")
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	var shots := watch(s.get_combat().fired)
	s.move_to(Vector3(40, 0, 60), Vector3.FORWARD, null, true)
	while _moving(s):
		reveal_to(s, enemy)
		await wait_frames(1)
	assert_eq(shots.count, 0, "MG: im Rennen fällt kein Schuss")
	await wait_until(func() -> bool: return shots.count > 0, 10.0)
	assert_true(shots.count > 0, "nach der Ankunft wird wieder geschossen")


func test_walker_shoots_on_the_move() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 60), Vector3.FORWARD, 2, false)
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	reveal_to(s, enemy)
	var shots := watch(s.get_combat().fired)
	s.move_to(Vector3(60, 0, 60), Vector3.FORWARD)
	await wait_until(func() -> bool: return shots.count > 0 or not _moving(s), 25.0)
	assert_true(shots.count > 0 and _moving(s), "Gegenprobe: im Gehen wird geschossen")


func test_squad_run_makes_all_attached_run() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	await wait_frames(2)
	var single: Soldier = squad.alive_soldiers()[0]
	squad.set_member_detached(single, true)
	squad.execute_move(Vector3(0, 0, 40), Vector3.FORWARD, false, true)
	for s in squad.attached_soldiers():
		assert_true(s.is_running(), "Truppmitglied rennt")
	assert_false(single.is_running(), "der Eigenständige nicht")
	squad.execute_move(Vector3(0, 0, 40), Vector3.FORWARD, false)
	for s in squad.attached_soldiers():
		assert_false(s.is_running(), "neuer Gehbefehl hebt das Rennen auf")


func test_squad_run_into_cover() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	for x in [-7, -5, -3, -1, 1, 3, 5, 7]:
		sandbox.add_cover(Vector3(x, 0, 80), Vector3.FORWARD)
	await wait_frames(2)
	squad.execute_move(Vector3(0, 0, 80), Vector3.FORWARD, true, true)
	for s in squad.alive_soldiers():
		assert_true(s.is_running(), "rennt in die Deckung")
	await wait_until(func() -> bool:
		return squad.alive_soldiers().all(func(s: Soldier) -> bool: return not _moving(s)), 30.0)
	for s in squad.alive_soldiers():
		assert_true(s.get_state() is SoldierInCoverState, "Deckung bezogen")
		assert_false(s.is_running(), "Rennen beendet")


# --- Halt --------------------------------------------------------------------

func test_halt_stops_march() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	s.move_to(Vector3(0, 0, 0), Vector3.FORWARD)
	await wait_seconds(1.0)
	s.halt()
	assert_true(s.get_state() is SoldierIdleState, "Zustand: bereit")
	assert_false(s.get_motor().is_active(), "Motor steht")
	var pos := s.global_position
	await wait_seconds(1.0)
	assert_almost(s.global_position.distance_to(pos), 0.0, 0.05, "bewegt sich nicht mehr")
	assert_true(s.global_position.z > 90.0, "weit vor dem Ziel stehen geblieben")


func test_halt_releases_reserved_cover() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var cover := sandbox.add_cover(Vector3(0, 0, 40), Vector3.FORWARD)
	s.move_to(cover.global_position, Vector3.FORWARD, cover)
	await wait_frames(10)
	assert_false(cover.is_free(), "Vorbedingung: Platz ist reserviert")
	s.halt()
	assert_true(cover.is_free(), "Halt gibt den reservierten Platz frei")
	assert_null(s.get_cover_reservation().get_reserved(), "keine Reservierung mehr")
	assert_null(s.get_current_cover(), "keine Deckung")


func test_halt_keeps_occupied_cover() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var cover := sandbox.add_cover(Vector3(0, 0, 100), Vector3.FORWARD)
	await put_in_cover(s, cover)
	assert_eq(s.get_current_cover(), cover, "Vorbedingung: in Deckung")
	s.halt()
	assert_eq(s.get_current_cover(), cover, "besetzte Deckung bleibt")
	assert_true(s.get_state() is SoldierInCoverState, "Zustand unverändert")
	assert_false(cover.is_free(), "Platz bleibt belegt")


func test_halt_when_idle_or_dead_does_nothing() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var before := s.get_state()
	s.halt()
	assert_eq(s.get_state(), before, "Halt im Stand ändert nichts")
	kill(s)
	s.halt()
	assert_true(s.get_state() is SoldierDeadState, "Halt bei Gefallenen ändert nichts")


func test_stop_command_halts_squad() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	await wait_frames(2)
	var invoker := CommandInvoker.new()
	invoker.execute(MoveCommand.new(Vector3(0, 0, 0), Vector3.FORWARD, false), squad.as_order_receiver())
	await wait_seconds(1.0)
	invoker.execute(StopCommand.new(), squad.as_order_receiver())
	for s in squad.alive_soldiers():
		assert_false(_moving(s), "nach Halt steht jeder")
	assert_true(squad.get_center().z > 90.0, "der Trupp steht weit vor dem Ziel")
	assert_eq(invoker.get_history().size(), 2, "beide Befehle im Verlauf")


func test_stop_command_frees_reserved_covers_of_squad() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	var covers: Array[CoverPoint] = []
	for x in [-7, -5, -3, -1, 1, 3, 5, 7]:
		covers.append(sandbox.add_cover(Vector3(x, 0, 30), Vector3.FORWARD))
	await wait_frames(2)
	squad.execute_move(Vector3(0, 0, 30), Vector3.FORWARD, true)
	await wait_frames(5)
	assert_true(covers.all(func(c: CoverPoint) -> bool: return not c.is_free()), "Vorbedingung: alle reserviert")
	squad.execute_stop()
	assert_true(covers.all(func(c: CoverPoint) -> bool: return c.is_free()), "Halt gibt alle Plätze frei")


# --- GameEvents.order_issued -------------------------------------------------

func test_order_issued_reports_run_stop_rejoin() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	await wait_frames(2)
	var w := watch(GameEvents.order_issued)
	var invoker := CommandInvoker.new()
	var receiver := squad.as_order_receiver()
	invoker.execute(MoveCommand.new(Vector3(5, 0, 50), Vector3.FORWARD, false, true), receiver)
	invoker.execute(StopCommand.new(), receiver)
	invoker.execute(RejoinCommand.new(), receiver)
	assert_eq(w.count, 3, "drei Meldungen")
	assert_eq(w.args[0][0], &"run", "Rennen meldet run")
	assert_eq(w.args[0][1], Faction.Id.GERMAN, "Partei")
	assert_almost((w.args[0][2] as Vector3).distance_to(Vector3(5, 0, 50)), 0.0, 0.01, "Ort = Ziel")
	assert_eq(w.args[1][0], &"stop", "Halt meldet stop")
	assert_eq(w.args[2][0], &"rejoin", "Eingliedern meldet rejoin")
	assert_finite(w.args[1][2], "Ort von stop ist gültig")
	assert_finite(w.args[2][2], "Ort von rejoin ist gültig")


func test_order_issued_for_single_soldier() -> void:
	var s := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 100))
	var w := watch(GameEvents.order_issued)
	CommandInvoker.new().execute(StopCommand.new(), SoldierOrderAdapter.new(s))
	assert_eq(w.count, 1, "eine Meldung")
	assert_eq(w.args[0][0], &"stop", "stop")
	assert_eq(w.args[0][1], Faction.Id.SOVIET, "Partei des Soldaten")


# --- Modell-Hooks ------------------------------------------------------------

func test_model_gets_set_running_only_while_running() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var model := _swap_model(s)
	await wait_frames(3)
	assert_true(model.poses > 0, "update_pose wird jeden Schritt aufgerufen")
	assert_false(model.running_calls.has(true), "im Stand: set_running(false)")
	s.move_to(Vector3(0, 0, 92), Vector3.FORWARD, null, true)
	await wait_seconds(0.5)
	assert_eq(model.running_calls[-1], true, "im Rennen: set_running(true)")
	await wait_until(func() -> bool: return not _moving(s), 20.0)
	await wait_frames(3)
	assert_eq(model.running_calls[-1], false, "nach Ankunft: set_running(false)")
	model.running_calls.clear()
	s.move_to(Vector3(0, 0, 85), Vector3.FORWARD)
	await wait_seconds(0.5)
	assert_false(model.running_calls.has(true), "im Gehen nie set_running(true)")


func test_model_gets_set_aiming_with_target() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 40), Vector3.FORWARD, 2, false)
	var model := _swap_model(s)
	await wait_frames(3)
	assert_eq(model.aiming_calls[-1], false, "ohne Ziel: set_aiming(false)")
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	reveal_to(s, enemy)
	await wait_until(func() -> bool: return s.get_combat().get_target() != null, 5.0)
	await wait_frames(2)
	assert_eq(model.aiming_calls[-1], true, "mit Ziel: set_aiming(true)")


func test_model_gets_play_reload() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 40), Vector3.FORWARD, 2, false)
	var model := _swap_model(s)
	s.get_combat().get_weapon_handler().reload_started.emit()
	assert_eq(model.reloads, 1, "Nachladen ruft play_reload am Modell")


func test_missing_model_method_is_ignored() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 40))
	s._call_model(&"diese_methode_gibt_es_nicht", [1, 2])
	s._call_model(&"noch_eine_ohne_argumente")
	await wait_frames(2)
	assert_true(s.is_alive(), "fehlende Modell-Methode löst keinen Fehler aus")
