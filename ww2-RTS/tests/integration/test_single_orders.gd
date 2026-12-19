extends "res://tests/integration/qa_scene_case.gd"
## Integrationstests für Einzelbefehle und eigenständige Soldaten:
## SoldierOrderAdapter, Squad.set_member_detached / attached_soldiers / detached_soldiers /
## execute_member_move / execute_rejoin, Soldier (eigener Feuerbefehl, eigenes Ziel) und die
## Einzelauswahl im SelectionModel.
##
## Spezifikation (docs/ARCHITEKTUR.md „Steuerung, Auswahl und HUD“): Jeder Einzelbefehl
## setzt den Soldaten eigenständig. Truppbefehle gehen dann nur an attached_soldiers();
## ein eigenständiger Soldat behält Position, Haltung, Feuerbefehl und Ziel, bis er wieder
## eingegliedert wird (RejoinCommand). Trupp-Icon und Squad.get_center() beziehen sich auf
## die nicht eigenständigen Soldaten.

var squad: Squad
var enemies: Squad
var soldier: Soldier
var adapter: SoldierOrderAdapter


func before_each() -> void:
	await super()
	blind_vision()  # niemand entdeckt jemanden: kein Gefecht während der Befehlstests
	squad = sandbox.spawn_squad("1. Trupp", Faction.Id.GERMAN, Vector3(0, 0, 50), Vector3.FORWARD, 8, true)
	enemies = sandbox.spawn_squad("Feind 1", Faction.Id.SOVIET, Vector3(0, 0, -150), Vector3.BACK)
	soldier = squad.alive_soldiers()[3]
	adapter = SoldierOrderAdapter.new(soldier)
	await wait_frames(3)


func _others() -> Array[Soldier]:
	var result: Array[Soldier] = []
	for member in squad.alive_soldiers():
		if member != soldier:
			result.append(member)
	return result


# ---------------------------------------------------------------- Adapter: Abfragen

func test_adapter_queries() -> void:
	assert_eq(adapter.get_soldier(), soldier, "Soldat")
	assert_eq(adapter.get_faction(), Faction.Id.GERMAN, "Partei")
	assert_almost(adapter.get_center(), soldier.global_position, 0.001, "Mittelpunkt = Position des Soldaten")
	assert_almost(adapter.get_default_facing(), squad.get_enemy_direction(), 0.001, "Standardrichtung = Feindrichtung des Trupps")
	assert_false(adapter.is_empty(), "lebender Soldat: nicht leer")
	assert_true(adapter.is_holding_fire(), "Trupp hält Feuer, also auch der Soldat")
	assert_false(soldier.is_detached(), "reine Abfragen setzen ihn nicht eigenständig")
	assert_true(adapter is OrderReceiver, "ist ein OrderReceiver")


# ---------------------------------------------------------------- Einzelbefehle setzen eigenständig

func test_single_move_detaches_and_moves_only_this_soldier() -> void:
	var roster := watch(squad.roster_changed)
	var start := {}
	for member in _others():
		start[member] = member.global_position
	adapter.receive_move(Vector3(30, 0, 30), Vector3.FORWARD, false, false)
	assert_true(soldier.is_detached(), "Einzelbefehl setzt eigenständig")
	assert_eq(squad.detached_soldiers(), [soldier] as Array[Soldier], "ein eigenständiger Soldat")
	assert_eq(squad.attached_soldiers().size(), 7, "sieben folgen weiter dem Trupp")
	assert_not_has(squad.attached_soldiers(), soldier, "der Einzelne ist nicht mehr dabei")
	assert_eq(roster["count"], 1, "roster_changed genau einmal")
	assert_true(soldier.is_moving(), "er marschiert")
	for member in _others():
		assert_false(member.is_moving(), "%s bleibt stehen" % member.name)
	var arrived := await wait_until(func() -> bool: return not soldier.is_moving(), 25.0)
	assert_true(arrived, "er kommt an")
	assert_true(soldier.global_position.distance_to(Vector3(30, 0, 30)) < 0.5, "am befohlenen Punkt (%s)" % soldier.global_position)
	for member in _others():
		assert_true(member.global_position.distance_to(start[member]) < 0.2, "%s hat sich nicht bewegt" % member.name)


func test_single_stance_detaches() -> void:
	adapter.receive_stance(Stance.Id.PRONE)
	await wait_frames(2)
	assert_true(soldier.is_detached(), "Haltungsbefehl setzt eigenständig")
	assert_eq(soldier.get_stance(), Stance.Id.PRONE, "er liegt")
	for member in _others():
		assert_eq(member.get_stance(), Stance.Id.STAND, "%s steht weiter" % member.name)


func test_single_stop_detaches() -> void:
	adapter.receive_stop()
	assert_true(soldier.is_detached(), "Halt als Einzelbefehl setzt eigenständig")


func test_single_fire_mode_detaches_and_overrides_squad() -> void:
	adapter.receive_fire_mode(false)
	assert_true(soldier.is_detached(), "Feuerbefehl setzt eigenständig")
	assert_false(soldier.is_holding_fire(), "er hat Feuer frei")
	assert_true(squad.is_holding_fire(), "der Trupp hält weiter Feuer")
	for member in _others():
		assert_true(member.is_holding_fire(), "%s hält weiter Feuer" % member.name)
	assert_false(adapter.is_holding_fire(), "Adapter meldet den Zustand des Soldaten")
	adapter.receive_fire_mode(true)
	assert_true(soldier.is_holding_fire(), "und wieder Feuer halten")


func test_single_attack_sets_own_target_and_frees_fire() -> void:
	var focus := watch(squad.focus_target_changed)
	adapter.receive_attack(enemies)
	assert_true(soldier.is_detached(), "Angriffsbefehl setzt eigenständig")
	assert_eq(soldier.get_focus_target(), enemies, "eigener Zieltrupp")
	assert_false(soldier.is_holding_fire(), "Angriff gibt sein Feuer frei")
	assert_null(squad.get_focus_target(), "der Trupp hat kein Ziel bekommen")
	assert_true(squad.is_holding_fire(), "der Trupp hält weiter Feuer")
	assert_eq(focus["count"], 0, "kein focus_target_changed am Trupp")
	for member in _others():
		assert_null(member.get_focus_target(), "%s hat kein Ziel" % member.name)


func test_single_attack_on_own_faction_is_ignored() -> void:
	var friends := sandbox.spawn_squad("2. Trupp", Faction.Id.GERMAN, Vector3(40, 0, 50), Vector3.FORWARD, 8, true)
	adapter.receive_attack(friends)
	assert_null(soldier.get_focus_target(), "eigene Partei wird nie Ziel")
	assert_true(soldier.is_holding_fire(), "Feuer bleibt gehalten")
	adapter.receive_attack(squad)
	assert_null(soldier.get_focus_target(), "auch der eigene Trupp nicht")


func test_single_attack_null_clears_own_target() -> void:
	adapter.receive_attack(enemies)
	adapter.receive_attack(null)
	assert_null(soldier.get_focus_target(), "null gibt die Zielwahl frei")


func test_own_target_on_wiped_out_squad_is_null() -> void:
	adapter.receive_attack(enemies)
	for enemy in enemies.alive_soldiers():
		kill(enemy)
	assert_null(soldier.get_focus_target(), "aufgeriebener Zieltrupp ist kein Ziel mehr")


func test_detaching_takes_over_current_fire_order() -> void:
	assert_true(squad.is_holding_fire(), "Vorbedingung: Trupp hält Feuer")
	adapter.receive_stance(Stance.Id.CROUCH)
	squad.execute_fire_mode(false)
	assert_true(soldier.is_holding_fire(), "er behält „Feuer halten“, obwohl der Trupp jetzt frei hat")
	var second := squad.alive_soldiers()[4]
	SoldierOrderAdapter.new(second).receive_stance(Stance.Id.CROUCH)
	squad.execute_fire_mode(true)
	assert_false(second.is_holding_fire(), "und umgekehrt: abgesetzt bei „Feuer frei“ bleibt frei")


# ---------------------------------------------------------------- Truppbefehle lassen ihn aus

func test_squad_move_skips_detached_soldier() -> void:
	adapter.receive_stance(Stance.Id.PRONE)
	var position := soldier.global_position
	squad.execute_move(Vector3(0, 0, 0), Vector3.FORWARD, false)
	assert_false(soldier.is_moving(), "der Eigenständige marschiert nicht mit")
	for member in _others():
		assert_true(member.is_moving(), "%s marschiert" % member.name)
	await wait_seconds(2.0)
	assert_true(soldier.global_position.distance_to(position) < 0.2, "er behält seine Position")
	assert_eq(soldier.get_stance(), Stance.Id.PRONE, "und seine Haltung")


func test_squad_stance_skips_detached_soldier() -> void:
	adapter.receive_stance(Stance.Id.PRONE)
	squad.execute_stance(Stance.Id.CROUCH)
	await wait_frames(2)
	assert_eq(soldier.get_stance(), Stance.Id.PRONE, "er bleibt liegen")
	for member in _others():
		assert_eq(member.get_stance(), Stance.Id.CROUCH, "%s hockt" % member.name)
	squad.execute_stance(Stance.AUTOMATIC)
	await wait_frames(2)
	assert_eq(soldier.get_stance(), Stance.Id.PRONE, "auch „automatisch“ für den Trupp ändert ihn nicht")


func test_squad_stop_skips_detached_soldier() -> void:
	adapter.receive_move(Vector3(0, 0, -20), Vector3.FORWARD, false, false)
	squad.execute_move(Vector3(40, 0, 0), Vector3.FORWARD, false)
	squad.execute_stop()
	assert_true(soldier.is_moving(), "sein eigener Marsch läuft weiter")
	for member in _others():
		assert_false(member.is_moving(), "%s hält an" % member.name)


func test_squad_fire_mode_skips_detached_soldier() -> void:
	adapter.receive_fire_mode(false)
	squad.execute_fire_mode(false)
	squad.execute_fire_mode(true)
	assert_false(soldier.is_holding_fire(), "sein eigener Feuerbefehl bleibt")
	adapter.receive_fire_mode(true)
	squad.execute_fire_mode(false)
	assert_true(soldier.is_holding_fire(), "auch in der anderen Richtung")


func test_squad_attack_skips_detached_soldier() -> void:
	var other_enemies := sandbox.spawn_squad("Feind 2", Faction.Id.SOVIET, Vector3(40, 0, -150), Vector3.BACK)
	adapter.receive_attack(enemies)
	squad.execute_attack(other_enemies)
	assert_eq(soldier.get_focus_target(), enemies, "er behält sein eigenes Ziel")
	for member in _others():
		assert_eq(member.get_focus_target(), other_enemies, "%s folgt dem Trupp" % member.name)


func test_detached_soldier_without_own_target_ignores_squad_target() -> void:
	adapter.receive_stance(Stance.Id.CROUCH)
	squad.execute_attack(enemies)
	assert_null(soldier.get_focus_target(), "ein Eigenständiger folgt dem Zieltrupp des Trupps nicht")
	assert_true(soldier.is_holding_fire(), "und behält seinen Feuerbefehl (Trupp hielt Feuer beim Absetzen)")
	assert_false(squad.is_holding_fire(), "Vorbedingung: der Trupp hat Feuer frei")


# ---------------------------------------------------------------- Eingliedern

func test_rejoin_through_adapter() -> void:
	adapter.receive_fire_mode(false)
	adapter.receive_attack(enemies)
	var roster := watch(squad.roster_changed)
	adapter.receive_rejoin()
	assert_false(soldier.is_detached(), "wieder eingegliedert")
	assert_eq(squad.detached_soldiers().size(), 0, "niemand mehr eigenständig")
	assert_eq(squad.attached_soldiers().size(), 8, "alle acht folgen dem Trupp")
	assert_eq(roster["count"], 1, "roster_changed genau einmal")
	assert_true(soldier.is_holding_fire(), "er folgt wieder dem Feuerbefehl des Trupps")
	assert_null(soldier.get_focus_target(), "und hat kein eigenes Ziel mehr")
	adapter.receive_rejoin()
	assert_eq(roster["count"], 1, "nochmaliges Eingliedern ändert nichts")


func test_rejoined_soldier_follows_squad_orders_again() -> void:
	adapter.receive_stance(Stance.Id.PRONE)
	adapter.receive_rejoin()
	squad.execute_stance(Stance.Id.CROUCH)
	await wait_frames(2)
	assert_eq(soldier.get_stance(), Stance.Id.CROUCH, "Haltungsbefehl des Trupps gilt wieder")
	squad.execute_attack(enemies)
	assert_eq(soldier.get_focus_target(), enemies, "Zieltrupp des Trupps gilt wieder")
	assert_false(soldier.is_holding_fire(), "Feuer frei wie der Trupp")
	squad.execute_move(Vector3(0, 0, 0), Vector3.FORWARD, false)
	assert_true(soldier.is_moving(), "er marschiert wieder mit")


func test_rejoin_does_not_move_the_soldier() -> void:
	adapter.receive_stance(Stance.Id.PRONE)
	var position := soldier.global_position
	adapter.receive_rejoin()
	await wait_seconds(1.0)
	assert_false(soldier.is_moving(), "Eingliedern allein ist kein Marschbefehl")
	assert_true(soldier.global_position.distance_to(position) < 0.2, "er bleibt, wo er ist")


func test_squad_rejoin_collects_all_detached_soldiers() -> void:
	var second := squad.alive_soldiers()[5]
	adapter.receive_stance(Stance.Id.PRONE)
	SoldierOrderAdapter.new(second).receive_fire_mode(false)
	assert_eq(squad.detached_soldiers().size(), 2, "Vorbedingung: zwei eigenständig")
	squad.execute_rejoin()
	assert_eq(squad.detached_soldiers().size(), 0, "execute_rejoin gliedert alle ein")
	assert_true(second.is_holding_fire(), "eigener Feuerbefehl entfällt")
	SoldierOrderAdapter.new(second).receive_stop()
	squad.as_order_receiver().receive_rejoin()
	assert_false(second.is_detached(), "auch über den SquadOrderAdapter")


func test_rejoin_command_reports_order() -> void:
	adapter.receive_stance(Stance.Id.PRONE)
	var issued := watch(GameEvents.order_issued)
	var invoker := CommandInvoker.new()
	var selection := SelectionModel.new()
	selection.select_soldier_only(soldier)
	invoker.execute(RejoinCommand.new(), selection.as_order_receiver())
	assert_false(soldier.is_detached(), "RejoinCommand gliedert ein")
	assert_eq(issued["count"], 1, "ein order_issued")
	if issued["count"] == 1:
		assert_eq(issued["args"][0][0], &"rejoin", "Befehlsart rejoin")
		assert_eq(issued["args"][0][1], Faction.Id.GERMAN, "Partei")
		assert_almost(issued["args"][0][2], soldier.global_position, 0.01, "Ort = Position des Soldaten")
	selection.clear()


# ---------------------------------------------------------------- Trupp-Abfragen

func test_center_refers_to_attached_soldiers() -> void:
	var before := squad.get_center()
	sandbox.place(soldier, Vector3(150, 0, 150))
	assert_true(squad.get_center().distance_to(before) > 5.0, "Vorbedingung: ein weit entfernter Soldat verschiebt die Mitte")
	adapter.receive_stance(Stance.Id.CROUCH)
	var sum := Vector3.ZERO
	for member in _others():
		sum += member.global_position
	assert_almost(squad.get_center(), sum / 7.0, 0.01, "Mitte nur aus den nicht eigenständigen Soldaten")


func test_center_of_fully_detached_squad_uses_all_living() -> void:
	for member in squad.alive_soldiers():
		squad.set_member_detached(member, true)
	assert_eq(squad.attached_soldiers().size(), 0, "Vorbedingung: alle eigenständig")
	var sum := Vector3.ZERO
	for member in squad.alive_soldiers():
		sum += member.global_position
	assert_almost(squad.get_center(), sum / 8.0, 0.01, "sind alle eigenständig: Mitte aller Lebenden")
	squad.execute_move(Vector3(0, 0, 0), Vector3.FORWARD, false)
	for member in squad.alive_soldiers():
		assert_false(member.is_moving(), "Truppbefehl bewegt niemanden")


func test_dead_soldiers_are_neither_attached_nor_detached() -> void:
	adapter.receive_stance(Stance.Id.PRONE)
	kill(soldier)
	kill(squad._soldiers[0])
	assert_eq(squad.detached_soldiers().size(), 0, "gefallener Eigenständiger zählt nicht")
	assert_eq(squad.attached_soldiers().size(), 6, "gefallener Truppsoldat zählt nicht")


func test_set_member_detached_ignores_foreign_soldier_and_repeats() -> void:
	var foreign := enemies.alive_soldiers()[0]
	var roster := watch(squad.roster_changed)
	squad.set_member_detached(foreign, true)
	assert_false(foreign.is_detached(), "fremder Soldat wird ignoriert")
	squad.set_member_detached(soldier, false)
	assert_eq(roster["count"], 0, "kein Signal ohne Änderung")
	squad.set_member_detached(soldier, true)
	squad.set_member_detached(soldier, true)
	assert_eq(roster["count"], 1, "doppeltes Absetzen meldet einmal")


func test_selection_ring_shows_detached_state() -> void:
	squad.set_selected(true)
	assert_true(soldier._ring.visible, "Vorbedingung: Ring im gewählten Trupp sichtbar")
	assert_eq(soldier._ring._material.albedo_color, SelectionRing.COLOR, "grün im Trupp")
	squad.set_member_detached(soldier, true)
	assert_eq(soldier._ring._material.albedo_color, SelectionRing.DETACHED_COLOR, "hellblau, wenn eigenständig")
	squad.set_selected(true)
	assert_false(soldier._ring.visible, "Truppauswahl zeigt den Ring des Eigenständigen nicht")
	assert_true(_others()[0]._ring.visible, "die übrigen Ringe schon")
	squad.set_member_detached(soldier, false)
	assert_eq(soldier._ring._material.albedo_color, SelectionRing.COLOR, "nach dem Eingliedern wieder grün")
	squad.set_selected(false)


# ---------------------------------------------------------------- execute_member_move

func test_member_move_uses_cover_near_target() -> void:
	var cover := sandbox.add_cover(Vector3(22, 0, 20), Vector3.FORWARD)
	soldier.set_stance_override(Stance.Id.PRONE)
	squad.execute_member_move(soldier, Vector3(20, 0, 20), Vector3.FORWARD, true, false)
	assert_eq(soldier.get_cover_reservation().get_reserved(), cover, "Deckungsplatz nahe dem Ziel reserviert")
	assert_almost(soldier.get_motor().get_destination(), cover.global_position, 0.01, "Ziel ist der Deckungsplatz")
	assert_false(soldier.get_posture().has_override(), "mit Deckung wird die Haltung wieder automatisch")
	assert_false(_others()[0].is_moving(), "die anderen bleiben stehen")


func test_member_move_without_cover_goes_exactly_to_target() -> void:
	var cover := sandbox.add_cover(Vector3(22, 0, 20), Vector3.FORWARD)
	squad.execute_member_move(soldier, Vector3(20, 0, 20), Vector3.RIGHT, false, false)
	assert_null(soldier.get_cover_reservation().get_reserved(), "ohne Deckungssuche keine Reservierung")
	assert_true(cover.is_free(), "Deckungsplatz bleibt frei")
	assert_almost(soldier.get_motor().get_destination(), Vector3(20, 0, 20), 0.01, "genau zum Ziel")


func test_member_move_ignores_foreign_and_dead_soldiers() -> void:
	var foreign := enemies.alive_soldiers()[0]
	squad.execute_member_move(foreign, Vector3(0, 0, 0), Vector3.FORWARD, false, false)
	assert_false(foreign.is_moving(), "fremder Soldat bewegt sich nicht")
	kill(soldier)
	squad.execute_member_move(soldier, Vector3(0, 0, 0), Vector3.FORWARD, false, false)
	assert_false(soldier.is_moving(), "Gefallener bewegt sich nicht")


# ---------------------------------------------------------------- Fehlerfälle des Adapters

func test_adapter_for_dead_soldier_does_nothing() -> void:
	kill(soldier)
	var roster := watch(squad.roster_changed)
	assert_true(adapter.is_empty(), "Gefallener: leer")
	adapter.receive_move(Vector3(0, 0, 0), Vector3.FORWARD, false, true)
	adapter.receive_stance(Stance.Id.PRONE)
	adapter.receive_fire_mode(false)
	adapter.receive_attack(enemies)
	adapter.receive_stop()
	assert_false(soldier.is_detached(), "Gefallener wird nicht eigenständig")
	assert_false(soldier.is_moving(), "und bewegt sich nicht")
	assert_eq(roster["count"], 0, "keine Meldung an Beobachter")
	var invoker := CommandInvoker.new()
	var issued := watch(GameEvents.order_issued)
	invoker.execute(StopCommand.new(), adapter)
	assert_eq(issued["count"], 0, "Befehl an leeren Empfänger wird nicht gemeldet")
	assert_eq(invoker.get_history().size(), 0, "und nicht protokolliert")


func test_adapter_for_freed_soldier_is_safe() -> void:
	squad.free()
	assert_null(adapter.get_soldier(), "freigegebener Soldat: null")
	assert_true(adapter.is_empty(), "leer")
	assert_false(adapter.is_holding_fire(), "kein Feuer halten")
	assert_eq(adapter.get_center(), Vector3.ZERO, "Mittelpunkt Null")
	assert_eq(adapter.get_default_facing(), Vector3.FORWARD, "Standardrichtung vorwärts")
	assert_eq(adapter.get_faction(), Faction.Id.GERMAN, "Standardpartei")
	adapter.receive_move(Vector3(0, 0, 0), Vector3.FORWARD, true, false)
	adapter.receive_stop()
	adapter.receive_rejoin()
	adapter.receive_stance(Stance.Id.CROUCH)
	adapter.receive_attack(enemies)
	adapter.receive_fire_mode(true)


# ---------------------------------------------------------------- Befehle über den Invoker

func test_commands_to_single_soldier_report_orders() -> void:
	var invoker := CommandInvoker.new()
	var issued := watch(GameEvents.order_issued)
	invoker.execute(MoveCommand.new(Vector3(20, 0, 20), Vector3.ZERO, false, true), adapter)
	invoker.execute(StopCommand.new(), adapter)
	assert_eq(issued["count"], 2, "zwei Meldungen")
	if issued["count"] == 2:
		assert_eq(issued["args"][0][0], &"run", "Rennen meldet run")
		assert_almost(issued["args"][0][2], Vector3(20, 0, 20), 0.001, "run am Ziel")
		assert_eq(issued["args"][1][0], &"stop", "Halt meldet stop")
		assert_almost(issued["args"][1][2], soldier.global_position, 0.01, "stop am Ort des Soldaten")
	assert_true(soldier.is_detached(), "Befehle über den Invoker setzen ebenfalls eigenständig")
	assert_false(soldier.is_moving(), "nach Halt steht er")


# ---------------------------------------------------------------- SelectionModel: Einzelauswahl

func test_select_single_soldier() -> void:
	var selection := SelectionModel.new()
	var changed := watch(selection.changed)
	selection.select_soldier_only(soldier)
	assert_eq(selection.get_soldiers(), [soldier] as Array[Soldier], "ein einzelner Soldat")
	assert_eq(selection.get_squads().size(), 0, "kein Trupp")
	assert_false(selection.has(squad), "Trupp gilt nicht als ausgewählt")
	assert_true(selection.has_members_of(squad), "aber einer seiner Soldaten")
	assert_false(selection.has_members_of(enemies), "vom anderen Trupp keiner")
	assert_false(selection.is_empty(), "Auswahl nicht leer")
	assert_true(soldier._ring.visible, "sein Ring ist sichtbar")
	assert_false(_others()[0]._ring.visible, "die anderen Ringe nicht")
	assert_false(soldier.is_detached(), "Auswählen allein setzt nicht eigenständig")
	assert_eq(changed["count"], 1, "changed einmal")
	selection.clear()
	assert_false(soldier._ring.visible, "nach dem Abwählen Ring aus")
	assert_true(selection.is_empty(), "leer")


func test_selecting_squad_replaces_single_selection() -> void:
	var selection := SelectionModel.new()
	selection.select_soldier_only(soldier)
	selection.select_only(squad)
	assert_eq(selection.get_soldiers().size(), 0, "Einzelauswahl entfällt")
	assert_eq(selection.get_squads(), [squad] as Array[Squad], "Trupp gewählt")
	selection.select_soldier_only(soldier)
	assert_eq(selection.get_squads().size(), 0, "und umgekehrt")
	assert_false(_others()[0]._ring.visible, "Ringe des Trupps aus")
	selection.clear()


func test_toggle_soldier_adds_and_removes() -> void:
	var selection := SelectionModel.new()
	var second := squad.alive_soldiers()[5]
	selection.toggle_soldier(soldier)
	selection.toggle_soldier(second)
	assert_eq(selection.get_soldiers(), [soldier, second] as Array[Soldier], "zwei Soldaten in Auswahlreihenfolge")
	selection.toggle_soldier(soldier)
	assert_eq(selection.get_soldiers(), [second] as Array[Soldier], "erneutes Umschalten entfernt")
	assert_false(soldier._ring.visible, "Ring des Entfernten aus")
	selection.clear()


func test_toggle_soldier_dissolves_selected_squad() -> void:
	var selection := SelectionModel.new()
	selection.select_only(squad)
	selection.toggle_soldier(soldier)
	assert_false(selection.has(squad), "Trupp ist nicht mehr als Ganzes gewählt")
	assert_eq(selection.get_soldiers().size(), 7, "die übrigen sieben sind einzeln gewählt")
	assert_not_has(selection.get_soldiers(), soldier, "der Angeklickte ist entfernt")
	assert_false(soldier._ring.visible, "sein Ring ist aus")
	assert_true(_others()[0]._ring.visible, "die anderen Ringe sind an")
	selection.clear()


func test_toggle_detached_soldier_keeps_selected_squad() -> void:
	var selection := SelectionModel.new()
	squad.set_member_detached(soldier, true)
	selection.select_only(squad)
	selection.toggle_soldier(soldier)
	assert_true(selection.has(squad), "Trupp bleibt gewählt")
	assert_eq(selection.get_soldiers(), [soldier] as Array[Soldier], "der Eigenständige kommt einzeln dazu")
	selection.clear()


func test_set_selection_drops_duplicates_dead_and_members_of_selected_squads() -> void:
	var selection := SelectionModel.new()
	var dead := squad.alive_soldiers()[6]
	kill(dead)
	var enemy_soldier := enemies.alive_soldiers()[0]
	selection.set_selection([squad] as Array[Squad], [soldier, soldier, dead, enemy_soldier] as Array[Soldier])
	assert_eq(selection.get_squads(), [squad] as Array[Squad], "Trupp gewählt")
	assert_eq(selection.get_soldiers(), [enemy_soldier] as Array[Soldier],
			"Soldaten des gewählten Trupps zählen zum Trupp, Gefallene entfallen")
	selection.set_selection([] as Array[Squad], [soldier, soldier] as Array[Soldier])
	assert_eq(selection.get_soldiers(), [soldier] as Array[Soldier], "keine Dopplung")
	selection.clear()


func test_killed_soldier_leaves_selection() -> void:
	var selection := SelectionModel.new()
	selection.select_soldier_only(soldier)
	kill(soldier)
	assert_eq(selection.get_soldiers().size(), 0, "Gefallener ist nicht mehr ausgewählt")
	assert_true(selection.is_empty(), "Auswahl leer")
	assert_true(selection.as_order_receiver().is_empty(), "Befehlsempfänger leer")
	assert_false(soldier._ring.visible, "Ring des Gefallenen aus")


func test_selection_description() -> void:
	var selection := SelectionModel.new()
	assert_eq(selection.describe(), "Nichts ausgewählt", "leer")
	selection.select_only(squad)
	assert_eq(selection.describe(), "1. Trupp", "ein Trupp")
	selection.select_soldier_only(soldier)
	assert_eq(selection.describe(), "Schütze (1. Trupp)", "ein Soldat: Rolle und Trupp")
	selection.select_soldier_only(squad._soldiers[1])
	assert_eq(selection.describe(), "MG-Schütze (1. Trupp)", "MG-Schütze")
	selection.set_selection([] as Array[Squad], [soldier, squad._soldiers[0], squad._soldiers[1]] as Array[Soldier])
	assert_true(selection.describe().contains("3"), "drei einzelne Soldaten werden gezählt: %s" % selection.describe())
	assert_true(selection.describe().contains("Soldaten"), "und als Soldaten benannt: %s" % selection.describe())
	var friends := sandbox.spawn_squad("2. Trupp", Faction.Id.GERMAN, Vector3(40, 0, 50), Vector3.FORWARD, 8, true)
	selection.set_squads([squad, friends] as Array[Squad])
	assert_eq(selection.describe(), "2 Trupps", "zwei Trupps")
	squad.set_member_detached(soldier, true)
	selection.set_selection([friends] as Array[Squad], [soldier] as Array[Soldier])
	assert_eq(selection.describe(), "2. Trupp + Schütze (1. Trupp)", "Trupp und einzelner Soldat")
	selection.clear()


func test_single_soldiers_fan_out_narrowly() -> void:
	var selection := SelectionModel.new()
	var second := squad.alive_soldiers()[5]
	selection.set_selection([] as Array[Squad], [soldier, second] as Array[Soldier])
	assert_eq(SelectionModel.SOLDIER_SPACING, 2.5, "Abstand einzelner Soldaten 2,5 m")
	CommandInvoker.new().execute(MoveCommand.new(Vector3(0, 0, 0), Vector3.FORWARD, false), selection.as_order_receiver())
	var a := soldier.get_motor().get_destination()
	var b := second.get_motor().get_destination()
	assert_almost(a.distance_to(b), 2.5, 0.01, "Ziele 2,5 m auseinander")
	assert_almost((a + b) / 2.0, Vector3(0, 0, 0), 0.01, "um den Klickpunkt herum")
	assert_almost(a.z, b.z, 0.01, "quer zur Blickrichtung")
	assert_true(soldier.is_detached() and second.is_detached(), "beide sind jetzt eigenständig")
	assert_eq(squad.attached_soldiers().size(), 6, "sechs bleiben im Trupp")
	selection.clear()


func test_squad_and_single_soldier_receive_the_same_order() -> void:
	var friends := sandbox.spawn_squad("2. Trupp", Faction.Id.GERMAN, Vector3(40, 0, 50), Vector3.FORWARD, 8, true)
	var selection := SelectionModel.new()
	selection.set_selection([friends] as Array[Squad], [soldier] as Array[Soldier])
	var receiver := selection.as_order_receiver()
	assert_eq((receiver as OrderGroup).size(), 2, "Trupp und Untergruppe der Einzelnen")
	CommandInvoker.new().execute(StanceCommand.new(Stance.Id.PRONE), receiver)
	await wait_frames(2)
	assert_eq(soldier.get_stance(), Stance.Id.PRONE, "der Einzelne liegt")
	assert_eq(friends.alive_soldiers()[0].get_stance(), Stance.Id.PRONE, "der gewählte Trupp liegt")
	assert_eq(_others()[0].get_stance(), Stance.Id.STAND, "sein eigener, nicht gewählter Trupp steht")
	selection.clear()


func test_rejoin_members_of_selected_squads() -> void:
	var friends := sandbox.spawn_squad("2. Trupp", Faction.Id.GERMAN, Vector3(40, 0, 50), Vector3.FORWARD, 8, true)
	var outsider := friends.alive_soldiers()[2]
	squad.set_member_detached(soldier, true)
	friends.set_member_detached(outsider, true)
	var selection := SelectionModel.new()
	selection.set_selection([squad] as Array[Squad], [soldier, outsider] as Array[Soldier])
	assert_eq(selection.get_soldiers().size(), 2, "Vorbedingung: beide Eigenständigen einzeln gewählt")
	var changed := watch(selection.changed)
	selection.rejoin_members_of_selected_squads()
	assert_false(soldier.is_detached(), "der Eigenständige des gewählten Trupps ist eingegliedert")
	assert_true(outsider.is_detached(), "der des nicht gewählten Trupps bleibt eigenständig")
	assert_eq(selection.get_soldiers(), [outsider] as Array[Soldier], "er zählt jetzt zum Trupp, der andere bleibt einzeln")
	assert_true(selection.has(squad), "Trupp weiter gewählt")
	assert_eq(changed["count"], 1, "changed einmal")
	selection.rejoin_members_of_selected_squads()
	assert_eq(changed["count"], 1, "ohne Änderung kein weiteres changed")
	selection.clear()
