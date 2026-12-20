extends "res://tests/framework/integration_case.gd"
## Integrationstests für Squad, SquadOrderAdapter, SelectionModel und SlotAssignment.


func get_timeout_seconds() -> float:
	return 60.0


func test_build_squad_contents() -> void:
	var squad := sandbox.spawn_squad("1. Trupp", Faction.Id.GERMAN, Vector3(0, 0, 50), Vector3.FORWARD, 10, true)
	assert_eq(squad.get_total_strength(), 10, "10 Soldaten")
	assert_has(SquadRegistry.get_player_squads(), squad, "als Spieler-Trupp angemeldet")
	var soldiers := squad.alive_soldiers()
	assert_eq(soldiers[0].get_weapon().id, &"mp40", "Truppführer MP 40")
	assert_eq(soldiers[1].get_weapon().id, &"mg34", "MG 34")
	for i in range(2, 10):
		assert_eq(soldiers[i].get_weapon().id, &"kar98k", "Schütze %d" % i)
	for s in soldiers:
		assert_eq(s.get_squad(), squad, "Rückverweis")
		assert_true((-s.global_basis.z).dot(Vector3.FORWARD) > 0.99, "schaut zum Feind")
	assert_almost(squad.get_center(), Vector3(0, 0, 50 + 2.5 / 2.0), 0.3, "Mitte ≈ Startpunkt")


func test_move_in_open_field() -> void:
	var squad := sandbox.spawn_squad("T", Faction.Id.GERMAN, Vector3(0, 0, 50), Vector3.FORWARD, 10)
	squad.execute_move(Vector3(20, 0, 20), Vector3.FORWARD, true)
	var ok := await wait_until(func() -> bool:
		return squad.alive_soldiers().all(func(s: Soldier) -> bool: return s.get_state() is SoldierIdleState), 30.0)
	assert_true(ok, "alle angekommen")
	var spots := {}
	for s in squad.alive_soldiers():
		spots[Vector2i(roundi(s.global_position.x), roundi(s.global_position.z))] = true
	assert_eq(spots.size(), 10, "10 verschiedene Plätze")
	assert_true(squad.get_center().distance_to(Vector3(20, 0, 21.25)) < 1.5, "Mitte am Ziel")


func test_move_takes_cover_and_resets_stance_override() -> void:
	var squad := sandbox.spawn_squad("T", Faction.Id.GERMAN, Vector3(0, 0, 40), Vector3.FORWARD, 8)
	var covers: Array[CoverPoint] = []
	for i in 4:
		covers.append(sandbox.add_cover(Vector3(-6 + i * 4, 0, 0), Vector3.FORWARD, 0.7))
	squad.execute_stance(Stance.Id.PRONE)
	squad.execute_move(Vector3(0, 0, 2), Vector3.FORWARD, true)
	for s in squad.alive_soldiers():
		assert_false(s.get_posture().has_override(), "Haltungsbefehl aufgehoben (Deckungsbefehl)")
	var ok := await wait_until(func() -> bool:
		return squad.alive_soldiers().all(func(s: Soldier) -> bool: return not s.is_moving()), 40.0)
	assert_true(ok, "alle angekommen")
	var in_cover := 0
	for s in squad.alive_soldiers():
		if s.get_state() is SoldierInCoverState:
			in_cover += 1
			assert_true(s.get_current_cover().is_held_by(s), "Deckung gehört dem Soldaten")
	assert_eq(in_cover, 4, "4 Deckungspunkte besetzt")
	for c in covers:
		assert_false(c.is_free(), "Punkt belegt")


func test_move_without_cover_flag() -> void:
	var squad := sandbox.spawn_squad("T", Faction.Id.GERMAN, Vector3(0, 0, 30), Vector3.FORWARD, 8)
	var cover := sandbox.add_cover(Vector3(0, 0, 0), Vector3.FORWARD)
	squad.execute_stance(Stance.Id.PRONE)
	squad.execute_move(Vector3(0, 0, 0), Vector3.FORWARD, false)
	assert_true(cover.is_free(), "Alt+Rechtsklick: keine Deckung")
	assert_true(squad.alive_soldiers()[0].get_posture().has_override(), "Haltungsbefehl bleibt")


func test_new_move_releases_old_cover() -> void:
	var squad := sandbox.spawn_squad("T", Faction.Id.GERMAN, Vector3(0, 0, 10), Vector3.FORWARD, 8)
	var cover := sandbox.add_cover(Vector3(0, 0, 0), Vector3.FORWARD)
	squad.execute_move(Vector3(0, 0, 0), Vector3.FORWARD, true)
	await wait_seconds(8.0)
	assert_false(cover.is_free(), "besetzt")
	squad.execute_move(Vector3(80, 0, 80), Vector3.FORWARD, true)
	assert_true(cover.is_free(), "sofort freigegeben beim neuen Befehl")


func test_two_squads_never_share_cover() -> void:
	var a := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3(-20, 0, 30), Vector3.FORWARD, 8)
	var b := sandbox.spawn_squad("B", Faction.Id.GERMAN, Vector3(20, 0, 30), Vector3.FORWARD, 8)
	for i in 10:
		sandbox.add_cover(Vector3(-9 + i * 2, 0, 0), Vector3.FORWARD)
	a.execute_move(Vector3(0, 0, 0), Vector3.FORWARD, true)
	b.execute_move(Vector3(0, 0, 0), Vector3.FORWARD, true)
	await wait_seconds(20.0)
	var holders := {}
	for s in a.alive_soldiers() + b.alive_soldiers():
		var c := s.get_current_cover()
		if c:
			assert_false(holders.has(c), "Deckung doppelt belegt")
			holders[c] = s
			assert_true(c.is_held_by(s), "Besitz stimmt")
	assert_eq(holders.size(), 10, "alle 10 Punkte verteilt")


func test_orders_to_wiped_out_squad_are_safe() -> void:
	var squad := sandbox.spawn_squad("T", Faction.Id.GERMAN, Vector3(0, 0, 10), Vector3.FORWARD, 8)
	for s in squad.alive_soldiers():
		kill(s)
	var inv := CommandInvoker.new()
	var issued := watch(GameEvents.order_issued)
	var recv := squad.as_order_receiver()
	assert_true(recv.is_empty(), "Empfänger leer")
	for cmd: UnitCommand in [MoveCommand.new(Vector3.ZERO), StanceCommand.new(Stance.Id.PRONE), FireModeCommand.new(true), AttackCommand.new(squad)]:
		inv.execute(cmd, recv)
	squad.execute_move(Vector3.ZERO, Vector3.FORWARD)
	squad.execute_stance(Stance.Id.CROUCH)
	squad.set_selected(true)
	assert_eq(issued["count"], 0, "keine Befehle gemeldet")
	assert_eq(inv.get_history().size(), 0, "nichts protokolliert")
	assert_eq(squad.get_center(), squad.global_position, "Mitte fällt auf Trupp-Knoten zurück")


func test_attack_sets_focus_and_clears_hold_fire() -> void:
	var a := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3(0, 0, 50), Vector3.FORWARD, 8, true, true)
	var e := sandbox.spawn_squad("E", Faction.Id.SOVIET, Vector3(0, 0, -50), Vector3.BACK, 8)
	var fm := watch(a.fire_mode_changed)
	var ft := watch(a.focus_target_changed)
	a.execute_attack(e)
	assert_eq(a.get_focus_target(), e, "Zieltrupp")
	assert_false(a.is_holding_fire(), "Angriff hebt Feuer halten auf")
	assert_eq(fm["count"], 1, "fire_mode_changed")
	assert_eq(ft["count"], 1, "focus_target_changed")
	a.execute_fire_mode(true)
	assert_eq(a.get_focus_target(), e, "Feuer halten löscht Ziel nicht")
	a.execute_fire_mode(true)
	assert_eq(fm["count"], 2, "gleicher Modus erneut → kein Signal")


func test_focus_cleared_when_target_wiped_out() -> void:
	var a := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3(0, 0, 50), Vector3.FORWARD, 8, true, true)
	var e := sandbox.spawn_squad("E", Faction.Id.SOVIET, Vector3(0, 0, -50), Vector3.BACK, 8)
	a.execute_attack(e)
	for s in e.alive_soldiers():
		kill(s)
	assert_null(a.get_focus_target(), "aufgeriebener Zieltrupp → kein Ziel")


func test_focus_target_freed() -> void:
	# Runde 5: 40 m statt 100 m Abstand (Sicht auf Stehende seit 19.12. nur noch 85 m).
	var a := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3(0, 0, 20), Vector3.FORWARD, 8, true, false)
	var e := sandbox.spawn_squad("E", Faction.Id.SOVIET, Vector3(0, 0, -20), Vector3.BACK, 8)
	var e2 := sandbox.spawn_squad("E2", Faction.Id.SOVIET, Vector3(15, 0, -20), Vector3.BACK, 8)
	a.execute_attack(e)
	await wait_seconds(1.5)
	e.free()
	assert_null(a.get_focus_target(), "gelöschter Zieltrupp → null")
	var fired := watch(GameEvents.shot_fired)
	await wait_seconds(4.0)
	assert_true(fired["count"] > 0, "kämpft gegen andere Gegner weiter")


func test_attack_on_own_squad_causes_no_friendly_fire() -> void:
	# Edge-Case: AttackCommand auf eigenen/verbündeten Trupp (siehe test_target_selection).
	var a := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3(0, 0, 50), Vector3.FORWARD, 8, true, false)
	var b := sandbox.spawn_squad("B", Faction.Id.GERMAN, Vector3(25, 0, 50), Vector3.FORWARD, 8, true, true)
	var hits := watch(GameEvents.soldier_hit)
	var died := watch(GameEvents.soldier_died)
	var fired := watch(GameEvents.shot_fired)
	a.execute_attack(b)
	await wait_seconds(10.0)
	assert_eq(fired["count"], 0, "kein Schuss auf Verbündete")
	assert_eq(hits["count"] + died["count"], 0, "keine Verluste durch eigenes Feuer")


func test_set_selected_only_alive() -> void:
	var squad := sandbox.spawn_squad("T", Faction.Id.GERMAN, Vector3(0, 0, 10), Vector3.FORWARD, 8, true)
	var dead: Soldier = squad.alive_soldiers()[4]
	kill(dead)
	var sig := watch(squad.selection_changed)
	squad.set_selected(true)
	for s in squad.alive_soldiers():
		assert_true(s._ring.visible, "Ring an")
	assert_false(dead._ring.visible, "Gefallener ohne Ring")
	assert_eq(sig["args"], [[true]], "selection_changed(true)")


func test_slot_assignment_nearest() -> void:
	var squad := sandbox.spawn_squad("T", Faction.Id.GERMAN, Vector3(0, 0, 10), Vector3.FORWARD, 8)
	var members := squad.alive_soldiers()
	var a := SlotAssignment.new(members)
	assert_eq(a.remaining(), 8, "8 frei")
	var target := members[5].global_position + Vector3(0.1, 0, 0)
	assert_eq(a.take_nearest(target), members[5], "nächster")
	assert_eq(a.remaining(), 7, "7 frei")
	assert_eq(members.size(), 8, "Eingabe unverändert")
	while not a.is_empty():
		a.take_nearest(Vector3.ZERO)
	assert_eq(a.remaining(), 0, "leer")


func test_selection_model() -> void:
	var a := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3(0, 0, 10), Vector3.FORWARD, 8, true)
	var b := sandbox.spawn_squad("B", Faction.Id.GERMAN, Vector3(20, 0, 10), Vector3.FORWARD, 8, true)
	var model := SelectionModel.new()
	var changed := watch(model.changed)
	model.select_only(a)
	assert_eq(model.get_squads(), [a] as Array[Squad], "nur A")
	model.toggle(b)
	assert_eq(model.get_squads().size(), 2, "A und B")
	model.toggle(a)
	assert_eq(model.get_squads(), [b] as Array[Squad], "A abgewählt")
	assert_false(a.alive_soldiers()[0]._ring.visible, "Ring von A aus")
	model.set_squads([a, a, b] as Array[Squad])
	assert_eq(model.get_squads().size(), 2, "keine Duplikate")
	assert_eq((model.as_order_receiver() as OrderGroup).size(), 2, "Gruppe mit 2 Trupps")
	b.free()
	assert_eq(model.get_squads(), [a] as Array[Squad], "gelöschter Trupp verschwindet aus Auswahl")
	model.clear()
	assert_true(model.is_empty(), "leer")
	assert_true(changed["count"] >= 5, "changed bei jeder Änderung")


func test_selection_with_wiped_out_squad_moves_survivor_to_click() -> void:
	# Edge-Case: Trupp 1 ist aufgerieben, bleibt aber ausgewählt; Trupp 2 lebt.
	# Rechtsklick → Trupp 2 sollte zum Klickpunkt gehen, nicht 9 m daneben.
	var dead := sandbox.spawn_squad("Tot", Faction.Id.GERMAN, Vector3(-20, 0, 40), Vector3.FORWARD, 8, true)
	var alive := sandbox.spawn_squad("Lebt", Faction.Id.GERMAN, Vector3(20, 0, 40), Vector3.FORWARD, 8, true)
	for s in dead.alive_soldiers():
		kill(s)
	var model := SelectionModel.new()
	model.set_squads([dead, alive] as Array[Squad])
	CommandInvoker.new().execute(MoveCommand.new(Vector3(0, 0, 0), Vector3.FORWARD, false), model.as_order_receiver())
	await wait_seconds(25.0)
	assert_true(alive.get_center().distance_to(Vector3(0, 0, 1.25)) < 2.0, "Überlebende am Klickpunkt (Mitte %s)" % alive.get_center())
