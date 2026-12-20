extends "res://tests/framework/integration_case.gd"
## Block B: Einzelbefehle und eigenständige (abgesetzte) Soldaten.
## Spezifikation: docs/ARCHITEKTUR.md, „Einzelbefehle und eigenständige Soldaten".

var squad: Squad
var enemy_squad: Squad


func before_each() -> void:
	await super.before_each()
	squad = sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	enemy_squad = sandbox.spawn_squad("Feind", Faction.Id.SOVIET, Vector3(150, 0, -150), Vector3.BACK, 8)
	await wait_frames(3)


func _adapter(soldier: Soldier) -> SoldierOrderAdapter:
	return SoldierOrderAdapter.new(soldier)


func _moving(soldier: Soldier) -> bool:
	return soldier.get_state() is SoldierMovingState


# --- SoldierOrderAdapter ---------------------------------------------------

func test_new_soldier_is_attached() -> void:
	assert_eq(squad.attached_soldiers().size(), 8, "anfangs folgen alle dem Trupp")
	assert_eq(squad.detached_soldiers().size(), 0, "niemand ist eigenständig")


func test_receive_move_detaches_and_moves_only_this_soldier() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	_adapter(s).receive_move(Vector3(30, 0, 100), Vector3.FORWARD, false, false)
	assert_true(s.is_detached(), "Einzelbefehl Bewegen setzt eigenständig")
	assert_true(_moving(s), "der Soldat marschiert")
	for other in squad.alive_soldiers():
		if other != s:
			assert_false(_moving(other), "Kameraden bleiben stehen")
			assert_false(other.is_detached(), "Kameraden bleiben im Trupp")
	await wait_until(func() -> bool: return not _moving(s), 30.0)
	assert_almost(s.global_position.x, 30.0, 0.6, "Ziel erreicht (x)")
	assert_almost(s.global_position.z, 100.0, 0.6, "Ziel erreicht (z)")


func test_receive_move_with_run() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	_adapter(s).receive_move(Vector3(30, 0, 100), Vector3.FORWARD, false, true)
	assert_true(s.is_running(), "Einzelbefehl Rennen lässt den Soldaten rennen")
	assert_true(s.is_detached(), "und setzt ihn eigenständig")


func test_receive_stop_detaches_and_halts() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	squad.execute_move(Vector3(0, 0, 60), Vector3.FORWARD, false)
	await wait_frames(5)
	_adapter(s).receive_stop()
	assert_true(s.is_detached(), "Einzelbefehl Halt setzt eigenständig")
	assert_false(_moving(s), "der Soldat steht")
	assert_true(_moving(squad.alive_soldiers()[1]), "der Trupp marschiert weiter")


func test_receive_stance_detaches_and_sets_stance() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	_adapter(s).receive_stance(Stance.Id.PRONE)
	await wait_frames(3)
	assert_true(s.is_detached(), "Einzelbefehl Haltung setzt eigenständig")
	assert_eq(s.get_stance(), Stance.Id.PRONE, "der Soldat liegt")
	assert_ne(squad.alive_soldiers()[1].get_stance(), Stance.Id.PRONE, "Kameraden liegen nicht")


func test_receive_attack_detaches_and_sets_focus() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	_adapter(s).receive_attack(enemy_squad)
	assert_true(s.is_detached(), "Einzelbefehl Angriff setzt eigenständig")
	assert_eq(s.get_focus_target(), enemy_squad, "eigenes Ziel gesetzt")
	assert_null(squad.alive_soldiers()[1].get_focus_target(), "Kameraden haben kein Ziel")
	assert_null(squad.get_focus_target(), "der Trupp hat kein Ziel")


func test_receive_fire_mode_detaches_and_sets_own_order() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	assert_true(s.is_holding_fire(), "Vorbedingung: Trupp hält das Feuer")
	_adapter(s).receive_fire_mode(false)
	assert_true(s.is_detached(), "Einzelbefehl Feuermodus setzt eigenständig")
	assert_false(s.is_holding_fire(), "der Soldat darf schießen")
	assert_false(_adapter(s).is_holding_fire(), "Adapter meldet dasselbe")
	assert_true(squad.alive_soldiers()[1].is_holding_fire(), "Kameraden halten weiter das Feuer")
	assert_true(squad.is_holding_fire(), "der Trupp hält weiter das Feuer")


func test_receive_rejoin_attaches_without_detaching_first() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	_adapter(s).receive_rejoin()
	assert_false(s.is_detached(), "Eingliedern setzt nicht eigenständig")
	_adapter(s).receive_fire_mode(false)
	_adapter(s).receive_attack(enemy_squad)
	_adapter(s).receive_rejoin()
	assert_false(s.is_detached(), "nach Eingliedern wieder im Trupp")
	assert_true(s.is_holding_fire(), "folgt wieder dem Feuerbefehl des Trupps")
	assert_null(s.get_focus_target(), "eigenes Ziel ist gelöscht")


func test_adapter_queries() -> void:
	var s: Soldier = squad.alive_soldiers()[3]
	var a := _adapter(s)
	assert_eq(a.get_soldier(), s, "get_soldier")
	assert_eq(a.get_faction(), Faction.Id.GERMAN, "Partei")
	assert_almost(a.get_center().distance_to(s.global_position), 0.0, 0.001, "Mittelpunkt = Position")
	assert_almost(a.get_default_facing().distance_to(squad.get_enemy_direction()), 0.0, 0.001, "Feindrichtung des Trupps")
	assert_false(a.is_empty(), "lebender Soldat: nicht leer")
	assert_false(s.is_detached(), "Abfragen setzen nicht eigenständig")


func test_adapter_for_fallen_soldier_is_empty_and_ignores_orders() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	var a := _adapter(s)
	kill(s)
	assert_true(a.is_empty(), "Gefallener: leer")
	a.receive_move(Vector3(30, 0, 100), Vector3.FORWARD, false, false)
	a.receive_stance(Stance.Id.PRONE)
	a.receive_fire_mode(false)
	a.receive_attack(enemy_squad)
	a.receive_stop()
	assert_false(s.is_detached(), "Gefallener wird nicht eigenständig")
	a.receive_rejoin()
	assert_false(s.is_detached(), "Eingliedern eines Gefallenen ändert nichts")


func test_adapter_for_freed_soldier_is_safe() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	var a := _adapter(s)
	squad.remove_child(s) if s.get_parent() == squad else s.get_parent().remove_child(s)
	s.free()
	assert_true(a.is_empty(), "freigegebener Soldat: leer")
	assert_null(a.get_soldier(), "get_soldier liefert null")
	a.receive_move(Vector3.ZERO, Vector3.FORWARD, false, false)
	a.receive_stop()
	a.receive_rejoin()
	a.receive_stance(Stance.Id.STAND)
	a.receive_attack(enemy_squad)
	a.receive_fire_mode(true)
	assert_false(a.is_holding_fire(), "kein Soldat: hält kein Feuer")
	assert_eq(a.get_center(), Vector3.ZERO, "Mittelpunkt null")


func test_invoker_ignores_fallen_single_soldier() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	kill(s)
	var w := watch(GameEvents.order_issued)
	CommandInvoker.new().execute(StopCommand.new(), _adapter(s))
	assert_eq(w.count, 0, "kein Befehl an einen Gefallenen")


# --- Squad -----------------------------------------------------------------

func test_set_member_detached_updates_lists_and_emits_roster_changed() -> void:
	var s: Soldier = squad.alive_soldiers()[2]
	var w := watch(squad.roster_changed)
	squad.set_member_detached(s, true)
	assert_eq(w.count, 1, "roster_changed beim Absetzen")
	assert_true(s.is_detached(), "abgesetzt")
	assert_eq(squad.attached_soldiers().size(), 7, "sieben folgen dem Trupp")
	assert_eq(squad.detached_soldiers(), [s] as Array[Soldier], "einer ist eigenständig")
	squad.set_member_detached(s, true)
	assert_eq(w.count, 1, "kein zweites Signal ohne Änderung")
	squad.set_member_detached(s, false)
	assert_eq(w.count, 2, "roster_changed beim Eingliedern")
	assert_eq(squad.attached_soldiers().size(), 8, "alle wieder im Trupp")


func test_set_member_detached_ignores_foreign_soldier() -> void:
	var foreign: Soldier = enemy_squad.alive_soldiers()[0]
	var w := watch(squad.roster_changed)
	squad.set_member_detached(foreign, true)
	assert_false(foreign.is_detached(), "fremder Soldat bleibt unberührt")
	assert_eq(w.count, 0, "kein Signal")


func test_execute_rejoin_attaches_all() -> void:
	for i in 3:
		squad.set_member_detached(squad.alive_soldiers()[i], true)
	assert_eq(squad.detached_soldiers().size(), 3, "Vorbedingung")
	squad.execute_rejoin()
	assert_eq(squad.detached_soldiers().size(), 0, "alle eingegliedert")


func test_squad_move_skips_detached() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	squad.set_member_detached(s, true)
	var before := s.global_position
	squad.execute_move(Vector3(0, 0, 60), Vector3.FORWARD, false)
	await wait_seconds(2.0)
	assert_false(_moving(s), "eigenständiger Soldat marschiert nicht mit")
	# Runde 6: Soldaten weichen einander aus (SoldierSeparation); vorbeimarschierende
	# Kameraden schieben ihn ein Stück zur Seite. Erlaubt sind 0,5 m.
	assert_almost(s.global_position.distance_to(before), 0.0, 0.5, "er behält seine Position (bis auf Ausweichen)")
	assert_true(_moving(squad.attached_soldiers()[0]), "der Rest marschiert")


func test_squad_stance_skips_detached() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	_adapter(s).receive_stance(Stance.Id.CROUCH)
	squad.execute_stance(Stance.Id.PRONE)
	await wait_frames(5)
	assert_eq(s.get_stance(), Stance.Id.CROUCH, "eigenständiger Soldat behält seine Haltung")
	assert_eq(squad.attached_soldiers()[0].get_stance(), Stance.Id.PRONE, "der Rest liegt")


func test_squad_stop_skips_detached() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	_adapter(s).receive_move(Vector3(40, 0, 100), Vector3.FORWARD, false, false)
	squad.execute_move(Vector3(0, 0, 60), Vector3.FORWARD, false)
	await wait_frames(5)
	squad.execute_stop()
	assert_true(_moving(s), "eigenständiger Soldat marschiert weiter")
	assert_false(_moving(squad.attached_soldiers()[0]), "der Rest steht")


func test_squad_fire_mode_skips_detached() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	_adapter(s).receive_fire_mode(true)
	squad.execute_fire_mode(false)
	assert_true(s.is_holding_fire(), "eigenständiger Soldat behält „Feuer halten“")
	assert_false(squad.attached_soldiers()[0].is_holding_fire(), "der Rest darf schießen")
	squad.execute_fire_mode(true)
	_adapter(s).receive_fire_mode(false)
	assert_false(s.is_holding_fire(), "umgekehrt: eigener Befehl „Feuer frei“ bleibt")
	assert_true(squad.attached_soldiers()[0].is_holding_fire(), "der Rest hält das Feuer")


func test_detaching_keeps_current_fire_order() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	assert_true(squad.is_holding_fire(), "Vorbedingung")
	squad.set_member_detached(s, true)
	assert_true(s.is_holding_fire(), "beim Absetzen übernimmt er den Feuerbefehl des Trupps")
	squad.execute_fire_mode(false)
	assert_true(s.is_holding_fire(), "und behält ihn, wenn der Trupp wechselt")


func test_squad_attack_skips_detached() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	var other_enemy := sandbox.spawn_squad("Feind 2", Faction.Id.SOVIET, Vector3(-150, 0, -150), Vector3.BACK, 8)
	_adapter(s).receive_attack(enemy_squad)
	squad.execute_attack(other_enemy)
	assert_eq(s.get_focus_target(), enemy_squad, "eigenständiger Soldat behält sein Ziel")
	assert_eq(squad.attached_soldiers()[0].get_focus_target(), other_enemy, "der Rest bekommt das Truppziel")


func test_detached_without_own_target_does_not_take_squad_target() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	squad.set_member_detached(s, true)
	squad.execute_attack(enemy_squad)
	assert_null(s.get_focus_target(), "Truppangriff gilt nicht für den Eigenständigen")


func test_center_refers_to_attached_soldiers() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	squad.set_member_detached(s, true)
	sandbox.place(s, Vector3(150, 0, 100))
	await wait_frames(2)
	var sum := Vector3.ZERO
	for m in squad.attached_soldiers():
		sum += m.global_position
	var expected := sum / squad.attached_soldiers().size()
	assert_almost(squad.get_center().distance_to(expected), 0.0, 0.01, "Mittelpunkt nur aus den nicht Eigenständigen")


func test_center_falls_back_to_all_when_everyone_detached() -> void:
	for s in squad.alive_soldiers():
		squad.set_member_detached(s, true)
	var sum := Vector3.ZERO
	for m in squad.alive_soldiers():
		sum += m.global_position
	assert_almost(squad.get_center().distance_to(sum / 8.0), 0.0, 0.01, "alle eigenständig: Mittelpunkt aller Lebenden")


func test_execute_member_move_moves_only_member() -> void:
	var s: Soldier = squad.alive_soldiers()[4]
	squad.execute_member_move(s, Vector3(20, 0, 80), Vector3.FORWARD, false, false)
	assert_true(_moving(s), "das Mitglied marschiert")
	assert_false(s.is_detached(), "execute_member_move allein setzt nicht eigenständig")
	assert_false(_moving(squad.alive_soldiers()[0]), "andere nicht")


func test_execute_member_move_takes_one_cover_point() -> void:
	sandbox.add_cover(Vector3(20, 0, 80), Vector3.FORWARD)
	sandbox.add_cover(Vector3(22, 0, 80), Vector3.FORWARD)
	var s: Soldier = squad.alive_soldiers()[4]
	squad.execute_member_move(s, Vector3(20, 0, 80), Vector3.FORWARD, true, false)
	await wait_until(func() -> bool: return not _moving(s), 30.0)
	assert_not_null(s.get_current_cover(), "der Soldat hat einen Deckungsplatz bezogen")
	assert_true(s.get_state() is SoldierInCoverState, "Zustand: in Deckung")
	for other in squad.alive_soldiers():
		if other != s:
			assert_null(other.get_current_cover(), "kein anderer bezieht Deckung")


func test_execute_member_move_ignores_foreign_and_fallen() -> void:
	var foreign: Soldier = enemy_squad.alive_soldiers()[0]
	squad.execute_member_move(foreign, Vector3.ZERO, Vector3.FORWARD, false, false)
	assert_false(_moving(foreign), "fremder Soldat wird nicht bewegt")
	var s: Soldier = squad.alive_soldiers()[0]
	kill(s)
	squad.execute_member_move(s, Vector3.ZERO, Vector3.FORWARD, false, false)
	assert_true(s.get_state() is SoldierDeadState, "Gefallener bleibt gefallen")


# --- Randfälle ---------------------------------------------------------------

func test_detached_soldier_falls() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	squad.set_member_detached(s, true)
	kill(s)
	assert_eq(squad.detached_soldiers().size(), 0, "Gefallener zählt nicht mehr als eigenständig")
	assert_eq(squad.attached_soldiers().size(), 7, "der Rest ist vollzählig")
	squad.execute_rejoin()
	squad.execute_move(Vector3(0, 0, 60), Vector3.FORWARD, false)
	assert_true(_moving(squad.attached_soldiers()[0]), "Truppbefehle laufen weiter")


func test_last_attached_soldier_falls() -> void:
	var members := squad.alive_soldiers()
	for i in range(1, members.size()):
		squad.set_member_detached(members[i], true)
	kill(members[0])
	assert_eq(squad.attached_soldiers().size(), 0, "kein nicht Eigenständiger mehr")
	assert_finite(squad.get_center(), "Mittelpunkt bleibt gültig")
	squad.execute_move(Vector3(0, 0, 60), Vector3.FORWARD, false)
	squad.execute_stop()
	squad.execute_stance(Stance.Id.PRONE)
	squad.execute_fire_mode(false)
	squad.execute_attack(enemy_squad)
	for m in squad.alive_soldiers():
		assert_false(_moving(m), "Eigenständige folgen dem Truppbefehl nicht")
	squad.execute_rejoin()
	assert_eq(squad.attached_soldiers().size(), 7, "Eingliedern holt alle zurück")


# --- SelectionModel ----------------------------------------------------------

func test_select_soldier_only() -> void:
	var sel := SelectionModel.new()
	var w := watch(sel.changed)
	var s: Soldier = squad.alive_soldiers()[1]
	sel.select_only(squad)
	sel.select_soldier_only(s)
	assert_eq(sel.get_soldiers(), [s] as Array[Soldier], "nur der Soldat ist gewählt")
	assert_eq(sel.get_squads().size(), 0, "kein Trupp mehr gewählt")
	assert_true(sel.has_members_of(squad), "has_members_of")
	assert_false(sel.has(squad), "has(Trupp) ist falsch")
	assert_false(sel.has_members_of(enemy_squad), "anderer Trupp: nein")
	assert_eq(w.count, 2, "changed je Änderung")
	assert_false(s.is_detached(), "Auswählen allein setzt nicht eigenständig")


func test_toggle_soldier_adds_and_removes() -> void:
	var sel := SelectionModel.new()
	var a: Soldier = squad.alive_soldiers()[0]
	var b: Soldier = squad.alive_soldiers()[1]
	sel.toggle_soldier(a)
	sel.toggle_soldier(b)
	assert_eq(sel.get_soldiers(), [a, b] as Array[Soldier], "beide einzeln gewählt")
	sel.toggle_soldier(a)
	assert_eq(sel.get_soldiers(), [b] as Array[Soldier], "erster wieder abgewählt")


func test_toggle_soldier_dissolves_selected_squad() -> void:
	var sel := SelectionModel.new()
	var s: Soldier = squad.alive_soldiers()[3]
	sel.select_only(squad)
	sel.toggle_soldier(s)
	assert_false(sel.has(squad), "Trupp ist aufgelöst")
	assert_eq(sel.get_soldiers().size(), 7, "die übrigen sieben sind einzeln gewählt")
	assert_not_has(sel.get_soldiers(), s, "der angeklickte Soldat ist nicht dabei")


func test_toggle_detached_soldier_keeps_squad() -> void:
	var sel := SelectionModel.new()
	var s: Soldier = squad.alive_soldiers()[3]
	squad.set_member_detached(s, true)
	sel.select_only(squad)
	sel.toggle_soldier(s)
	assert_true(sel.has(squad), "Trupp bleibt gewählt")
	assert_eq(sel.get_soldiers(), [s] as Array[Soldier], "Eigenständiger kommt einzeln dazu")


func test_set_selection_drops_attached_members_of_selected_squads() -> void:
	var sel := SelectionModel.new()
	var attached: Soldier = squad.alive_soldiers()[0]
	var detached: Soldier = squad.alive_soldiers()[1]
	var foreign: Soldier = enemy_squad.alive_soldiers()[0]
	squad.set_member_detached(detached, true)
	sel.set_selection([squad] as Array[Squad], [attached, detached, foreign, detached] as Array[Soldier])
	assert_eq(sel.get_squads(), [squad] as Array[Squad], "Trupp gewählt")
	assert_eq(sel.get_soldiers(), [detached, foreign] as Array[Soldier],
			"Mitglied des gewählten Trupps entfällt, Eigenständiger und Fremder bleiben, keine Doppelten")


func test_set_selection_ignores_fallen() -> void:
	var sel := SelectionModel.new()
	var s: Soldier = squad.alive_soldiers()[0]
	kill(s)
	sel.set_selection([] as Array[Squad], [s] as Array[Soldier])
	assert_true(sel.is_empty(), "Gefallene lassen sich nicht wählen")


func test_selected_soldier_falls() -> void:
	var sel := SelectionModel.new()
	var s: Soldier = squad.alive_soldiers()[0]
	sel.select_soldier_only(s)
	kill(s)
	assert_eq(sel.get_soldiers().size(), 0, "Gefallener verschwindet aus der Auswahl")
	assert_true(sel.is_empty(), "Auswahl ist leer")
	assert_true(sel.as_order_receiver().is_empty(), "Empfänger ist leer")


func test_freed_soldier_in_selection() -> void:
	var lone := lone_soldier(Faction.Id.GERMAN, Vector3(50, 0, 100))
	var sel := SelectionModel.new()
	sel.select_soldier_only(lone)
	var lone_squad := lone.get_squad()
	lone_squad.get_parent().remove_child(lone_squad)
	lone_squad.free()
	await wait_frames(2)
	assert_eq(sel.get_soldiers().size(), 0, "freigegebener Soldat wird ausgelassen")
	assert_true(sel.is_empty(), "leer")
	assert_eq(sel.describe(), "Nichts ausgewählt", "Beschreibung")
	sel.rejoin_members_of_selected_squads()
	sel.clear()
	assert_true(sel.as_order_receiver().is_empty(), "Empfänger ist leer")


func test_rejoin_members_of_selected_squads() -> void:
	var sel := SelectionModel.new()
	var own: Soldier = squad.alive_soldiers()[0]
	var foreign: Soldier = enemy_squad.alive_soldiers()[0]
	squad.set_member_detached(own, true)
	enemy_squad.set_member_detached(foreign, true)
	sel.set_selection([squad] as Array[Squad], [own, foreign] as Array[Soldier])
	sel.rejoin_members_of_selected_squads()
	assert_false(own.is_detached(), "Soldat des gewählten Trupps ist eingegliedert")
	assert_true(foreign.is_detached(), "Soldat eines nicht gewählten Trupps bleibt eigenständig")
	assert_eq(sel.get_soldiers(), [foreign] as Array[Soldier], "nur der Fremde bleibt einzeln gewählt")
	assert_true(sel.has(squad), "Trupp bleibt gewählt")


func test_rejoin_without_match_emits_nothing() -> void:
	var sel := SelectionModel.new()
	sel.select_soldier_only(squad.alive_soldiers()[0])
	var w := watch(sel.changed)
	sel.rejoin_members_of_selected_squads()
	assert_eq(w.count, 0, "keine Änderung, kein Signal")


func test_describe_variants() -> void:
	var sel := SelectionModel.new()
	assert_eq(sel.describe(), "Nichts ausgewählt", "leer")
	sel.select_only(squad)
	assert_eq(sel.describe(), squad.get_display_name(), "ein Trupp")
	sel.set_squads([squad, enemy_squad] as Array[Squad])
	assert_eq(sel.describe(), "2 Trupps", "zwei Trupps")
	var s: Soldier = squad.alive_soldiers()[0]
	sel.select_soldier_only(s)
	assert_eq(sel.describe(), "%s (%s)" % [SoldierRole.display_name(s.get_role()), squad.get_display_name()], "ein Soldat")
	sel.set_selection([] as Array[Squad], [s, squad.alive_soldiers()[1]] as Array[Soldier])
	assert_eq(sel.describe(), "2 einzelne Soldaten", "zwei Soldaten")
	sel.set_selection([enemy_squad] as Array[Squad], [s] as Array[Soldier])
	assert_true(sel.describe().contains(" + "), "Trupp und Soldat gemischt")


func test_selection_rings_follow_selection() -> void:
	var sel := SelectionModel.new()
	var s: Soldier = squad.alive_soldiers()[0]
	var w := watch(squad.selection_changed)
	sel.select_only(squad)
	assert_eq(w.count, 1, "Trupp meldet Auswahl")
	assert_eq(w.args[-1][0], true, "ausgewählt")
	sel.select_soldier_only(s)
	assert_eq(w.args[-1][0], false, "Trupp abgewählt")


func test_order_receiver_spacing_constants() -> void:
	assert_almost(SelectionModel.MULTI_SQUAD_SPACING, 18.0, 0.001, "18 m zwischen Trupps")
	assert_almost(SelectionModel.SOLDIER_SPACING, 2.5, 0.001, "2,5 m zwischen Einzelsoldaten")


func test_order_receiver_spreads_single_soldiers_by_2_5_m() -> void:
	var sel := SelectionModel.new()
	var a: Soldier = squad.alive_soldiers()[0]
	var b: Soldier = squad.alive_soldiers()[1]
	var c: Soldier = squad.alive_soldiers()[2]
	sel.set_selection([] as Array[Squad], [a, b, c] as Array[Soldier])
	sel.as_order_receiver().receive_move(Vector3(0, 0, 40), Vector3.FORWARD, false, false)
	var xs: Array[float] = []
	for s: Soldier in [a, b, c]:
		assert_true(s.is_detached(), "Einzelbefehl setzt eigenständig")
		xs.append(s.get_motor().get_destination().x)
		assert_almost(s.get_motor().get_destination().z, 40.0, 0.01, "Ziel-z")
	xs.sort()
	assert_almost(xs[1] - xs[0], 2.5, 0.01, "2,5 m Abstand")
	assert_almost(xs[2] - xs[1], 2.5, 0.01, "2,5 m Abstand")
	assert_almost(xs[1], 0.0, 0.01, "um das Ziel zentriert")


func test_order_receiver_spreads_squads_by_18_m() -> void:
	var second := sandbox.spawn_squad("Zweiter", Faction.Id.GERMAN, Vector3(40, 0, 100), Vector3.FORWARD, 8)
	var sel := SelectionModel.new()
	sel.set_squads([squad, second] as Array[Squad])
	sel.as_order_receiver().receive_move(Vector3(0, 0, 40), Vector3.FORWARD, false, false)
	var c1 := Vector3.ZERO
	var c2 := Vector3.ZERO
	for s in squad.alive_soldiers():
		c1 += s.get_motor().get_destination() / 8.0
	for s in second.alive_soldiers():
		c2 += s.get_motor().get_destination() / 8.0
	assert_almost(absf(c1.x - c2.x), 18.0, 0.5, "18 m zwischen den Truppzielen")
	assert_almost((c1.x + c2.x) / 2.0, 0.0, 0.5, "um das Ziel zentriert")


func test_order_receiver_mixes_squads_and_singles() -> void:
	var second := sandbox.spawn_squad("Zweiter", Faction.Id.GERMAN, Vector3(40, 0, 100), Vector3.FORWARD, 8)
	var single: Soldier = second.alive_soldiers()[0]
	var sel := SelectionModel.new()
	sel.set_selection([squad] as Array[Squad], [single] as Array[Soldier])
	sel.as_order_receiver().receive_stance(Stance.Id.PRONE)
	await wait_frames(5)
	assert_eq(single.get_stance(), Stance.Id.PRONE, "der Einzelne liegt")
	assert_true(single.is_detached(), "und ist eigenständig")
	assert_eq(squad.alive_soldiers()[0].get_stance(), Stance.Id.PRONE, "der Trupp liegt")
	assert_ne(second.alive_soldiers()[1].get_stance(), Stance.Id.PRONE, "der Rest des zweiten Trupps nicht")
