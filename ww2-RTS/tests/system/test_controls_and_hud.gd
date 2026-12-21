extends "res://tests/framework/map_case.gd"
## Block D (und Auswahlrahmen aus Block B): Steuerung und HUD auf der echten Karte.
## Spezifikation: docs/ARCHITEKTUR.md, „Befehlsleiste", „Rennen", „Einzelbefehle".

var pc: PlayerController
var sel: SelectionModel
var s1: Squad
var s2: Squad


## Seit dem Verstärkungssystem beginnt der Spieler mit einem Trupp; die Tests
## dieser Suite brauchen zwei (Mehrfachauswahl, Icons, Rahmen).
func before_all() -> void:
	await super.before_all()
	await add_player_squad()


func before_each() -> void:
	pc = player_controller()
	sel = pc.get_selection()
	s1 = player_squads()[0]
	s2 = player_squads()[1]
	pc.cancel_pending_order()
	sel.clear()
	for squad in player_squads():
		squad.execute_rejoin()
		squad.execute_stop()
		squad.execute_fire_mode(false)
		squad.execute_attack(null)
		squad.execute_stance(Stance.Id.CROUCH)
	for squad in enemy_squads():
		squad.execute_fire_mode(true)
	await _look_at_point((s1.get_center() + s2.get_center()) / 2.0)


func _hud() -> Node:
	return pc._selection_box.get_parent()


func _bar() -> CommandBar:
	return _hud().get_node("CommandBar") as CommandBar


func _icons() -> SquadIconLayer:
	return _hud().get_node("SquadIcons") as SquadIconLayer


func _icon_of(squad: Squad) -> SquadIcon:
	return _icons()._icons[squad] as SquadIcon


func _button(text: String) -> Button:
	for button: Button in _bar()._all_buttons:
		if button.text == text:
			return button
	return null


func _reveal(enemy: Squad) -> void:
	for soldier in enemy.alive_soldiers():
		s1.get_knowledge().report_seen(soldier, VisionService.now())


func _key(keycode: Key) -> void:
	var down := InputEventKey.new()
	down.physical_keycode = keycode
	down.keycode = keycode
	down.pressed = true
	pc._unhandled_input(down)
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	pc._unhandled_input(up)


func _mouse(button: MouseButton, pos: Vector2, pressed: bool, double: bool = false, shift: bool = false) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = pos
	event.pressed = pressed
	event.double_click = double
	event.shift_pressed = shift
	return event


func _click(button: MouseButton, pos: Vector2, double: bool = false, shift: bool = false) -> void:
	pc._unhandled_input(_mouse(button, pos, true, double, shift))
	pc._unhandled_input(_mouse(button, pos, false, false, shift))


func _drag(from: Vector2, to: Vector2, shift: bool = false) -> void:
	pc._unhandled_input(_mouse(MOUSE_BUTTON_LEFT, from, true, false, shift))
	var motion := InputEventMouseMotion.new()
	motion.position = to
	pc._unhandled_input(motion)
	pc._unhandled_input(_mouse(MOUSE_BUTTON_LEFT, to, false, false, shift))


func _screen_of(soldier: Soldier) -> Vector2:
	return camera().unproject_position(soldier.global_position + Vector3.UP)


func _ground(world: Vector3) -> Vector2:
	return camera().unproject_position(world)


func _look_at_point(p: Vector3) -> void:
	var rig := camera().get_parent().get_parent() as Node3D
	rig.global_position = Vector3(p.x, rig.global_position.y, p.z)
	await wait_frames(3)


## Bildschirmrechteck um die Soldaten [param soldiers] (mit Rand).
func _rect_around(soldiers: Array[Soldier], margin: float = 8.0) -> Rect2:
	var rect := Rect2(_screen_of(soldiers[0]), Vector2.ZERO)
	for soldier in soldiers:
		rect = rect.expand(_screen_of(soldier))
	return rect.grow(margin)


func _moving(soldier: Soldier) -> bool:
	return soldier.get_state() is SoldierMovingState


func _last_command() -> UnitCommand:
	var history := pc.get_invoker().get_history()
	return history[-1] if not history.is_empty() else null


# --- request_* ---------------------------------------------------------------

func test_request_stance_applies_to_selection() -> void:
	sel.select_only(s1)
	pc.request_stance(Stance.Id.PRONE)
	await wait_frames(5)
	for s in s1.alive_soldiers():
		assert_eq(s.get_stance(), Stance.Id.PRONE, "gewählter Trupp liegt")
	assert_ne(s2.alive_soldiers()[0].get_stance(), Stance.Id.PRONE, "anderer Trupp nicht")
	pc.request_stance(Stance.Id.CROUCH)
	await wait_frames(5)
	assert_eq(s1.alive_soldiers()[0].get_stance(), Stance.Id.CROUCH, "Hocken")
	assert_true(_last_command() is StanceCommand, "StanceCommand im Verlauf")


func test_request_without_selection_does_nothing() -> void:
	var w := watch(GameEvents.order_issued)
	pc.request_stance(Stance.Id.PRONE)
	pc.request_toggle_hold_fire()
	pc.request_rejoin()
	pc.request_stop()
	pc.request_attack(enemy_squads()[0])
	assert_eq(w.count, 0, "ohne Auswahl kein Befehl")


func test_request_toggle_hold_fire() -> void:
	sel.select_only(s1)
	assert_false(s1.is_holding_fire(), "Vorbedingung: Feuer frei")
	pc.request_toggle_hold_fire()
	assert_true(s1.is_holding_fire(), "erster Aufruf: Feuer halten")
	assert_false(s2.is_holding_fire(), "anderer Trupp unberührt")
	pc.request_toggle_hold_fire()
	assert_false(s1.is_holding_fire(), "zweiter Aufruf: Feuer frei")


func test_request_stop_halts_selection() -> void:
	sel.set_squads([s1, s2] as Array[Squad])
	s1.execute_move(s1.get_center() + Vector3(0, 0, -30), Vector3.FORWARD, false)
	s2.execute_move(s2.get_center() + Vector3(0, 0, -30), Vector3.FORWARD, false)
	await wait_frames(10)
	sel.select_only(s1)
	var w := watch(GameEvents.order_issued)
	pc.request_stop()
	assert_false(_moving(s1.alive_soldiers()[0]), "gewählter Trupp steht")
	assert_true(_moving(s2.alive_soldiers()[0]), "nicht gewählter Trupp marschiert weiter")
	assert_eq(w.args[-1][0], &"stop", "Befehlsart stop gemeldet")


func test_request_rejoin_attaches_single_soldiers() -> void:
	var a: Soldier = s1.alive_soldiers()[0]
	var b: Soldier = s1.alive_soldiers()[1]
	s1.set_member_detached(a, true)
	s1.set_member_detached(b, true)
	sel.select_soldier_only(a)
	pc.request_rejoin()
	assert_false(a.is_detached(), "gewählter Soldat ist eingegliedert")
	assert_true(b.is_detached(), "nicht gewählter bleibt eigenständig")
	sel.select_only(s1)
	pc.request_rejoin()
	assert_false(b.is_detached(), "Eingliedern am Trupp holt alle zurück")


func test_request_attack_sets_focus() -> void:
	var enemy := enemy_squads()[0]
	sel.select_only(s1)
	pc.request_attack(null)
	assert_null(s1.get_focus_target(), "null wird ignoriert")
	pc.request_attack(enemy)
	assert_eq(s1.get_focus_target(), enemy, "Ziel gesetzt")
	assert_null(s2.get_focus_target(), "anderer Trupp ohne Ziel")
	assert_true(_last_command() is AttackCommand, "AttackCommand im Verlauf")


func test_order_to_squad_rejoins_selected_single_members() -> void:
	var a: Soldier = s1.alive_soldiers()[0]
	s1.set_member_detached(a, true)
	sel.set_selection([s1] as Array[Squad], [a] as Array[Soldier])
	pc.request_stance(Stance.Id.PRONE)
	assert_false(a.is_detached(), "Trupp und sein Soldat gewählt: Soldat zählt wieder zum Trupp")
	assert_eq(sel.get_soldiers().size(), 0, "keine Einzelauswahl mehr")


# --- wartender Befehl ----------------------------------------------------------

func test_pending_order_cycle() -> void:
	var w := watch(pc.pending_order_changed)
	assert_eq(pc.get_pending_order(), &"", "anfangs wartet nichts")
	for kind: StringName in [&"move", &"run", &"attack"]:
		pc.request_pending_order(kind)
		assert_eq(pc.get_pending_order(), kind, "wartet: %s" % kind)
		assert_eq(w.args[-1][0], kind, "Signal nennt die Art")
	pc.request_pending_order(&"attack")
	assert_eq(pc.get_pending_order(), &"", "dieselbe Art erneut: abgebrochen")
	assert_eq(w.args[-1][0], &"", "Signal mit leerer Art")
	pc.request_pending_order(&"move")
	pc.request_pending_order(&"tanzen")
	assert_eq(pc.get_pending_order(), &"", "unbekannte Art bricht ab")
	var count: int = w.count
	pc.cancel_pending_order()
	assert_eq(w.count, count, "Abbrechen ohne wartenden Befehl meldet nichts")
	assert_eq(PlayerController.PENDING_ORDERS.size(), 3, "drei wartende Befehlsarten")


func test_escape_cancels_pending_order() -> void:
	sel.select_only(s1)
	pc.request_pending_order(&"attack")
	_key(KEY_ESCAPE)
	assert_eq(pc.get_pending_order(), &"", "Esc bricht ab")


func test_right_click_cancels_pending_order_without_moving() -> void:
	sel.select_only(s1)
	pc.request_pending_order(&"attack")
	var w := watch(GameEvents.order_issued)
	_click(MOUSE_BUTTON_RIGHT, _ground(s1.get_center() + Vector3(0, 0, -20)))
	assert_eq(pc.get_pending_order(), &"", "Rechtsklick bricht ab")
	assert_eq(w.count, 0, "und löst keinen Befehl aus")
	assert_false(_moving(s1.alive_soldiers()[0]), "niemand marschiert")


func test_pending_attack_waits_for_left_click_on_seen_enemy() -> void:
	var enemy := enemy_squads()[0]
	sel.select_only(s1)
	pc.request_pending_order(&"attack")
	_click(MOUSE_BUTTON_LEFT, _ground(s1.get_center() + Vector3(0, 0, -20)))
	assert_eq(pc.get_pending_order(), &"attack", "Klick ins Leere: Befehl wartet weiter")
	assert_true(sel.has(s1), "Auswahl bleibt erhalten")
	assert_null(s1.get_focus_target(), "noch kein Ziel")
	await _look_at_point(enemy.get_center())
	var target: Soldier = enemy.alive_soldiers()[0]
	_click(MOUSE_BUTTON_LEFT, _screen_of(target))
	assert_null(s1.get_focus_target(), "ungesehener Feind ist nicht angreifbar")
	assert_eq(pc.get_pending_order(), &"attack", "Befehl wartet weiter")
	_reveal(enemy)
	_click(MOUSE_BUTTON_LEFT, _screen_of(target))
	assert_eq(s1.get_focus_target(), enemy, "Linksklick auf gesehenen Feind greift an")
	assert_eq(pc.get_pending_order(), &"", "Befehl ist erledigt")


func test_pending_move_and_run_use_left_click() -> void:
	sel.select_only(s1)
	var dest := s1.get_center() + Vector3(0, 0, -25)
	pc.request_pending_order(&"move")
	_click(MOUSE_BUTTON_LEFT, _ground(dest))
	assert_eq(pc.get_pending_order(), &"", "erledigt")
	assert_true(_moving(s1.alive_soldiers()[0]), "Trupp marschiert")
	assert_false(s1.alive_soldiers()[0].is_running(), "gehend")
	assert_true(sel.has(s1), "Auswahl bleibt")
	pc.request_pending_order(&"run")
	_click(MOUSE_BUTTON_LEFT, _ground(dest))
	assert_true(s1.alive_soldiers()[0].is_running(), "Rennen per Knopf und Linksklick")
	assert_eq((_last_command() as MoveCommand).get_order_kind(), &"run", "Befehlsart run")


func test_pending_order_without_selection_is_cancelled_on_click() -> void:
	pc.request_pending_order(&"move")
	var w := watch(GameEvents.order_issued)
	_click(MOUSE_BUTTON_LEFT, _ground(s1.get_center() + Vector3(0, 0, -25)))
	assert_eq(pc.get_pending_order(), &"", "ohne Auswahl: abgebrochen")
	assert_eq(w.count, 0, "kein Befehl")


# --- Eingaben ------------------------------------------------------------------

func test_double_right_click_runs() -> void:
	sel.select_only(s1)
	var pos := _ground(s1.get_center() + Vector3(0, 0, -30))
	var w := watch(GameEvents.order_issued)
	_click(MOUSE_BUTTON_RIGHT, pos)
	assert_true(_moving(s1.alive_soldiers()[0]), "erster Klick: marschiert")
	assert_false(s1.alive_soldiers()[0].is_running(), "gehend")
	var first := _last_command() as MoveCommand
	_click(MOUSE_BUTTON_RIGHT, pos, true)
	for s in s1.alive_soldiers():
		assert_true(s.is_running(), "Doppel-Rechtsklick: rennt")
	var second := _last_command() as MoveCommand
	assert_true(second.run, "zweiter Befehl mit run = true")
	assert_almost(second.target.distance_to(first.target), 0.0, 0.01, "dasselbe Ziel")
	assert_eq(w.args[-1][0], &"run", "Befehlsart run gemeldet")
	assert_false(s2.alive_soldiers()[0].is_running(), "anderer Trupp rennt nicht")


func test_double_click_selects_only_the_soldier() -> void:
	var s: Soldier = s1.alive_soldiers()[3]
	_click(MOUSE_BUTTON_LEFT, _screen_of(s))
	assert_true(sel.has(s1), "einfacher Klick wählt den Trupp")
	_click(MOUSE_BUTTON_LEFT, _screen_of(s), true)
	assert_false(sel.has(s1), "Doppelklick: Trupp nicht mehr gewählt")
	assert_eq(sel.get_soldiers(), [s] as Array[Soldier], "nur der Soldat")
	assert_false(s.is_detached(), "Auswahl allein setzt nicht eigenständig")


func test_click_on_detached_soldier_selects_him_alone() -> void:
	var s: Soldier = s1.alive_soldiers()[3]
	s1.set_member_detached(s, true)
	_click(MOUSE_BUTTON_LEFT, _screen_of(s))
	assert_eq(sel.get_soldiers(), [s] as Array[Soldier], "eigenständiger Soldat wird einzeln gewählt")
	assert_false(sel.has(s1), "nicht der Trupp")


func test_single_soldier_order_then_r_rejoins() -> void:
	var s: Soldier = s1.alive_soldiers()[3]
	_click(MOUSE_BUTTON_LEFT, _screen_of(s), true)
	_key(KEY_X)
	await wait_frames(5)
	assert_true(s.is_detached(), "Einzelbefehl setzt eigenständig")
	assert_eq(s.get_stance(), Stance.Id.PRONE, "der Soldat liegt")
	assert_ne(s1.alive_soldiers()[0].get_stance(), Stance.Id.PRONE, "der Trupp nicht")
	var w := watch(GameEvents.order_issued)
	_key(KEY_R)
	assert_false(s.is_detached(), "R gliedert ein")
	assert_eq(w.args[-1][0], &"rejoin", "Befehlsart rejoin gemeldet")


func test_h_toggles_hold_fire() -> void:
	sel.select_only(s1)
	_key(KEY_H)
	assert_true(s1.is_holding_fire(), "H: Feuer halten")
	_key(KEY_H)
	assert_false(s1.is_holding_fire(), "H erneut: Feuer frei")


# --- Auswahlrahmen (Block B) -----------------------------------------------------

func test_box_around_whole_squad_selects_squad() -> void:
	var rect := _rect_around(s1.alive_soldiers())
	_drag(rect.position, rect.end)
	assert_eq(sel.get_squads(), [s1] as Array[Squad], "alle im Rahmen: Trupp gewählt")
	assert_eq(sel.get_soldiers().size(), 0, "keine Einzelauswahl")


func test_box_around_part_selects_single_soldiers() -> void:
	var part: Array[Soldier] = []
	var sorted := s1.alive_soldiers()
	sorted.sort_custom(func(a: Soldier, b: Soldier) -> bool: return _screen_of(a).x < _screen_of(b).x)
	part.assign(sorted.slice(0, 2))
	var rect := _rect_around(part, 4.0)
	_drag(rect.position, rect.end)
	assert_eq(sel.get_squads().size(), 0, "nur ein Teil im Rahmen: kein Trupp gewählt")
	for s in part:
		assert_has(sel.get_soldiers(), s, "Soldat im Rahmen ist einzeln gewählt")
	assert_true(sel.get_soldiers().size() < s1.alive_soldiers().size(), "nicht alle")
	assert_false(part[0].is_detached(), "Auswählen setzt nicht eigenständig")


func test_box_selects_detached_soldier_always_single() -> void:
	var s: Soldier = s1.alive_soldiers()[0]
	s1.set_member_detached(s, true)
	var rect := _rect_around(s1.alive_soldiers())
	_drag(rect.position, rect.end)
	assert_eq(sel.get_squads(), [s1] as Array[Squad], "alle nicht Eigenständigen im Rahmen: Trupp gewählt")
	assert_eq(sel.get_soldiers(), [s] as Array[Soldier], "der Eigenständige zusätzlich einzeln")


func test_box_with_shift_adds_to_selection() -> void:
	sel.select_only(s2)
	var rect := _rect_around(s1.alive_soldiers())
	_drag(rect.position, rect.end, true)
	assert_true(sel.has(s1) and sel.has(s2), "Shift + Rahmen ergänzt die Auswahl")


func test_empty_box_clears_selection() -> void:
	sel.select_only(s1)
	_drag(Vector2(2, 2), Vector2(30, 30))
	assert_true(sel.is_empty(), "leerer Rahmen hebt die Auswahl auf")


# --- CommandBar ------------------------------------------------------------------

func test_command_bar_has_all_buttons() -> void:
	# Seit den Trupptypen dazu "Stellung" und "Räumen" für Pioniere.
	for text in ["Bewegen", "Rennen", "Angreifen", "Halt", "Feuer halten", "Stehen", "Hocken", "Liegen", "Auto", "Eingliedern",
			"Stellung", "Räumen"]:
		assert_not_null(_button(text), "Knopf „%s“ vorhanden" % text)
	assert_eq(_bar()._all_buttons.size(), 12, "genau zwölf Knöpfe")


func test_command_bar_disabled_without_selection() -> void:
	await wait_frames(2)
	for button: Button in _bar()._all_buttons:
		assert_true(button.disabled, "ohne Auswahl gesperrt: %s" % button.text)
	sel.select_only(s1)
	for button: Button in _bar()._all_buttons:
		if button in _bar()._engineering_buttons:
			assert_true(button.disabled, "ohne Pioniere gesperrt: %s" % button.text)
		else:
			assert_false(button.disabled, "mit Auswahl frei: %s" % button.text)
	assert_true(_bar()._info.text.contains(s1.get_display_name()), "Info nennt die Auswahl")


func test_command_bar_pending_buttons() -> void:
	sel.select_only(s1)
	for pair: Array in [["Bewegen", &"move"], ["Rennen", &"run"], ["Angreifen", &"attack"]]:
		_button(pair[0]).pressed.emit()
		assert_eq(pc.get_pending_order(), pair[1], "%s wartet auf Klick" % pair[0])
		assert_true(_button(pair[0]).button_pressed, "Knopf ist eingerastet")
		assert_eq(_bar()._info.text, CommandBar.PENDING_HINTS[pair[1]], "Hinweistext")
	_button("Angreifen").pressed.emit()
	assert_eq(pc.get_pending_order(), &"", "zweiter Druck bricht ab")
	assert_false(_button("Angreifen").button_pressed, "Knopf ist gelöst")


func test_command_bar_stance_buttons() -> void:
	sel.select_only(s1)
	var soldier: Soldier = s1.alive_soldiers()[0]
	for pair: Array in [["Liegen", Stance.Id.PRONE], ["Hocken", Stance.Id.CROUCH], ["Stehen", Stance.Id.STAND]]:
		_button(pair[0]).pressed.emit()
		await wait_frames(4)
		assert_eq(soldier.get_stance(), pair[1], "Knopf %s" % pair[0])
	_button("Auto").pressed.emit()
	await wait_frames(4)
	assert_false(soldier.get_posture().has_override(), "Auto hebt die Vorgabe auf")
	_button("Hocken").pressed.emit()


func test_command_bar_halt_hold_fire_rejoin() -> void:
	sel.select_only(s1)
	s1.execute_move(s1.get_center() + Vector3(0, 0, -30), Vector3.FORWARD, false)
	await wait_frames(5)
	_button("Halt").pressed.emit()
	assert_false(_moving(s1.alive_soldiers()[0]), "Halt-Knopf hält an")
	_button("Feuer halten").pressed.emit()
	assert_true(s1.is_holding_fire(), "Feuer-halten-Knopf")
	await wait_frames(2)
	assert_true(_button("Feuer halten").button_pressed, "Knopf zeigt den Zustand")
	_button("Feuer halten").pressed.emit()
	assert_false(s1.is_holding_fire(), "erneut: Feuer frei")
	var s: Soldier = s1.alive_soldiers()[0]
	s1.set_member_detached(s, true)
	_button("Eingliedern").pressed.emit()
	assert_false(s.is_detached(), "Eingliedern-Knopf")


# --- SquadIconLayer und SquadIcon --------------------------------------------------

func test_icons_exist_for_all_squads() -> void:
	for squad in player_squads():
		assert_false(_icon_of(squad)._hostile, "eigener Trupp: Rechteck")
		assert_eq(_icon_of(squad).get_squad(), squad, "Icon kennt seinen Trupp")
	for squad in enemy_squads():
		assert_true(_icon_of(squad)._hostile, "Feind: Raute")


func test_own_icons_visible_above_squad() -> void:
	await wait_frames(2)
	var icon := _icon_of(s1)
	assert_true(icon.visible, "Icon über eigenem Trupp sichtbar")
	var expected := camera().unproject_position(s1.get_center() + Vector3.UP * SquadIconLayer.ICON_HEIGHT)
	assert_almost((icon.position + icon.size / 2.0).distance_to(expected), 0.0, 2.0, "Icon sitzt über der Truppmitte")


func test_hostile_icon_follows_knowledge() -> void:
	# Ob die Spieler-Trupps den Feind nach den vorigen Tests echt sehen, ist offen;
	# geprüft wird deshalb: Raute sichtbar genau dann, wenn ein Soldat bekannt ist.
	# „Beim Start ungesehen: keine Raute" prüft system/test_vision_startup.gd.
	var enemy := enemy_squads()[0]
	var known := func() -> bool:
		return enemy.alive_soldiers().any(func(s: Soldier) -> bool:
			return VisionService.is_known_to_faction(s, s1.get_faction()))
	await _look_at_point(enemy.get_center())
	await wait_frames(2)
	assert_eq(_icon_of(enemy).visible, known.call(), "Raute genau dann, wenn der Feind gesehen ist")
	_reveal(enemy)
	await wait_frames(2)
	assert_true(_icon_of(enemy).visible, "gesehener Feind: Raute sichtbar")
	var expected := Vector3.ZERO
	for soldier in enemy.alive_soldiers():
		expected += soldier.global_position / enemy.alive_soldiers().size()
	var screen := camera().unproject_position(expected + Vector3.UP * SquadIconLayer.ICON_HEIGHT)
	assert_almost((_icon_of(enemy).position + _icon_of(enemy).size / 2.0).distance_to(screen), 0.0, 2.0,
			"Raute sitzt über den gesehenen Soldaten")


func test_icon_highlight_none_partial_full() -> void:
	var icon := _icon_of(s1)
	assert_eq(icon._highlight, SquadIcon.Highlight.NONE, "nicht gewählt: keine Hervorhebung")
	sel.select_soldier_only(s1.alive_soldiers()[0])
	assert_eq(icon._highlight, SquadIcon.Highlight.PARTIAL, "einzelner Soldat gewählt: teilweise")
	sel.select_only(s1)
	assert_eq(icon._highlight, SquadIcon.Highlight.FULL, "Trupp gewählt: ganz")
	assert_eq(_icon_of(s2)._highlight, SquadIcon.Highlight.NONE, "anderer Trupp: keine")
	assert_eq(icon._current_color(), SquadIcon.COLOR_SELECTED, "Farbe der vollen Hervorhebung")
	sel.clear()
	assert_eq(icon._highlight, SquadIcon.Highlight.NONE, "abgewählt")


func test_icon_click_selects_squad() -> void:
	_icon_of(s1)._gui_input(_mouse(MOUSE_BUTTON_LEFT, Vector2.ZERO, true))
	assert_eq(sel.get_squads(), [s1] as Array[Squad], "Klick wählt den Trupp")
	_icon_of(s2)._gui_input(_mouse(MOUSE_BUTTON_LEFT, Vector2.ZERO, true, false, true))
	assert_true(sel.has(s1) and sel.has(s2), "Shift + Klick ergänzt")
	_icon_of(s2)._gui_input(_mouse(MOUSE_BUTTON_LEFT, Vector2.ZERO, true))
	assert_eq(sel.get_squads(), [s2] as Array[Squad], "Klick ohne Shift ersetzt")
	_icon_of(s1)._gui_input(_mouse(MOUSE_BUTTON_RIGHT, Vector2.ZERO, true))
	assert_eq(sel.get_squads(), [s2] as Array[Squad], "Rechtsklick auf eigenes Icon ändert nichts")


func test_right_click_on_hostile_icon_attacks() -> void:
	var enemy := enemy_squads()[0]
	var icon := _icon_of(enemy)
	icon._gui_input(_mouse(MOUSE_BUTTON_RIGHT, Vector2.ZERO, true))
	assert_null(s1.get_focus_target(), "ohne Auswahl kein Angriff")
	sel.select_only(s1)
	icon._gui_input(_mouse(MOUSE_BUTTON_LEFT, Vector2.ZERO, true))
	assert_null(s1.get_focus_target(), "Linksklick auf Feind-Icon greift nicht an")
	assert_true(sel.has(s1), "und ändert die Auswahl nicht")
	icon._gui_input(_mouse(MOUSE_BUTTON_RIGHT, Vector2.ZERO, true))
	assert_eq(s1.get_focus_target(), enemy, "Rechtsklick auf Feind-Icon greift an")


func test_icon_of_squad_with_all_detached_is_hidden() -> void:
	for s in s1.alive_soldiers():
		s1.set_member_detached(s, true)
	await wait_frames(2)
	assert_false(_icon_of(s1).visible, "alle eigenständig: kein Trupp-Icon (Ringe zeigen die Soldaten)")
	s1.execute_rejoin()
	await wait_frames(2)
	assert_true(_icon_of(s1).visible, "nach Eingliedern wieder da")


# --- UnitPicker --------------------------------------------------------------------

func test_picker_soldier_at_and_squad_at() -> void:
	var picker := UnitPicker.new(get_viewport())
	var s: Soldier = s2.alive_soldiers()[2]
	assert_eq(picker.soldier_at(_screen_of(s)), s, "soldier_at trifft den Soldaten")
	assert_eq(picker.squad_at(_screen_of(s)), s2, "squad_at liefert seinen Trupp")
	assert_null(picker.soldier_at(Vector2(3, 3)), "daneben: kein Soldat")
	assert_null(picker.squad_at(Vector2(3, 3)), "daneben: kein Trupp")
	assert_eq(picker.soldier_at(_screen_of(s) + Vector2(UnitPicker.PICK_RADIUS_PX - 2.0, 0)).get_squad(), s2,
			"knapp innerhalb des Fangradius")


func test_picker_ignores_fallen_and_enemies() -> void:
	var picker := UnitPicker.new(get_viewport())
	var enemy := enemy_squads()[0]
	await _look_at_point(enemy.get_center())
	var target: Soldier = enemy.alive_soldiers()[0]
	assert_null(picker.soldier_at(_screen_of(target)), "soldier_at liefert keine Feinde")
	assert_null(picker.squad_at(_screen_of(target)), "squad_at liefert keine Feinde")


func test_picker_rects() -> void:
	var picker := UnitPicker.new(get_viewport())
	var rect := _rect_around(s1.alive_soldiers())
	assert_eq(picker.squads_in_rect(rect), [s1] as Array[Squad], "squads_in_rect: Trupp 1")
	assert_eq(picker.soldiers_in_rect(s1.alive_soldiers(), rect).size(), s1.alive_soldiers().size(), "alle Soldaten im Rahmen")
	assert_eq(picker.soldiers_in_rect(s2.alive_soldiers(), rect).size(), 0, "Trupp 2 liegt außerhalb")
	var one := Rect2(_screen_of(s1.alive_soldiers()[0]) - Vector2(2, 2), Vector2(4, 4))
	assert_has(picker.soldiers_in_rect(s1.alive_soldiers(), one), s1.alive_soldiers()[0], "kleiner Rahmen trifft den einen")
	assert_eq(picker.squads_in_rect(Rect2(0, 0, 5, 5)).size(), 0, "leerer Rahmen")
	var all := _rect_around(s1.alive_soldiers() + s2.alive_soldiers())
	assert_eq(picker.squads_in_rect(all).size(), 2, "großer Rahmen: beide Trupps")


# --- Runde 6: Icon für eigenständige Soldaten (SoldierIcon) -------------------------------------

func _soldier_icon(s: Soldier) -> SoldierIcon:
	return _icons()._soldier_icons.get(s) as SoldierIcon


func _left_click_on(icon: SoldierIcon, shift: bool = false) -> void:
	icon._gui_input(_mouse(MOUSE_BUTTON_LEFT, icon.size / 2.0, true, false, shift))


func test_detached_soldier_gets_an_icon() -> void:
	var s: Soldier = s1.alive_soldiers()[3]
	assert_null(_soldier_icon(s), "eingegliedert: kein Einzel-Icon")
	s1.set_member_detached(s, true)
	await wait_frames(3)
	var icon := _soldier_icon(s)
	assert_not_null(icon, "eigenständig: Einzel-Icon")
	if icon == null:
		return
	assert_eq(icon.get_soldier(), s, "Icon gehört zum Soldaten")
	assert_true(icon.visible, "sichtbar")
	assert_eq(icon._tag, s1.get_display_name().left(1), "zeigt die Truppnummer")
	assert_true(icon.tooltip_text.contains(s1.get_display_name()), "Tooltip nennt den Trupp")
	var expected := camera().unproject_position(s.global_position + Vector3.UP * SquadIconLayer.SOLDIER_ICON_HEIGHT)
	assert_true((icon.position + icon.size / 2.0).distance_to(expected) < 2.0, "über dem Soldaten")


func test_soldier_icon_click_selects_only_him() -> void:
	var a: Soldier = s1.alive_soldiers()[3]
	var b: Soldier = s2.alive_soldiers()[2]
	s1.set_member_detached(a, true)
	s2.set_member_detached(b, true)
	sel.select_only(s1)
	await wait_frames(3)
	_left_click_on(_soldier_icon(a))
	assert_eq(sel.get_soldiers(), [a] as Array[Soldier], "Klick: nur dieser Soldat")
	assert_false(sel.has(s1), "Trupp nicht mehr gewählt")
	_left_click_on(_soldier_icon(b), true)
	assert_eq(sel.get_soldiers().size(), 2, "Shift + Klick nimmt dazu")
	await wait_frames(2)
	assert_true(_soldier_icon(a)._selected and _soldier_icon(b)._selected, "beide Icons leuchten")
	_left_click_on(_soldier_icon(a), true)
	assert_eq(sel.get_soldiers(), [b] as Array[Soldier], "Shift + Klick nimmt wieder heraus")
	await wait_frames(2)
	assert_false(_soldier_icon(a)._selected, "Icon nicht mehr hervorgehoben")


func test_soldier_icon_disappears_on_rejoin_and_death() -> void:
	var a: Soldier = s1.alive_soldiers()[3]
	var b: Soldier = s1.alive_soldiers()[4]
	s1.set_member_detached(a, true)
	s1.set_member_detached(b, true)
	await wait_frames(3)
	assert_not_null(_soldier_icon(a), "Vorbedingung: Icon A")
	s1.set_member_detached(a, false)
	await wait_frames(3)
	assert_null(_soldier_icon(a), "eingegliedert: Icon weg")
	var icon_b := _soldier_icon(b)
	b.receive_hit(Vector3.FORWARD)
	b.receive_hit(Vector3.FORWARD)
	await wait_frames(3)
	assert_null(_soldier_icon(b), "gefallen: Icon weg")
	assert_true(not is_instance_valid(icon_b) or icon_b.is_queued_for_deletion(), "Icon wird freigegeben")
	if is_instance_valid(icon_b):
		icon_b._gui_input(_mouse(MOUSE_BUTTON_LEFT, Vector2.ONE, true))
		assert_false(sel.get_soldiers().has(b), "Klick auf Gefallenen wählt nichts")


func test_enemy_detached_soldiers_get_no_icon() -> void:
	var enemy := enemy_squads()[0]
	var e: Soldier = enemy.alive_soldiers()[0]
	enemy.set_member_detached(e, true)
	await wait_frames(3)
	assert_null(_soldier_icon(e), "nur eigene Soldaten haben Einzel-Icons")
	enemy.set_member_detached(e, false)


## Seit den Trupptypen (21.12.2026): Pioniere bauen mit B oder dem Knopf
## "Stellung" eine Feldstellung und räumen mit N oder "Räumen". Steht am Ende
## der Suite, weil der Pioniertrupp danach aufgelöst wird.
func test_pioneers_take_build_and_clear_orders() -> void:
	var pioneers := await add_player_squad(Vector3(-30, 0, 0), &"pioneer")
	assert_true(pioneers.can_engineer(), "Pioniertrupp kann bauen")
	sel.select_only(s1)
	await wait_frames(2)
	_key(KEY_B)
	assert_null(s1.get_engineering_work(), "B wirkt nicht auf Schützen")
	sel.set_squads([s1, pioneers] as Array[Squad])
	await wait_frames(2)
	for button: Button in _bar()._engineering_buttons:
		assert_false(button.disabled, "mit Pionieren in der Auswahl frei: %s" % button.text)
	var orders := watch(GameEvents.order_issued)
	_key(KEY_B)
	var work := pioneers.get_engineering_work()
	assert_true(work is FortificationSite, "B: Pioniere beginnen eine Feldstellung")
	assert_null(s1.get_engineering_work(), "Schützen in derselben Auswahl bauen nicht")
	assert_eq(pioneers.get_fortifications_left(), Squad.MAX_FORTIFICATIONS - 1, "eine Stellung begonnen")
	assert_eq(orders.count, 1, "ein Befehl gemeldet")
	if orders.count > 0:
		assert_eq(orders.args[0][0], Squad.TASK_BUILD, "Befehlsart build")
	_button("Räumen").pressed.emit()
	assert_true(pioneers.get_engineering_work() is ObstacleClearing, "Knopf Räumen: neue Arbeit ersetzt die alte")
	assert_true(not is_instance_valid(work) or work.is_queued_for_deletion(), "begonnene Stellung abgebrochen")
	_key(KEY_N)
	assert_true(pioneers.get_engineering_work() is ObstacleClearing, "N räumt")
	var history := pc.get_invoker().get_history()
	assert_true(history[-1] is EngineeringCommand, "Befehle laufen über den CommandInvoker")
	for soldier in pioneers.alive_soldiers():
		soldier.receive_hit(Vector3.FORWARD)
		soldier.receive_hit(Vector3.FORWARD)
	await wait_frames(3)
	assert_not_has(SquadRegistry.get_all(), pioneers, "gefallener Trupp meldet sich ab")
