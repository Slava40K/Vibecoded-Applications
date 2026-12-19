extends "res://tests/framework/map_case.gd"
## Systemtests auf der echten Karte: Sichtsystem und Nebel des Krieges beim Spielstart,
## Aufdecken und Verbergen im Graben, Befehlsleiste und Trupp-Icons im echten HUD,
## Einzelbefehle, Eingliedern (R) und Rennen (Doppel-Rechtsklick) per Eingabe-Ereignis.
##
## Spezifikation: docs/ARCHITEKTUR.md („Sicht“ Punkt 6 und „Startaufstellung“, „Steuerung,
## Auswahl und HUD“), HANDOFF.md („Sichtsystem“, „Rennen und Icons“, Tasten R/F8).
##
## Die Tests bauen aufeinander auf der einmal geladenen Karte auf; jeder stellt den
## Zustand, den er verändert (Positionen, Haltung, Feuerbefehl), wieder her.

var _saved_positions: Dictionary = {}


func before_each() -> void:
	player_controller().get_selection().clear()
	player_controller().cancel_pending_order()


# ---------------------------------------------------------------- Hilfen

func _fog() -> FogOfWar:
	return scene.get_node("GameSetup").get_node_or_null("FogOfWar")


func _hud() -> Node:
	return scene.get_node("HUD")


func _key(keycode: Key) -> void:
	var down := InputEventKey.new()
	down.physical_keycode = keycode
	down.keycode = keycode
	down.pressed = true
	player_controller()._unhandled_input(down)
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	player_controller()._unhandled_input(up)


func _click(button: MouseButton, pos: Vector2, double: bool = false, alt: bool = false) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = button
	down.position = pos
	down.pressed = true
	down.double_click = double
	down.alt_pressed = alt
	player_controller()._unhandled_input(down)
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	up.double_click = false
	player_controller()._unhandled_input(up)


func _screen_of(soldier: Soldier) -> Vector2:
	return camera().unproject_position(soldier.global_position + Vector3.UP)


func _look_at_point(p: Vector3) -> void:
	var rig := camera().get_parent().get_parent() as Node3D
	rig.global_position = Vector3(p.x, rig.global_position.y, p.z + 40.0)
	await wait_frames(3)


func _bar_button(text: String) -> Button:
	var bar: CommandBar = _hud().get_node("CommandBar")
	for button: Button in bar._all_buttons:
		if button.text == text:
			return button
	return null


func _icon_of(squad: Squad) -> SquadIcon:
	var layer: SquadIconLayer = _hud().get_node("SquadIcons")
	return layer._icons.get(squad)


func _all_hold_fire(hold: bool) -> void:
	for squad in SquadRegistry.get_all():
		squad.execute_fire_mode(hold)


func _player_sees(enemy: Soldier) -> bool:
	return VisionService.is_known_to_faction(enemy, player_squads()[0].get_faction())


func _remember(soldier: Soldier) -> void:
	_saved_positions[soldier] = soldier.global_position


func _restore(soldier: Soldier) -> void:
	soldier.global_position = _saved_positions[soldier]
	soldier.velocity = Vector3.ZERO


# ---------------------------------------------------------------- Spielstart

func test_01_fog_and_hud_are_installed() -> void:
	assert_true(nav_frames >= 0, "Vorbedingung: Wegfindung der Karte ist fertig")
	assert_not_null(_fog(), "GameSetup legt den Nebel des Krieges an")
	if _fog():
		assert_true(_fog().is_enabled(), "Nebel ist beim Start aktiv")
	assert_true(_hud().has_node("CommandBar"), "Befehlsleiste im HUD")
	assert_true(_hud().has_node("SquadIcons"), "Trupp-Icons im HUD")
	assert_eq(SquadRegistry.get_all().size(), 4, "zwei Spieler- und zwei Gegner-Trupps")
	assert_eq(get_tree().get_nodes_in_group(&"soldiers").size(), 40, "40 lebende Soldaten")


func test_02_sides_do_not_see_each_other_at_start() -> void:
	var spotted := watch(GameEvents.enemy_spotted)
	var seen := false
	for i in 180:
		await get_tree().physics_frame
		for squad in SquadRegistry.get_all():
			if not squad.get_knowledge().current_contacts(VisionService.now()).is_empty():
				seen = true
	assert_false(seen, "in den ersten Sekunden kennt kein Trupp einen Gegner (rund 255 m Abstand)")
	assert_eq(spotted["count"], 0, "keine Meldung „Feind gesichtet“ beim Start")
	for squad in player_squads():
		for soldier in squad.alive_soldiers():
			assert_eq(soldier.get_stance(), Stance.Id.CROUCH, "Spieler-Soldat %s beginnt hockend" % soldier.name)
	for squad in enemy_squads():
		for soldier in squad.alive_soldiers():
			assert_not_null(soldier.get_current_cover(), "Gegner %s sitzt beim Start auf seinem Grabenplatz" % soldier.name)


func test_03_enemies_are_hidden_and_own_soldiers_visible_at_start() -> void:
	await wait_frames(3)
	for squad in enemy_squads():
		for soldier in squad.alive_soldiers():
			assert_false(soldier.visible, "unentdeckter Gegner %s/%s ist ausgeblendet" % [squad.get_display_name(), soldier.name])
		assert_not_null(_icon_of(squad), "Feindtrupp %s hat ein Icon" % squad.get_display_name())
		if _icon_of(squad):
			assert_false(_icon_of(squad).visible, "Icon von %s ist unsichtbar" % squad.get_display_name())
	for squad in player_squads():
		for soldier in squad.alive_soldiers():
			assert_true(soldier.visible, "eigener Soldat %s ist sichtbar" % soldier.name)
	await _look_at_point(player_squads()[0].get_center())
	for squad in player_squads():
		assert_true(_icon_of(squad) != null and _icon_of(squad).visible, "Icon von %s ist sichtbar" % squad.get_display_name())


func test_04_undiscovered_enemy_cannot_be_clicked() -> void:
	var enemy := enemy_squads()[0]
	await _look_at_point(enemy.get_center())
	_key(KEY_1)
	var picker := UnitPicker.new(get_viewport())
	var pos := _screen_of(enemy.alive_soldiers()[3])
	assert_null(picker.enemy_squad_at(pos), "unentdeckter Gegner lässt sich nicht anklicken")
	player_controller().request_pending_order(&"attack")
	_click(MOUSE_BUTTON_LEFT, pos)
	assert_null(player_squads()[0].get_focus_target(), "wartender Angriff trifft keinen unentdeckten Trupp")
	assert_eq(player_controller().get_pending_order(), &"attack", "der Befehl wartet weiter")
	player_controller().cancel_pending_order()


func test_05_f8_reveals_and_hides_everything() -> void:
	if not OS.is_debug_build():
		skip("F8 gibt es nur im Debug-Build")
		return
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F8
	event.keycode = KEY_F8
	event.pressed = true
	get_viewport().push_input(event)
	assert_false(_fog().is_enabled(), "F8 schaltet den Nebel aus")
	await wait_frames(3)
	for squad in enemy_squads():
		for soldier in squad.alive_soldiers():
			assert_true(soldier.visible, "ohne Nebel ist %s sichtbar" % soldier.name)
	assert_false(_player_sees(enemy_squads()[0].alive_soldiers()[0]), "entdeckt ist dadurch niemand")
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	get_viewport().push_input(release)
	get_viewport().push_input(event.duplicate())
	assert_true(_fog().is_enabled(), "F8 schaltet den Nebel wieder ein")
	await wait_frames(3)
	for squad in enemy_squads():
		for soldier in squad.alive_soldiers():
			assert_false(soldier.visible, "mit Nebel ist %s wieder ausgeblendet" % soldier.name)


# ---------------------------------------------------------------- Aufdecken und Verbergen

func test_06_scout_reveals_trench_and_enemies_hide_again() -> void:
	_all_hold_fire(true)
	var squad := player_squads()[0]
	var enemy_squad := enemy_squads()[0]
	var scout := squad.alive_soldiers()[0]
	var enemy := enemy_squad.alive_soldiers()[3]
	_remember(scout)
	var spotted := watch(GameEvents.enemy_spotted)
	# 30 m südlich des Grabens, stehend: innerhalb der sicheren Entdeckung (30 % von 240 m).
	scout.global_position = enemy.global_position + Vector3(0, 1.3, 30)
	scout.velocity = Vector3.ZERO
	scout.set_stance_override(Stance.Id.STAND)
	var seen := await wait_until(func() -> bool: return _player_sees(enemy), 2.0)
	assert_true(seen, "Späher 30 m vor dem Graben entdeckt den Gegner in der Deckung")
	await wait_frames(3)
	assert_true(enemy.visible, "der entdeckte Gegner wird eingeblendet")
	# Die Trupps prüfen ihre Sicht zeitversetzt; der Gegner entdeckt den Späher
	# deshalb nicht zwingend im selben Bild, aber sicher (30 m, stehend).
	var seen_back := await wait_until(func() -> bool:
		return enemy_squad.get_knowledge().is_current(scout, VisionService.now()), 2.0)
	assert_true(seen_back, "Auge zu Auge: wer aus dem Graben gesehen wird, sieht auch selbst")
	var own_reports := 0
	for args: Array in spotted["args"]:
		if args[0] == squad and args[1] == enemy:
			own_reports += 1
	assert_eq(own_reports, 1, "genau eine Meldung enemy_spotted für diesen Gegner")
	await _look_at_point(enemy_squad.get_center())
	assert_true(_icon_of(enemy_squad).visible, "Feind-Icon erscheint")
	assert_true(_icon_of(enemy_squad)._hostile, "als Raute")
	var picker := UnitPicker.new(get_viewport())
	assert_eq(picker.enemy_squad_at(_screen_of(enemy)), enemy_squad, "der entdeckte Gegner lässt sich anklicken")
	# Zurück zum Start (rund 255 m): Wer vom Start aus noch Sichtlinie hat, bleibt verfolgt,
	# denn ein bekannter Kontakt wird bis zum 1,5-Fachen der Reichweite gehalten
	# (stehend in Deckung 240 m x 1,5 = 360 m).
	_restore(scout)
	scout.set_stance_override(GameSetup.PLAYER_START_STANCE)
	await wait_seconds(2.0)
	var faction := squad.get_faction()
	for soldier in enemy_squad.alive_soldiers():
		assert_eq(soldier.visible, VisionService.is_known_to_faction(soldier, faction),
				"nur wer noch bekannt ist, bleibt eingeblendet (%s)" % soldier.name)
	# Legen sich die Gegner hin, schrumpft die Reichweite auf 80 m x 0,6 x 1,5 = 72 m:
	# der Kontakt verfällt nach 1 s, der Nebel schließt sich.
	for other in enemy_squads():
		for soldier in other.alive_soldiers():
			soldier.set_stance_override(Stance.Id.PRONE)
	await wait_seconds(2.5)
	for soldier in enemy_squad.alive_soldiers():
		assert_false(VisionService.is_known_to_faction(soldier, faction), "liegend auf 255 m ist %s verloren" % soldier.name)
		assert_false(soldier.visible, "%s ist wieder ausgeblendet" % soldier.name)
	assert_false(_icon_of(enemy_squad).visible, "das Feind-Icon verschwindet")
	assert_null(picker.enemy_squad_at(_screen_of(enemy)), "und er lässt sich nicht mehr anklicken")
	assert_true(squad.get_knowledge().last_known_positions(VisionService.now()).size() > 0,
			"der Trupp merkt sich die letzten Positionen")
	for other in enemy_squads():
		for soldier in other.alive_soldiers():
			soldier.set_stance_override(Stance.AUTOMATIC)
	# Die Gegner behalten „Feuer halten“ bis zum Ende der Suite, damit kein Zufallstreffer
	# die folgenden Tests stört; die eigenen Trupps bekommen das Feuer zurück.
	for own in player_squads():
		own.execute_fire_mode(false)


func test_07_village_houses_block_sight() -> void:
	# Spezifikation: Gebäude (Ebene 1) sperren die Sicht. Der Gegner liegt (Reichweite 80 m),
	# damit ihn der Rest des Trupps an der Startlinie (rund 190 m) nicht sehen kann; der
	# Betrachter steht 24 m entfernt auf der anderen Seite des Hauses.
	var buildings := get_tree().get_nodes_in_group(&"buildings")
	assert_true(buildings.size() > 0, "Vorbedingung: Karte hat Gebäude")
	if buildings.is_empty():
		return
	_all_hold_fire(true)
	var house := buildings[0] as Node3D
	var viewer := player_squads()[0].alive_soldiers()[1]
	var enemy := enemy_squads()[0].alive_soldiers()[1]
	_remember(viewer)
	_remember(enemy)
	var space := scene.get_viewport().find_world_3d().direct_space_state
	var los := LineOfSight.new(space)
	var center := house.global_position
	var found := false
	for direction: Vector3 in [Vector3(1, 0, 0), Vector3(0, 0, 1)]:
		var a := center + direction * 12.0
		var b := center - direction * 12.0
		if los.visibility_between(a + Vector3.UP * 1.6, b + Vector3.UP * 1.6, 0.0, 0.0) == 0.0:
			viewer.global_position = a + Vector3.UP * 0.5
			enemy.global_position = b + Vector3.UP * 0.5
			found = true
			break
	assert_true(found, "Vorbedingung: Sichtlinie quer durch das Haus %s ist gesperrt" % house.name)
	if found:
		enemy.release_cover()
		enemy.change_state(SoldierIdleState.new(enemy))
		viewer.set_stance_override(Stance.Id.STAND)
		enemy.set_stance_override(Stance.Id.PRONE)
		var seen := false
		for i in 120:
			await get_tree().physics_frame
			if player_squads()[0].get_knowledge().is_current(enemy, VisionService.now()):
				seen = true
		assert_true(viewer.global_position.distance_to(enemy.global_position) < 40.0,
				"Vorbedingung: beide stehen noch am Haus (%.1f m)" % viewer.global_position.distance_to(enemy.global_position))
		assert_false(seen, "das Haus sperrt die Sicht zwischen zwei 24 m entfernten Soldaten")
		# Gegenprobe: ohne Haus dazwischen, 12 m entfernt, wird derselbe Gegner entdeckt.
		viewer.global_position = enemy.global_position + (enemy.global_position - center).normalized() * 12.0 + Vector3.UP * 0.3
		viewer.velocity = Vector3.ZERO
		var control := await wait_until(func() -> bool:
			return player_squads()[0].get_knowledge().is_current(enemy, VisionService.now()), 3.0)
		assert_true(control, "Gegenprobe: mit freier Sicht auf 12 m wird der liegende Gegner entdeckt")
	_restore(viewer)
	_restore(enemy)
	viewer.set_stance_override(GameSetup.PLAYER_START_STANCE)
	enemy.set_stance_override(Stance.AUTOMATIC)
	await wait_seconds(1.5)
	for own in player_squads():
		own.execute_fire_mode(false)


# ---------------------------------------------------------------- Befehlsleiste im echten HUD

func test_08_command_bar_follows_selection() -> void:
	await wait_frames(2)
	for text: String in ["Bewegen", "Rennen", "Angreifen", "Halt", "Feuer halten", "Stehen", "Hocken", "Liegen", "Auto", "Eingliedern"]:
		var button := _bar_button(text)
		assert_not_null(button, "Knopf „%s“ vorhanden" % text)
		if button:
			assert_true(button.disabled, "ohne Auswahl ist „%s“ gesperrt" % text)
	_key(KEY_1)
	assert_false(_bar_button("Liegen").disabled, "mit Auswahl bedienbar")
	var bar: CommandBar = _hud().get_node("CommandBar")
	assert_eq(bar._info.text, "Auswahl: 1. Trupp", "Infozeile nennt die Auswahl")
	_bar_button("Liegen").pressed.emit()
	await wait_frames(2)
	var squad := player_squads()[0]
	for soldier in squad.alive_soldiers():
		assert_eq(soldier.get_stance(), Stance.Id.PRONE, "„Liegen“: %s liegt" % soldier.name)
	for soldier in player_squads()[1].alive_soldiers():
		assert_eq(soldier.get_stance(), Stance.Id.CROUCH, "der nicht gewählte Trupp hockt weiter")
	_bar_button("Feuer halten").pressed.emit()
	assert_true(squad.is_holding_fire(), "„Feuer halten“ schaltet ein")
	await wait_frames(2)
	assert_true(_bar_button("Feuer halten").button_pressed, "Knopf zeigt den Zustand")
	_bar_button("Feuer halten").pressed.emit()
	assert_false(squad.is_holding_fire(), "und wieder aus")
	_bar_button("Hocken").pressed.emit()  # Ausgangshaltung wiederherstellen
	await wait_frames(2)
	assert_eq(squad.alive_soldiers()[0].get_stance(), Stance.Id.CROUCH, "wieder hockend")


func test_09_command_bar_and_squad_panel_do_not_overlap() -> void:
	await wait_frames(2)
	var bar: Control = _hud().get_node("CommandBar")
	var panel: Control = _hud().get_node("SquadPanel")
	var screen := get_viewport().get_visible_rect()
	assert_true(screen.encloses(bar.get_global_rect()), "Befehlsleiste liegt ganz im Bild (%s)" % bar.get_global_rect())
	assert_false(bar.get_global_rect().intersects(panel.get_global_rect()),
			"Befehlsleiste (%s) und Trupp-Leiste (%s) überdecken sich nicht" % [bar.get_global_rect(), panel.get_global_rect()])


# ---------------------------------------------------------------- Einzelbefehle und Rennen

func test_10_double_click_single_order_and_rejoin_key() -> void:
	var squad := player_squads()[0]
	var soldier := squad.alive_soldiers()[4]
	await _look_at_point(squad.get_center())
	var issued := watch(GameEvents.order_issued)
	_click(MOUSE_BUTTON_LEFT, _screen_of(soldier))
	_click(MOUSE_BUTTON_LEFT, _screen_of(soldier), true)
	var selection := player_controller().get_selection()
	assert_eq(selection.get_soldiers(), [soldier] as Array[Soldier], "Doppelklick wählt den einzelnen Soldaten")
	assert_eq(_icon_of(squad)._highlight, SquadIcon.Highlight.PARTIAL, "Icon halb hervorgehoben")
	_key(KEY_X)
	await wait_frames(2)
	assert_true(soldier.is_detached(), "Einzelbefehl setzt ihn eigenständig")
	assert_eq(soldier.get_stance(), Stance.Id.PRONE, "er liegt")
	assert_eq(squad.alive_soldiers()[0].get_stance(), Stance.Id.CROUCH, "der Trupp hockt weiter")
	var panel: SquadPanel = _hud().get_node("SquadPanel")
	assert_true((panel.get_child(0) as SquadButton).text.contains("1 eigenständig"),
			"Trupp-Leiste zeigt den Eigenständigen: %s" % (panel.get_child(0) as SquadButton).text)
	_key(KEY_R)
	assert_false(soldier.is_detached(), "R gliedert ihn wieder ein")
	assert_false((panel.get_child(0) as SquadButton).text.contains("eigenständig"), "Trupp-Leiste aktualisiert")
	var kinds: Array = []
	for args: Array in issued["args"]:
		kinds.append(args[0])
	assert_eq(kinds, [&"stance", &"rejoin"], "order_issued: stance, dann rejoin")
	_key(KEY_1)
	_key(KEY_C)
	await wait_frames(2)
	assert_eq(soldier.get_stance(), Stance.Id.CROUCH, "nach dem Eingliedern folgt er wieder dem Truppbefehl")


func test_11_double_right_click_runs_on_real_terrain() -> void:
	var squad := player_squads()[1]
	await _look_at_point(squad.get_center() + Vector3(0, 0, -15))
	_key(KEY_2)
	var issued := watch(GameEvents.order_issued)
	var target_screen := camera().unproject_position(squad.get_center() + Vector3(0, 0, -30))
	_click(MOUSE_BUTTON_RIGHT, target_screen, false, true)   # Alt: ohne Deckungssuche
	_click(MOUSE_BUTTON_RIGHT, target_screen, true, true)
	var kinds: Array = []
	for args: Array in issued["args"]:
		kinds.append(args[0])
	assert_eq(kinds, [&"move", &"run"], "order_issued: move, dann run")
	for soldier in squad.alive_soldiers():
		assert_true(soldier.is_running(), "%s rennt" % soldier.name)
	await wait_seconds(1.0)
	var start := {}
	for soldier in squad.alive_soldiers():
		start[soldier] = soldier.global_position
		assert_eq(soldier.get_stance(), Stance.Id.STAND, "%s rennt aufrecht (trotz Hock-Befehl vom Start)" % soldier.name)
	await wait_seconds(2.0)
	for soldier in squad.alive_soldiers():
		var moved: Vector3 = soldier.global_position - start[soldier]
		moved.y = 0.0
		assert_almost(moved.length() / 2.0, 4.5, 0.3, "%s rennt mit 4,5 m/s" % soldier.name)
	_bar_button("Halt").pressed.emit()
	for soldier in squad.alive_soldiers():
		assert_false(soldier.is_moving(), "„Halt“: %s steht" % soldier.name)
		assert_false(soldier.is_running(), "„Halt“: %s rennt nicht mehr" % soldier.name)
	assert_eq(issued["args"].back()[0], &"stop", "order_issued: stop")
	await wait_frames(3)
	assert_eq(squad.alive_soldiers()[0].get_stance(), Stance.Id.CROUCH, "nach dem Rennen gilt der Hock-Befehl wieder")
