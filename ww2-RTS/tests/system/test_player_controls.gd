extends "res://tests/framework/map_case.gd"
## Systemtests: Steuerung über echte Eingabe-Ereignisse (Tastatur, Maus) auf der Testkarte.


func before_each() -> void:
	player_controller().get_selection().clear()


func _key(keycode: Key) -> void:
	var down := InputEventKey.new()
	down.physical_keycode = keycode
	down.keycode = keycode
	down.pressed = true
	player_controller()._unhandled_input(down)
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	player_controller()._unhandled_input(up)


func _click(button: MouseButton, pos: Vector2, release_pos: Vector2 = Vector2(-1, -1), shift: bool = false, ctrl: bool = false, alt: bool = false) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = button
	down.position = pos
	down.pressed = true
	down.shift_pressed = shift
	down.ctrl_pressed = ctrl
	down.alt_pressed = alt
	player_controller()._unhandled_input(down)
	var end := pos if release_pos.x < 0 else release_pos
	if end != pos:
		var motion := InputEventMouseMotion.new()
		motion.position = end
		player_controller()._unhandled_input(motion)
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	up.position = end
	player_controller()._unhandled_input(up)


## Rechtsklick, dessen Drücken als Doppelklick gemeldet wird (zweiter Klick eines Doppelklicks).
func _right_double_click(pos: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_RIGHT
	down.position = pos
	down.pressed = true
	down.double_click = true
	player_controller()._unhandled_input(down)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_RIGHT
	up.position = pos
	up.pressed = false
	player_controller()._unhandled_input(up)


## Liefert alle Zielmarkierungen, die gerade in der Szene hängen.
func _order_markers() -> Array:
	return scene.get_children().filter(func(c: Node) -> bool: return c is OrderMarker and not c.is_queued_for_deletion())


func _screen_of(soldier: Soldier) -> Vector2:
	return camera().unproject_position(soldier.global_position + Vector3.UP)


func _look_at_point(p: Vector3) -> void:
	var rig := camera().get_parent().get_parent() as Node3D
	rig.global_position = Vector3(p.x, rig.global_position.y, p.z + 40.0)
	await wait_frames(3)


func test_hotkeys_select_squads() -> void:
	_key(KEY_1)
	assert_eq(player_controller().get_selection().get_squads(), [player_squads()[0]] as Array[Squad], "1 wählt Trupp 1")
	_key(KEY_2)
	assert_eq(player_controller().get_selection().get_squads(), [player_squads()[1]] as Array[Squad], "2 wählt Trupp 2")
	_key(KEY_4)
	assert_eq(player_controller().get_selection().get_squads(), [player_squads()[1]] as Array[Squad], "4 ohne Trupp ändert nichts")


func test_hold_fire_toggle() -> void:
	_key(KEY_1)
	var sq := player_squads()[0]
	_key(KEY_H)
	assert_true(sq.is_holding_fire(), "H → Feuer halten")
	_key(KEY_H)
	assert_false(sq.is_holding_fire(), "H erneut → Feuer frei")
	player_controller().get_selection().clear()
	_key(KEY_H)
	assert_false(sq.is_holding_fire(), "ohne Auswahl keine Wirkung")


func test_hold_fire_toggle_mixed_selection() -> void:
	var a := player_squads()[0]
	var b := player_squads()[1]
	a.execute_fire_mode(true)
	b.execute_fire_mode(false)
	player_controller().get_selection().set_squads([a, b] as Array[Squad])
	_key(KEY_H)
	assert_true(a.is_holding_fire() and b.is_holding_fire(), "gemischt → alle halten Feuer")
	_key(KEY_H)
	assert_false(a.is_holding_fire() or b.is_holding_fire(), "dann alle frei")


func test_stance_keys() -> void:
	_key(KEY_1)
	var sq := player_squads()[0]
	for pair in [[KEY_X, Stance.Id.PRONE], [KEY_C, Stance.Id.CROUCH], [KEY_V, Stance.Id.STAND]]:
		_key(pair[0])
		await wait_frames(2)
		for s in sq.alive_soldiers():
			assert_eq(s.get_stance(), pair[1], "Taste %s" % OS.get_keycode_string(pair[0]))
			break


func test_click_selects_and_empty_click_clears() -> void:
	var sq := player_squads()[0]
	await _look_at_point(sq.get_center())
	var pos := _screen_of(sq.alive_soldiers()[3])
	_click(MOUSE_BUTTON_LEFT, pos)
	assert_eq(player_controller().get_selection().get_squads(), [sq] as Array[Squad], "Klick auf Soldat wählt Trupp")
	_click(MOUSE_BUTTON_LEFT, Vector2(5, 5))
	assert_true(player_controller().get_selection().is_empty(), "Klick ins Leere hebt Auswahl auf")


func test_shift_click_toggles() -> void:
	var a := player_squads()[0]
	var b := player_squads()[1]
	await _look_at_point((a.get_center() + b.get_center()) / 2.0)
	_click(MOUSE_BUTTON_LEFT, _screen_of(a.alive_soldiers()[2]))
	_click(MOUSE_BUTTON_LEFT, _screen_of(b.alive_soldiers()[2]), Vector2(-1, -1), true)
	assert_eq(player_controller().get_selection().get_squads().size(), 2, "Shift-Klick fügt hinzu")
	_click(MOUSE_BUTTON_LEFT, _screen_of(a.alive_soldiers()[2]), Vector2(-1, -1), true)
	assert_eq(player_controller().get_selection().get_squads(), [b] as Array[Squad], "Shift-Klick entfernt")


func test_drag_box_selects_only_player_squads() -> void:
	await _look_at_point(player_squads()[0].get_center())
	var size := get_viewport().get_visible_rect().size
	_click(MOUSE_BUTTON_LEFT, Vector2(1, 1), size - Vector2(1, 1))
	var sel := player_controller().get_selection().get_squads()
	assert_eq(sel.size(), 2, "beide Spieler-Trupps im Rahmen")
	for sq in sel:
		assert_true(sq.is_player_controlled(), "nur eigene Trupps")


func test_right_click_moves_selection_and_spawns_marker() -> void:
	var sq := player_squads()[0]
	await _look_at_point(sq.get_center())
	_key(KEY_1)
	var before := player_controller().get_invoker().get_history().size()
	var markers_before := _order_markers()
	var center := get_viewport().get_visible_rect().size / 2.0
	_click(MOUSE_BUTTON_RIGHT, center)
	var hist := player_controller().get_invoker().get_history()
	assert_eq(hist.size(), before + 1, "ein Befehl")
	assert_true(hist.back() is MoveCommand, "Bewegungsbefehl")
	if hist.back() is MoveCommand:
		assert_false((hist.back() as MoveCommand).run, "einfacher Rechtsklick = gehen")
	# Die Markierung wird an ihrem Typ erkannt und nicht mehr über die Anzahl der Szenenkinder:
	# Während der Wartezeit hängen auch Kampfeffekte (Leuchtspuren, Einschläge) Knoten in die Szene.
	var new_markers := _order_markers().filter(func(m: Node) -> bool: return not markers_before.has(m))
	assert_eq(new_markers.size(), 1, "genau eine Zielmarkierung erzeugt")
	await wait_seconds(1.5)
	for marker: Variant in new_markers:
		assert_false(is_instance_valid(marker), "Markierung verschwindet wieder")
	sq.execute_stop()


func test_double_right_click_runs_to_same_target() -> void:
	# Spezifikation (ARCHITEKTUR „Rennen“): Doppel-Rechtsklick wiederholt den letzten Marschbefehl
	# mit run = true (Befehlsart run), ohne zweite Markierung.
	var sq := player_squads()[0]
	await _look_at_point(sq.get_center())
	_key(KEY_1)
	var center := get_viewport().get_visible_rect().size / 2.0
	_click(MOUSE_BUTTON_RIGHT, center)
	var walk := player_controller().get_invoker().get_history().back() as MoveCommand
	assert_not_null(walk, "erster Klick: Bewegungsbefehl")
	var markers_before := _order_markers().size()
	var issued := watch(GameEvents.order_issued)
	_right_double_click(center)
	var run := player_controller().get_invoker().get_history().back() as MoveCommand
	assert_not_null(run, "zweiter Klick: Bewegungsbefehl")
	if walk and run:
		assert_true(run != walk, "neuer Befehl")
		assert_true(run.run, "Doppel-Rechtsklick = rennen")
		assert_eq(run.get_order_kind(), &"run", "Befehlsart run")
		assert_almost(run.target, walk.target, 0.001, "dasselbe Ziel")
		assert_eq(run.use_cover, walk.use_cover, "Deckungssuche wie beim ersten Klick")
	assert_eq(issued["count"], 1, "eine Meldung")
	if issued["count"] > 0:
		assert_eq(issued["args"][0][0], &"run", "order_issued meldet run")
	assert_eq(_order_markers().size(), markers_before, "keine zweite Markierung")
	await wait_frames(20)
	var running := 0
	for s in sq.alive_soldiers():
		if s.is_running():
			running += 1
	assert_true(running > 0, "Soldaten rennen (%d von %d)" % [running, sq.get_alive_strength()])
	sq.execute_stop()


func test_double_right_click_without_previous_move_walks() -> void:
	# Ohne vorherigen Marschbefehl (bzw. nach einem Rennen) ist auch ein Doppelklick ein normaler Marsch.
	var sq := player_squads()[0]
	await _look_at_point(sq.get_center())
	_key(KEY_1)
	player_controller()._last_move = null
	_right_double_click(get_viewport().get_visible_rect().size / 2.0)
	var cmd := player_controller().get_invoker().get_history().back() as MoveCommand
	assert_not_null(cmd, "Bewegungsbefehl")
	if cmd:
		assert_false(cmd.run, "kein Rennen ohne vorherigen Marschbefehl")
	sq.execute_stop()


func test_right_drag_sets_facing() -> void:
	var sq := player_squads()[0]
	await _look_at_point(sq.get_center())
	_key(KEY_1)
	var center := get_viewport().get_visible_rect().size / 2.0
	_click(MOUSE_BUTTON_RIGHT, center, center + Vector2(150, 0))
	var cmd := player_controller().get_invoker().get_history().back() as MoveCommand
	assert_not_null(cmd, "Bewegungsbefehl")
	if cmd:
		assert_true(cmd.facing.length() > 0.9, "Blickrichtung aus Ziehen gesetzt")
		var right := camera().global_basis.x
		right.y = 0.0
		assert_true(cmd.facing.dot(right.normalized()) > 0.5, "nach rechts gezogen → Blick nach rechts (%s)" % cmd.facing)


func test_alt_right_click_without_cover() -> void:
	var sq := player_squads()[0]
	await _look_at_point(sq.get_center())
	_key(KEY_1)
	_click(MOUSE_BUTTON_RIGHT, get_viewport().get_visible_rect().size / 2.0, Vector2(-1, -1), false, false, true)
	var cmd := player_controller().get_invoker().get_history().back() as MoveCommand
	assert_false(cmd.use_cover, "Alt → nur Formation")


func test_right_click_without_selection_does_nothing() -> void:
	var before := player_controller().get_invoker().get_history().size()
	_click(MOUSE_BUTTON_RIGHT, get_viewport().get_visible_rect().size / 2.0)
	assert_eq(player_controller().get_invoker().get_history().size(), before, "kein Befehl ohne Auswahl")


func test_right_click_on_undiscovered_enemy_does_not_attack() -> void:
	# Nebel des Krieges (ARCHITEKTUR „Sicht“ Punkt 6): Gegner, die gerade kein Spieler-Trupp sieht,
	# lassen sich nicht anklicken. Der Rechtsklick ist dann ein gewöhnlicher Marschbefehl.
	var enemy := enemy_squads()[0]
	var target: Soldier = enemy.alive_soldiers()[3]
	_key(KEY_1)
	await _look_at_point(enemy.get_center())
	for sq in player_squads():
		sq.get_knowledge()._contacts.clear()  # sicher unentdeckt, unabhängig vom bisherigen Verlauf
	assert_false(VisionService.is_known_to_faction(target, player_squads()[0].get_faction()), "Vorbedingung: unentdeckt")
	_click(MOUSE_BUTTON_RIGHT, _screen_of(target))
	var cmd: UnitCommand = player_controller().get_invoker().get_history().back()
	assert_false(cmd is AttackCommand, "kein Angriff auf unentdeckten Gegner (%s)" % cmd.describe())
	assert_null(player_squads()[0].get_focus_target(), "kein Fokus")
	player_squads()[0].execute_stop()


func test_right_click_on_enemy_attacks() -> void:
	var enemy := enemy_squads()[0]
	var target: Soldier = enemy.alive_soldiers()[3]
	_key(KEY_1)
	await _look_at_point(enemy.get_center())
	# Seit dem Nebel des Krieges muss der Gegner entdeckt sein, damit er anklickbar ist.
	player_squads()[0].get_knowledge().report_seen(target, VisionService.now())
	assert_true(VisionService.is_known_to_faction(target, player_squads()[0].get_faction()), "Vorbedingung: entdeckt")
	_click(MOUSE_BUTTON_RIGHT, _screen_of(target))
	var cmd: UnitCommand = player_controller().get_invoker().get_history().back()
	assert_true(cmd is AttackCommand, "Rechtsklick auf Gegner = Angriff (%s)" % cmd.describe())
	if cmd is AttackCommand:
		assert_eq((cmd as AttackCommand).get_target(), enemy, "richtiger Zieltrupp")
	assert_eq(player_squads()[0].get_focus_target(), enemy, "Fokus gesetzt")
	player_squads()[0].execute_attack(null)


func test_ctrl_click_knocks_tree_and_does_not_select() -> void:
	var tree: Destructible = null
	for t in get_tree().get_nodes_in_group(&"trees"):
		if not (t as Destructible).is_destroyed:
			tree = t
			break
	await _look_at_point(tree.global_position)
	var pos := camera().unproject_position(tree.global_position + Vector3.UP * 2.0)
	_key(KEY_1)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = pos
	ev.pressed = true
	ev.ctrl_pressed = true
	(scene.get_node("DebugTools") as DebugTools)._unhandled_input(ev)
	player_controller()._unhandled_input(ev)
	var up := ev.duplicate() as InputEventMouseButton
	up.pressed = false
	player_controller()._unhandled_input(up)
	assert_true(tree.is_destroyed, "Strg+Klick wirft Baum um")
	assert_eq(player_controller().get_selection().get_squads().size(), 1, "Auswahl bleibt unverändert")


func test_controller_survives_reentering_tree() -> void:
	# Edge-Case: PlayerController._exit_tree() gibt die Vorlage der Zielmarkierung frei.
	# Wird der Knoten aus dem Baum genommen und wieder eingehängt (z. B. Pausenmenü,
	# Umhängen), stürzt der nächste Rechtsklick ab.
	var pc := player_controller()
	var parent := pc.get_parent()
	parent.remove_child(pc)
	parent.add_child(pc)
	await wait_frames(2)
	# Ohne diese Vorprüfung stürzt Godot hier mit Segmentation fault ab (Methode auf freigegebenem Objekt).
	assert_true(is_instance_valid(pc._marker_prototype), "Vorlage der Zielmarkierung nach Wiedereinhängen noch gültig (sonst Absturz beim nächsten Rechtsklick)")
	if not is_instance_valid(pc._marker_prototype):
		# Testseitig reparieren, sonst stürzt auch das Aufräumen der Szene ab (doppeltes free()).
		pc._marker_prototype = OrderMarker.create_prototype()
		return
	await _look_at_point(player_squads()[0].get_center())
	_key(KEY_1)
	_click(MOUSE_BUTTON_RIGHT, get_viewport().get_visible_rect().size / 2.0)
	assert_true(pc.get_invoker().get_history().back() is MoveCommand, "Befehl nach Wiedereinhängen")


func test_squad_panel_buttons() -> void:
	var panel: SquadPanel = scene.get_node("HUD/SquadPanel")
	assert_eq(panel.get_child_count(), 2, "2 Knöpfe")
	var btn := panel.get_child(0) as SquadButton
	btn.pressed.emit()
	assert_eq(player_controller().get_selection().get_squads(), [btn.get_squad()] as Array[Squad], "Knopf wählt Trupp")
	assert_true(btn.button_pressed, "Knopf zeigt Auswahl")
	btn.get_squad().execute_fire_mode(true)
	assert_true(btn.text.contains("Feuer halten"), "Text zeigt Feuer halten")
	btn.get_squad().execute_fire_mode(false)
	assert_false(btn.text.contains("Feuer halten"), "Text aktualisiert")
	assert_true(btn.text.contains("(10/10)") or btn.text.contains("/10)"), "Stärke angezeigt: %s" % btn.text)


func test_help_toggle() -> void:
	var help := scene.get_node("HUD/Help") as Control
	var vis := help.visible
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_F1
	ev.pressed = true
	help._unhandled_input(ev)
	assert_ne(help.visible, vis, "F1 schaltet Hilfe um")
	help._unhandled_input(ev)
	assert_eq(help.visible, vis, "F1 erneut zurück")


func test_camera_clamped_to_map() -> void:
	var rig := camera().get_parent().get_parent() as RTSCamera
	rig.global_position = Vector3(5000, rig.global_position.y, -5000)
	await wait_frames(2)
	assert_true(absf(rig.global_position.x) <= rig.map_half_extent.x + 0.01, "x begrenzt")
	assert_true(absf(rig.global_position.z) <= rig.map_half_extent.y + 0.01, "z begrenzt")


func test_camera_zoom_limits() -> void:
	var rig := camera().get_parent().get_parent() as RTSCamera
	var ev := InputEventMouseButton.new()
	ev.pressed = true
	ev.button_index = MOUSE_BUTTON_WHEEL_UP
	for i in 100:
		rig._unhandled_input(ev)
	assert_almost(rig._target_distance, rig.min_distance, 0.01, "min Zoom")
	ev.button_index = MOUSE_BUTTON_WHEEL_DOWN
	for i in 100:
		rig._unhandled_input(ev)
	assert_almost(rig._target_distance, rig.max_distance, 0.01, "max Zoom")
