extends "res://tests/framework/integration_case.gd"
## Integrationstests für den Sanitätstrupp: Ausstattung, Verwundete von selbst
## finden und versorgen, Vorrang der Befehle, Markierung über Verwundeten.
## [method Soldier.treat] und das Verbluten selbst prüft test_wounded_soldiers.


## Laufwege und Versorgung dauern in Spielzeit länger als die übliche Grenze.
func get_timeout_seconds() -> float:
	return 90.0


func _medic_squad(position: Vector3, faction: Faction.Id = Faction.Id.GERMAN, player: bool = false) -> Squad:
	var squad := SquadBuilder.new().named("San").of_faction(faction).player_controlled(player).facing(Vector3.FORWARD) \
		.of_type(SquadTypes.get_type(&"medic")).at(position).build(sandbox)
	squad.execute_fire_mode(true)
	return squad


func _medics(squad: Squad) -> Array[Soldier]:
	return squad.alive_soldiers().filter(func(s: Soldier) -> bool: return s.get_medic() != null)


## Lässt nur [param count] Sanitäter des Trupps übrig und liefert sie.
func _keep_medics(squad: Squad, count: int) -> Array[Soldier]:
	var medics := _medics(squad)
	for s in squad.alive_soldiers():
		if not medics.slice(0, count).has(s):
			kill(s)
	return medics.slice(0, count)


## Wartet höchstens [param seconds], bis [param done] zutrifft.
func _wait_until(done: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if done.call():
			return true
		await wait_frames(1)
	return done.call()


func test_medic_squad_of_both_factions() -> void:
	for faction: Faction.Id in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		var squad := _medic_squad(Vector3(0, 0, 10), faction)
		assert_eq(squad.get_alive_strength(), 4, "vier Mann")
		assert_eq(_medics(squad).size(), 3, "drei Sanitäter")
		for s in squad.alive_soldiers():
			assert_eq([s.get_grenade_count(), s.get_grenadier().get_smoke_count()], [0, 2], "nur Rauchgranaten")
			assert_true(s.get_model().get_uniform().get("medic_band", false), "Armbinde")
		assert_true(squad.has_smoke(), "Trupp hat Rauch")
		squad.free()


func test_medic_heals_and_returns_to_his_post() -> void:
	var medic: Soldier = _keep_medics(_medic_squad(Vector3.ZERO), 1)[0]
	var post := medic.global_position
	var patient := lone_soldier(Faction.Id.GERMAN, Vector3(12, 0, -8))
	await wait_frames(5)
	bring_down(patient)
	assert_true(await _wait_until(patient.is_being_treated, 8.0), "Sanitäter kommt von selbst")
	assert_eq(patient.get_caretaker(), medic, "kümmert sich")
	var left := patient.get_bleed_time_left()
	await wait_seconds(2.0)
	assert_eq(medic.get_stance(), Stance.Id.CROUCH, "kniet")
	assert_eq(patient.get_bleed_time_left(), left, "Blutung steht")
	assert_true(await _wait_until(patient.is_alive, SoldierTreatingState.TREAT_TIME), "steht wieder")
	assert_true(patient.is_wounded(), "leicht verwundet")
	assert_null(patient.get_caretaker(), "kein Patient mehr")
	await wait_seconds(16.0)
	assert_true(medic.global_position.distance_to(post) < 0.6, "zurück auf dem Posten")
	assert_true(medic.get_state() is SoldierIdleState, "steht bereit")


func test_medics_share_the_wounded() -> void:
	var medics := _keep_medics(_medic_squad(Vector3.ZERO), 2)
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(10, 0, -5))
	var b := lone_soldier(Faction.Id.GERMAN, Vector3(12, 0, -5))
	await wait_frames(5)
	bring_down(a)
	bring_down(b)
	await wait_seconds(1.0)
	assert_not_null(a.get_caretaker(), "a versorgt")
	assert_not_null(b.get_caretaker(), "b versorgt")
	assert_ne(a.get_caretaker(), b.get_caretaker(), "jeder nimmt einen anderen")
	# Fällt ein Sanitäter aus, übernimmt der andere.
	kill(a.get_caretaker())
	assert_null(a.get_caretaker(), "wieder frei")
	var both_up := func() -> bool: return a.is_alive() and b.is_alive()
	assert_true(await _wait_until(both_up, 25.0), "der andere versorgt beide")
	assert_eq(medics.filter(func(m: Soldier) -> bool: return m.is_alive()).size(), 1, "Vorbedingung: ein Sanitäter")


func test_medics_ignore_enemies_and_far_wounded() -> void:
	_keep_medics(_medic_squad(Vector3.ZERO), 1)
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(8, 0, -5))
	var far := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, -SoldierMedic.SEARCH_RADIUS - 10.0))
	await wait_frames(5)
	bring_down(enemy)
	bring_down(far)
	await wait_seconds(3.0)
	assert_null(enemy.get_caretaker(), "Gegner nicht")
	assert_null(far.get_caretaker(), "zu weit weg")


func test_orders_come_first() -> void:
	var squad := _medic_squad(Vector3.ZERO)
	var medic: Soldier = _keep_medics(squad, 1)[0]
	var patient := lone_soldier(Faction.Id.GERMAN, Vector3(5, 0, -5))
	await wait_frames(5)
	bring_down(patient)
	assert_true(await _wait_until(patient.is_being_treated, 6.0), "Vorbedingung: versorgt")
	squad.execute_stop()
	assert_null(patient.get_caretaker(), "Halt bricht die Versorgung ab")
	await wait_seconds(3.0)
	assert_null(patient.get_caretaker(), "und er bleibt eine Weile stehen")
	assert_true(await _wait_until(patient.is_being_treated, SoldierMedic.HALT_PAUSE), "danach macht er weiter")
	squad.execute_move(Vector3(-15, 0, 10), Vector3.FORWARD, false)
	assert_null(patient.get_caretaker(), "Marschbefehl bricht ab")
	await wait_seconds(2.0)
	assert_true(medic.is_moving(), "marschiert")
	assert_null(patient.get_caretaker(), "kehrt unterwegs nicht um")
	assert_true(await _wait_until(patient.is_alive, 40.0), "vom neuen Platz aus versorgt er ihn")


func test_patient_killed_during_treatment() -> void:
	var medic: Soldier = _keep_medics(_medic_squad(Vector3.ZERO), 1)[0]
	var patient := lone_soldier(Faction.Id.GERMAN, Vector3(5, 0, -5))
	await wait_frames(5)
	bring_down(patient)
	assert_true(await _wait_until(patient.is_being_treated, 6.0), "Vorbedingung: versorgt")
	kill(patient)
	await wait_seconds(0.5)
	assert_false(medic.get_state() is SoldierTreatingState, "hört auf")
	assert_null(medic.get_medic().get_patient(), "kein Patient")


func test_marker_only_over_own_downed_soldiers() -> void:
	var own := sandbox.spawn_squad("E", Faction.Id.GERMAN, Vector3(0, 0, 30), Vector3.FORWARD, 8, true).alive_soldiers()
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -30))
	var layer := WoundedMarkerLayer.new()
	sandbox.add_child(layer)
	assert_true(layer.get_marked_soldiers().is_empty(), "anfangs keine")
	bring_down(own[0])
	bring_down(enemy)
	wound(own[1])
	kill(own[2])
	assert_eq(layer.get_marked_soldiers(), [own[0]] as Array[Soldier], "nur der eigene schwer Verwundete")
	own[0].treat()
	assert_true(layer.get_marked_soldiers().is_empty(), "nach der Versorgung weg")
	# Der letzte Mann eines Trupps: Der Trupp gilt als aufgerieben, das Zeichen bleibt.
	for s in own.slice(3):
		kill(s)
	kill(own[1])
	bring_down(own[0])
	if own[0].is_downed():
		assert_eq(layer.get_marked_soldiers().size(), 1, "auch beim letzten Mann")
