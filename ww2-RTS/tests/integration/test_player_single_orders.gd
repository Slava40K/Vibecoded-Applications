extends "res://tests/integration/qa_scene_case.gd"
## Integrationstests für die Spielersteuerung (PlayerController) mit echten Eingabe-
## Ereignissen in der kleinen Testwelt: Einzelauswahl per Doppelklick, eigenständige
## Soldaten, Eingliedern (Taste R), Rennen per Doppel-Rechtsklick, Halt, wartende Befehle
## (Bewegen/Rennen/Angreifen mit Linksklick als Ziel, Abbruch mit Rechtsklick oder Esc).
##
## Spezifikation: Doc-Kommentar in scripts/player/player_controller.gd („Steuerung“),
## docs/ARCHITEKTUR.md („Steuerung, Auswahl und HUD“), HANDOFF.md (Tasten R/Esc/H,
## order_issued mit run, stop, rejoin).

var squad: Squad
var enemies: Squad
var soldier: Soldier
var selection: SelectionModel
var issued: Dictionary


func before_each() -> void:
	await super()
	blind_vision()
	add_camera(Vector3.ZERO, 80.0)
	squad = sandbox.spawn_squad("1. Trupp", Faction.Id.GERMAN, Vector3(0, 0, 30), Vector3.FORWARD, 8, true)
	enemies = sandbox.spawn_squad("Feind 1", Faction.Id.SOVIET, Vector3(0, 0, -30), Vector3.BACK)
	# Feste Plätze: 3 m Abstand = gut 20 Pixel, damit Klicks eindeutig einen Soldaten treffen.
	var members := squad.alive_soldiers()
	for i in members.size():
		sandbox.place(members[i], Vector3(-14.0 + i * 4.0, 0, 30))
	soldier = members[3]
	await add_player_rig()
	selection = controller.get_selection()
	issued = watch(GameEvents.order_issued)


func after_each() -> void:
	if is_instance_valid(controller):
		controller.get_selection().clear()
	await super()


func _kinds() -> Array:
	var result: Array = []
	for args: Array in issued["args"]:
		result.append(args[0])
	return result


func _double_click_left(pos: Vector2, shift: bool = false) -> void:
	click(MOUSE_BUTTON_LEFT, pos, false, shift)
	click(MOUSE_BUTTON_LEFT, pos, true, shift)


func _markers() -> int:
	var count := 0
	for child in get_tree().current_scene.get_children():
		if child is OrderMarker:
			count += 1
	return count


# ---------------------------------------------------------------- Aufbau

func test_rig_matches_game_hud() -> void:
	assert_not_null(get_tree().current_scene, "Vorbedingung: es gibt eine aktuelle Szene für Zielmarkierungen")
	assert_true(hud.has_node("CommandBar"), "Befehlsleiste angelegt")
	assert_true(hud.has_node("SquadIcons"), "Trupp-Icons angelegt")
	assert_eq(hud.get_node("SquadIcons").get_index(), 0, "Icons liegen unter allen anderen Bedienelementen")
	assert_true(selection.is_empty(), "anfangs nichts gewählt")
	assert_eq(controller.get_pending_order(), &"", "kein wartender Befehl")
	assert_eq(controller.get_invoker().get_history().size(), 0, "leeres Protokoll")
	var pixels := screen_of(squad.alive_soldiers()[0]).distance_to(screen_of(squad.alive_soldiers()[1]))
	assert_true(pixels > UnitPicker.PICK_RADIUS_PX, "Vorbedingung: Soldaten liegen auf dem Bildschirm weiter auseinander als der Klickradius (%.0f px)" % pixels)


# ---------------------------------------------------------------- Auswahl per Klick

func test_click_selects_whole_squad() -> void:
	click(MOUSE_BUTTON_LEFT, screen_of(soldier))
	assert_eq(selection.get_squads(), [squad] as Array[Squad], "Linksklick auf einen Soldaten wählt seinen Trupp")
	assert_eq(selection.get_soldiers().size(), 0, "keine Einzelauswahl")


func test_double_click_selects_single_soldier() -> void:
	_double_click_left(screen_of(soldier))
	assert_eq(selection.get_soldiers(), [soldier] as Array[Soldier], "Doppelklick wählt nur diesen Soldaten")
	assert_eq(selection.get_squads().size(), 0, "der Trupp ist nicht gewählt")
	assert_false(soldier.is_detached(), "Auswählen allein setzt ihn noch nicht eigenständig")
	assert_true(soldier._ring.visible, "sein Ring ist an")
	assert_false(squad.alive_soldiers()[4]._ring.visible, "der Ring des Nachbarn ist aus")


func test_shift_double_click_adds_and_removes_soldiers() -> void:
	var second := squad.alive_soldiers()[5]
	_double_click_left(screen_of(soldier))
	click(MOUSE_BUTTON_LEFT, screen_of(second), true, true)
	assert_eq(selection.get_soldiers(), [soldier, second] as Array[Soldier], "Shift + Doppelklick fügt hinzu")
	click(MOUSE_BUTTON_LEFT, screen_of(soldier), true, true)
	assert_eq(selection.get_soldiers(), [second] as Array[Soldier], "Shift + Doppelklick entfernt wieder")


func test_shift_double_click_dissolves_selected_squad() -> void:
	click(MOUSE_BUTTON_LEFT, screen_of(soldier))
	click(MOUSE_BUTTON_LEFT, screen_of(soldier), true, true)
	assert_false(selection.has(squad), "Trupp in Einzelsoldaten aufgelöst")
	assert_eq(selection.get_soldiers().size(), 7, "sieben einzeln gewählt")
	assert_not_has(selection.get_soldiers(), soldier, "der Angeklickte nicht")


func test_double_click_on_empty_ground_selects_nothing_new() -> void:
	_double_click_left(screen_of(soldier))
	click(MOUSE_BUTTON_LEFT, screen_of_ground(Vector3(40, 0, -10)), true)
	assert_eq(selection.get_soldiers(), [soldier] as Array[Soldier], "Doppelklick ins Leere ändert die Einzelauswahl nicht")


func test_click_on_detached_soldier_selects_only_him() -> void:
	squad.set_member_detached(soldier, true)
	click(MOUSE_BUTTON_LEFT, screen_of(soldier))
	assert_eq(selection.get_soldiers(), [soldier] as Array[Soldier], "Klick auf einen Eigenständigen wählt nur ihn")
	assert_eq(selection.get_squads().size(), 0, "nicht seinen Trupp")
	click(MOUSE_BUTTON_LEFT, screen_of(squad.alive_soldiers()[5]))
	assert_eq(selection.get_squads(), [squad] as Array[Squad], "Klick auf einen Truppsoldaten wählt den Trupp")
	assert_eq(selection.get_soldiers().size(), 0, "die Einzelauswahl entfällt")
	assert_false(soldier._ring.visible, "Truppauswahl zeigt den Ring des Eigenständigen nicht")


# ---------------------------------------------------------------- Auswahlrahmen

func test_box_around_whole_squad_selects_squad_and_detached_separately() -> void:
	squad.set_member_detached(soldier, true)
	var members := squad.alive_soldiers()
	var from := screen_of(members[0]) - Vector2(15, 15)
	var to := screen_of(members[7]) + Vector2(15, 15)
	click(MOUSE_BUTTON_LEFT, from, false, false, to)
	assert_eq(selection.get_squads(), [squad] as Array[Squad], "alle nicht Eigenständigen im Rahmen: der Trupp")
	assert_eq(selection.get_soldiers(), [soldier] as Array[Soldier], "der Eigenständige einzeln")


func test_box_around_part_of_squad_selects_soldiers() -> void:
	var members := squad.alive_soldiers()
	var from := screen_of(members[0]) - Vector2(15, 15)
	var to := screen_of(members[2]) + Vector2(15, 15)
	click(MOUSE_BUTTON_LEFT, from, false, false, to)
	assert_eq(selection.get_squads().size(), 0, "nur ein Teil im Rahmen: kein Trupp")
	assert_eq(selection.get_soldiers(), [members[0], members[1], members[2]] as Array[Soldier], "genau die drei Soldaten im Rahmen")


func test_box_does_not_select_enemies() -> void:
	var foes := enemies.alive_soldiers()
	var from := screen_of(foes[0]) - Vector2(300, 60)
	var to := screen_of(foes[0]) + Vector2(300, 60)
	click(MOUSE_BUTTON_LEFT, from, false, false, to)
	assert_true(selection.is_empty(), "Gegner lassen sich nicht auswählen")


func test_shift_box_adds_to_selection() -> void:
	var members := squad.alive_soldiers()
	_double_click_left(screen_of(members[7]))
	var from := screen_of(members[0]) - Vector2(15, 15)
	var to := screen_of(members[1]) + Vector2(15, 15)
	click(MOUSE_BUTTON_LEFT, from, false, true, to)
	assert_eq(selection.get_soldiers(), [members[7], members[0], members[1]] as Array[Soldier], "Shift + Rahmen fügt hinzu")


# ---------------------------------------------------------------- Einzelbefehle

func test_right_click_orders_only_the_selected_soldier() -> void:
	_double_click_left(screen_of(soldier))
	var target := Vector3(20, 0, 0)
	click(MOUSE_BUTTON_RIGHT, screen_of_ground(target))
	assert_true(soldier.is_detached(), "der Einzelbefehl setzt ihn eigenständig")
	assert_true(soldier.is_moving(), "er marschiert")
	assert_true(soldier.get_motor().get_destination().distance_to(target) < 1.0, "zum angeklickten Punkt (%s)" % soldier.get_motor().get_destination())
	for member in squad.attached_soldiers():
		assert_false(member.is_moving(), "%s bleibt stehen" % member.name)
	assert_eq(_kinds(), [&"move"], "order_issued: move")
	assert_eq(selection.get_soldiers(), [soldier] as Array[Soldier], "er bleibt ausgewählt")


func test_stance_key_for_single_soldier() -> void:
	_double_click_left(screen_of(soldier))
	key(KEY_X)
	await wait_frames(2)
	assert_eq(soldier.get_stance(), Stance.Id.PRONE, "X: der Einzelne liegt")
	assert_true(soldier.is_detached(), "und ist eigenständig")
	assert_eq(squad.alive_soldiers()[4].get_stance(), Stance.Id.STAND, "der Trupp steht weiter")
	assert_eq(_kinds(), [&"stance"], "order_issued: stance")


func test_hold_fire_key_for_single_soldier() -> void:
	squad.execute_fire_mode(false)
	_double_click_left(screen_of(soldier))
	key(KEY_H)
	assert_true(soldier.is_holding_fire(), "H: der Einzelne hält Feuer")
	assert_false(squad.is_holding_fire(), "der Trupp hat weiter Feuer frei")
	assert_eq(_kinds(), [&"hold_fire"], "order_issued: hold_fire")
	key(KEY_H)
	assert_false(soldier.is_holding_fire(), "H erneut: Feuer frei")
	assert_eq(_kinds(), [&"hold_fire", &"fire_at_will"], "order_issued: fire_at_will")


func test_squad_order_leaves_detached_soldier_alone() -> void:
	_double_click_left(screen_of(soldier))
	key(KEY_X)
	click(MOUSE_BUTTON_LEFT, screen_of(squad.alive_soldiers()[5]))
	assert_eq(selection.get_squads(), [squad] as Array[Squad], "Vorbedingung: Trupp gewählt")
	click(MOUSE_BUTTON_RIGHT, screen_of_ground(Vector3(0, 0, 0)))
	assert_false(soldier.is_moving(), "der Eigenständige marschiert nicht mit")
	assert_true(soldier.is_detached(), "und bleibt eigenständig")
	assert_true(squad.alive_soldiers()[5].is_moving(), "der Trupp marschiert")


# ---------------------------------------------------------------- Eingliedern (R)

func test_r_key_rejoins_selected_soldier() -> void:
	_double_click_left(screen_of(soldier))
	key(KEY_X)
	assert_true(soldier.is_detached(), "Vorbedingung: eigenständig")
	key(KEY_R)
	assert_false(soldier.is_detached(), "R gliedert den ausgewählten Soldaten wieder ein")
	assert_eq(_kinds(), [&"stance", &"rejoin"], "order_issued: rejoin")
	assert_true(controller.get_invoker().get_history().back() is RejoinCommand, "RejoinCommand im Protokoll")
	assert_eq(issued["args"][1][1], Faction.Id.GERMAN, "Partei des Befehls")


func test_r_key_with_squad_selected_rejoins_its_detached_soldiers() -> void:
	squad.set_member_detached(soldier, true)
	squad.set_member_detached(squad.alive_soldiers()[6], true)
	click(MOUSE_BUTTON_LEFT, screen_of(squad.alive_soldiers()[0]))
	key(KEY_R)
	assert_eq(squad.detached_soldiers().size(), 0, "R mit gewähltem Trupp gliedert alle seine Eigenständigen ein")
	assert_eq(_kinds(), [&"rejoin"], "order_issued: rejoin")


func test_r_key_without_selection_does_nothing() -> void:
	squad.set_member_detached(soldier, true)
	key(KEY_R)
	assert_true(soldier.is_detached(), "ohne Auswahl bleibt er eigenständig")
	assert_eq(issued["count"], 0, "kein order_issued")
	assert_eq(controller.get_invoker().get_history().size(), 0, "kein Befehl im Protokoll")


func test_order_to_squad_and_its_detached_soldier_rejoins_him() -> void:
	squad.set_member_detached(soldier, true)
	selection.set_selection([squad] as Array[Squad], [soldier] as Array[Soldier])
	assert_eq(selection.get_soldiers(), [soldier] as Array[Soldier], "Vorbedingung: Eigenständiger zusätzlich gewählt")
	key(KEY_C)
	await wait_frames(2)
	assert_false(soldier.is_detached(), "zusammen mit seinem Trupp befehligt: automatisch eingegliedert")
	assert_eq(selection.get_soldiers().size(), 0, "er zählt jetzt zum Trupp")
	assert_eq(soldier.get_stance(), Stance.Id.CROUCH, "und führt den Truppbefehl aus")
	assert_eq(squad.alive_soldiers()[0].get_stance(), Stance.Id.CROUCH, "wie die anderen")


# ---------------------------------------------------------------- Rennen (Doppel-Rechtsklick)

func test_double_right_click_makes_squad_run() -> void:
	click(MOUSE_BUTTON_LEFT, screen_of(soldier))
	var pos := screen_of_ground(Vector3(10, 0, -10))
	var markers_before := _markers()
	click(MOUSE_BUTTON_RIGHT, pos)
	assert_false(soldier.is_running(), "erster Rechtsklick: gehen")
	assert_eq(_markers(), markers_before + 1, "erster Klick setzt eine Zielmarkierung")
	click(MOUSE_BUTTON_RIGHT, pos, true)
	var history := controller.get_invoker().get_history()
	assert_eq(history.size(), 2, "zwei Befehle im Protokoll")
	if history.size() == 2:
		var walk := history[0] as MoveCommand
		var run := history[1] as MoveCommand
		assert_false(walk.run, "erster Befehl: gehen")
		assert_true(run.run, "zweiter Befehl: rennen")
		assert_almost(run.target, walk.target, 0.001, "dasselbe Ziel")
		assert_almost(run.facing, walk.facing, 0.001, "dieselbe Blickrichtung")
		assert_eq(run.use_cover, walk.use_cover, "dieselbe Deckungswahl")
	assert_eq(_kinds(), [&"move", &"run"], "order_issued: move, dann run")
	assert_eq(issued["args"][1][1], Faction.Id.GERMAN, "run: Partei")
	assert_almost(issued["args"][1][2], Vector3(10, 0, -10), 1.0, "run: Zielpunkt")
	for member in squad.alive_soldiers():
		assert_true(member.is_running(), "%s rennt" % member.name)
	assert_eq(_markers(), markers_before + 1, "der Doppelklick setzt keine zweite Markierung")


func test_double_right_click_run_speed() -> void:
	_double_click_left(screen_of(soldier))
	var pos := screen_of_ground(Vector3(2, 0, -30))
	click(MOUSE_BUTTON_RIGHT, pos, false, false, Vector2(-1, -1), true)  # Alt: ohne Deckungssuche
	click(MOUSE_BUTTON_RIGHT, pos, true, false, Vector2(-1, -1), true)
	assert_true(soldier.is_running(), "der einzelne Soldat rennt")
	await wait_seconds(0.5)
	var start := soldier.global_position
	await wait_seconds(2.0)
	assert_almost(start.distance_to(soldier.global_position) / 2.0, 4.5, 0.15, "mit 4,5 m/s")
	assert_eq(soldier.get_stance(), Stance.Id.STAND, "aufrecht")


func test_single_right_click_walks() -> void:
	click(MOUSE_BUTTON_LEFT, screen_of(soldier))
	click(MOUSE_BUTTON_RIGHT, screen_of_ground(Vector3(10, 0, -10)))
	for member in squad.alive_soldiers():
		assert_true(member.is_moving(), "%s marschiert" % member.name)
		assert_false(member.is_running(), "%s rennt nicht" % member.name)
	assert_eq(_kinds(), [&"move"], "order_issued: move")


func test_double_right_click_without_previous_march_walks() -> void:
	click(MOUSE_BUTTON_LEFT, screen_of(soldier))
	click(MOUSE_BUTTON_RIGHT, screen_of_ground(Vector3(10, 0, -10)), true)
	assert_eq(_kinds(), [&"move"], "ohne vorherigen Marschbefehl ist auch ein Doppelklick ein Gehbefehl")
	assert_false(soldier.is_running(), "kein Rennen")


func test_right_click_without_selection_gives_no_order() -> void:
	var pos := screen_of_ground(Vector3(10, 0, -10))
	click(MOUSE_BUTTON_RIGHT, pos)
	click(MOUSE_BUTTON_RIGHT, pos, true)
	assert_eq(issued["count"], 0, "ohne Auswahl kein Befehl")
	assert_eq(controller.get_invoker().get_history().size(), 0, "leeres Protokoll")


# ---------------------------------------------------------------- Halt

func test_stop_request_halts_selection() -> void:
	click(MOUSE_BUTTON_LEFT, screen_of(soldier))
	click(MOUSE_BUTTON_RIGHT, screen_of_ground(Vector3(10, 0, -10)))
	await wait_seconds(0.5)
	controller.request_stop()
	for member in squad.alive_soldiers():
		assert_false(member.is_moving(), "%s hält" % member.name)
	assert_eq(_kinds(), [&"move", &"stop"], "order_issued: stop")
	assert_true(controller.get_invoker().get_history().back() is StopCommand, "StopCommand im Protokoll")


func test_stop_request_without_selection_does_nothing() -> void:
	controller.request_stop()
	controller.request_stance(Stance.Id.PRONE)
	controller.request_rejoin()
	controller.request_toggle_hold_fire()
	controller.request_attack(enemies)
	controller.request_attack(null)
	assert_eq(issued["count"], 0, "ohne Auswahl lösen Wünsche keinen Befehl aus")


# ---------------------------------------------------------------- wartende Befehle

func test_pending_move_is_executed_by_left_click() -> void:
	click(MOUSE_BUTTON_LEFT, screen_of(soldier))
	var pending := watch(controller.pending_order_changed)
	controller.request_pending_order(&"move")
	assert_eq(controller.get_pending_order(), &"move", "Bewegen wartet auf ein Ziel")
	assert_eq(pending["args"], [[&"move"]], "pending_order_changed(move)")
	click(MOUSE_BUTTON_LEFT, screen_of_ground(Vector3(20, 0, 0)))
	var command := controller.get_invoker().get_history().back() as MoveCommand
	assert_not_null(command, "Linksklick führt den Bewegungsbefehl aus")
	if command:
		assert_false(command.run, "gehen")
		assert_almost(command.target, Vector3(20, 0, 0), 1.0, "Ziel ist der angeklickte Punkt")
	assert_eq(controller.get_pending_order(), &"", "danach wartet nichts mehr")
	assert_eq(pending["args"], [[&"move"], [&""]], "pending_order_changed(leer)")
	assert_eq(selection.get_squads(), [squad] as Array[Squad], "der Zielklick ändert die Auswahl nicht")
	assert_eq(_kinds(), [&"move"], "order_issued: move")


func test_pending_run_is_executed_by_left_click() -> void:
	click(MOUSE_BUTTON_LEFT, screen_of(soldier))
	controller.request_pending_order(&"run")
	click(MOUSE_BUTTON_LEFT, screen_of_ground(Vector3(20, 0, 0)))
	var command := controller.get_invoker().get_history().back() as MoveCommand
	assert_true(command != null and command.run, "Rennen aus der Leiste: MoveCommand mit run")
	assert_eq(_kinds(), [&"run"], "order_issued: run")
	for member in squad.alive_soldiers():
		assert_true(member.is_running(), "%s rennt" % member.name)
	assert_eq(controller.get_pending_order(), &"", "danach wartet nichts mehr")


func test_pending_order_is_cancelled_by_right_click() -> void:
	click(MOUSE_BUTTON_LEFT, screen_of(soldier))
	controller.request_pending_order(&"move")
	click(MOUSE_BUTTON_RIGHT, screen_of_ground(Vector3(20, 0, 0)))
	assert_eq(controller.get_pending_order(), &"", "Rechtsklick bricht ab")
	assert_eq(issued["count"], 0, "und erteilt selbst keinen Befehl")
	assert_false(soldier.is_moving(), "niemand marschiert")


func test_pending_order_is_cancelled_by_escape() -> void:
	click(MOUSE_BUTTON_LEFT, screen_of(soldier))
	controller.request_pending_order(&"attack")
	key(KEY_ESCAPE)
	assert_eq(controller.get_pending_order(), &"", "Esc bricht ab")
	assert_eq(selection.get_squads(), [squad] as Array[Squad], "die Auswahl bleibt")
	assert_eq(issued["count"], 0, "kein Befehl")


func test_requesting_same_pending_order_twice_cancels() -> void:
	var pending := watch(controller.pending_order_changed)
	controller.request_pending_order(&"run")
	controller.request_pending_order(&"run")
	assert_eq(controller.get_pending_order(), &"", "erneutes Anfordern bricht ab")
	controller.request_pending_order(&"move")
	controller.request_pending_order(&"attack")
	assert_eq(controller.get_pending_order(), &"attack", "ein anderer Befehl ersetzt den wartenden")
	controller.request_pending_order(&"tanzen")
	assert_eq(controller.get_pending_order(), &"", "unbekannter Befehl bricht ab")
	controller.cancel_pending_order()
	assert_eq(pending["args"], [[&"run"], [&""], [&"move"], [&"attack"], [&""]], "Meldungen in dieser Reihenfolge, kein doppeltes Abbrechen")


func test_pending_order_with_empty_selection_is_cancelled_by_click() -> void:
	controller.request_pending_order(&"move")
	click(MOUSE_BUTTON_LEFT, screen_of_ground(Vector3(20, 0, 0)))
	assert_eq(controller.get_pending_order(), &"", "ohne Auswahl wird der wartende Befehl verworfen")
	assert_eq(issued["count"], 0, "kein Befehl")


func test_pending_attack_needs_a_discovered_enemy() -> void:
	VisionService.set_detection_model(RealisticDetection.new())
	click(MOUSE_BUTTON_LEFT, screen_of(soldier))
	var foe := enemies.alive_soldiers()[3]
	assert_true(await wait_seen(soldier, foe), "Vorbedingung: Gegner entdeckt")
	controller.request_pending_order(&"attack")
	click(MOUSE_BUTTON_LEFT, screen_of_ground(Vector3(60, 0, 10)))
	assert_eq(controller.get_pending_order(), &"attack", "Klick ins Leere: der Befehl wartet weiter")
	assert_eq(issued["count"], 0, "noch kein Befehl")
	click(MOUSE_BUTTON_LEFT, screen_of(foe))
	var command := controller.get_invoker().get_history().back() as AttackCommand
	assert_not_null(command, "Klick auf den Gegner: AttackCommand")
	if command:
		assert_eq(command.get_target(), enemies, "richtiger Zieltrupp")
	assert_eq(squad.get_focus_target(), enemies, "Trupp konzentriert das Feuer")
	assert_eq(controller.get_pending_order(), &"", "danach wartet nichts mehr")
	assert_eq(_kinds(), [&"attack"], "order_issued: attack")
	squad.execute_fire_mode(true)


func test_pending_attack_ignores_undiscovered_enemy() -> void:
	click(MOUSE_BUTTON_LEFT, screen_of(soldier))
	controller.request_pending_order(&"attack")
	click(MOUSE_BUTTON_LEFT, screen_of(enemies.alive_soldiers()[3]))
	assert_eq(controller.get_pending_order(), &"attack", "unentdeckter Gegner ist kein Ziel: der Befehl wartet weiter")
	assert_null(squad.get_focus_target(), "kein Zieltrupp")
	assert_eq(issued["count"], 0, "kein Befehl")


# ---------------------------------------------------------------- Angriff per Rechtsklick

func test_right_click_on_discovered_enemy_attacks_with_single_soldier() -> void:
	VisionService.set_detection_model(RealisticDetection.new())
	_double_click_left(screen_of(soldier))
	var foe := enemies.alive_soldiers()[3]
	assert_true(await wait_seen(soldier, foe), "Vorbedingung: Gegner entdeckt")
	click(MOUSE_BUTTON_RIGHT, screen_of(foe))
	assert_eq(_kinds(), [&"attack"], "order_issued: attack")
	assert_eq(soldier.get_focus_target(), enemies, "der Einzelne hat den Zieltrupp")
	assert_true(soldier.is_detached(), "und ist eigenständig")
	assert_null(squad.get_focus_target(), "der Trupp hat kein Ziel")
	assert_true(squad.is_holding_fire(), "der Trupp hält weiter Feuer")
	assert_false(soldier.is_moving(), "ein Angriffsbefehl ist kein Marschbefehl")
	SoldierOrderAdapter.new(soldier).receive_fire_mode(true)


func test_right_click_on_undiscovered_enemy_is_a_move_order() -> void:
	click(MOUSE_BUTTON_LEFT, screen_of(soldier))
	click(MOUSE_BUTTON_RIGHT, screen_of(enemies.alive_soldiers()[3]))
	assert_eq(_kinds(), [&"move"], "unentdeckter Gegner lässt sich nicht anklicken: Marschbefehl")
	assert_null(squad.get_focus_target(), "kein Zieltrupp")
