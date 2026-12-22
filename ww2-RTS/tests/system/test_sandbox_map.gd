extends "res://tests/framework/map_case.gd"
## Testmap (Sandbox, 22.12.2026): dieselbe Karte wie die Hauptkarte, aber ohne Starttrupps,
## Siegpunkte und Nachschub, Nebel aus, Gegner-KI angehalten. Über die [SandboxPanel]-Leiste
## und den [SandboxSpawner] setzt man Trupps und Panzer beider Seiten per Klick ab. F7 wechselt
## zwischen Hauptkarte und Testmap.
## Spezifikation: Kopfkommentare von sandbox_spawner.gd, sandbox_panel.gd und
## GameSetup.sandbox_mode, Hilfe (F7).

## Freie, ebene Wiese südlich der Dorfmitte (eigene Seite) und nördlich (Gegnerseite).
## Bewusst nicht auf einer Kachelecke des Geländes: Ein Strahl genau durch die gemeinsame
## Ecke mehrerer Kollisionskacheln wird von Jolt je nach Länge mal getroffen, mal nicht.
const OWN_SPOT := Vector3(-57.3, 0, 117.6)
const ENEMY_SPOT := Vector3(-57.3, 0, -117.6)


func get_map_path() -> String:
	return GameSetup.SANDBOX_MAP


func before_all() -> void:
	await super()
	# Spawner und Leiste kommen erst nach der Wegfindung
	await wait_until(func() -> bool: return _spawner() != null and _panel() != null, 10.0)


func after_each() -> void:
	if _spawner():
		_spawner().disarm()
		_spawner().set_enemy_ai(false)
	for squad in SquadRegistry.get_all():
		squad.free()
	for tank in get_tree().get_nodes_in_group(&"tanks"):
		(tank as Node).free()
	await wait_frames(2)


func _setup() -> GameSetup:
	return scene.get_node(^"GameSetup") as GameSetup


func _spawner() -> SandboxSpawner:
	return _setup().get_node_or_null(^"SandboxSpawner") as SandboxSpawner


func _panel() -> SandboxPanel:
	return scene.find_child("SandboxPanel", true, false) as SandboxPanel


func _manager() -> ReinforcementManager:
	return _setup().get_node_or_null(^"Reinforcements") as ReinforcementManager


func _commander() -> EnemyCommander:
	return _setup().get_node_or_null(^"EnemyCommander") as EnemyCommander


func _terrain() -> Terrain:
	return Terrain.find_for(scene)


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, _terrain().height_at(p.x, p.z), p.z)


func _push_click(button: MouseButton, pos: Vector2, shift: bool = false) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.position = pos
		ev.global_position = pos
		ev.pressed = pressed
		ev.shift_pressed = shift
		get_viewport().push_input(ev, true)
		await wait_frames(1)


## Bildschirmpunkt über einer Stelle der Karte (Kamera vorher dorthin schauen lassen).
func _look_at_ground(spot: Vector3) -> Vector2:
	var rig := camera().get_parent().get_parent() as RTSCamera
	rig.global_position = Vector3(spot.x, rig.global_position.y, spot.z)
	await wait_frames(3)
	return camera().unproject_position(_ground(spot))


# --- Aufbau der Testmap -------------------------------------------------------------------

func test_sandbox_scene_inherits_the_main_map() -> void:
	assert_true(_setup().sandbox_mode, "GameSetup im Sandbox-Modus")
	assert_not_null(scene.get_node_or_null(^"Navigation"), "Gelände der Hauptkarte vorhanden")
	assert_not_null(scene.get_node_or_null(^"PlayerController"), "Spielersteuerung vorhanden")
	var main := load(GameSetup.MAIN_MAP) as PackedScene
	var state := main.get_state()
	var sandbox_flag := false
	for i in state.get_node_count():
		if state.get_node_name(i) == &"GameSetup":
			for p in state.get_node_property_count(i):
				if state.get_node_property_name(i, p) == &"sandbox_mode" and state.get_node_property_value(i, p) == true:
					sandbox_flag = true
	assert_false(sandbox_flag, "die Hauptkarte bleibt im normalen Modus")


func test_no_starting_squads_score_or_supply() -> void:
	assert_eq(SquadRegistry.get_all().size(), 0, "keine Starttrupps")
	assert_null(_setup().get_node_or_null(^"ConquestRules"), "keine Siegpunkte")
	assert_null(scene.find_child("ObjectiveHud", true, false), "keine Punkteanzeige")
	assert_null(scene.find_child("ReinforcementPanel", true, false), "kein Verstärkungsmenü")
	var manager := _manager()
	assert_not_null(manager, "Verstärkungssystem zum Absetzen vorhanden")
	if manager:
		# Seit 22.12.2026 kommt der Ertrag aus der Ertragsregel (ScoreIncomeRule).
		assert_eq(manager.income_rule.income_per_second(0, 0.0), 0.0, "kein Grundnachschub")
		assert_eq(manager.income_rule.income_per_second(3, 0.0), 0.0, "kein Nachschub für Flaggen")
		assert_eq(get_tree().get_nodes_in_group(FieldHQ.GROUP).size(), 0, "keine Feldquartiere auf der Testmap")


func test_fog_off_and_enemy_ai_stopped_at_start() -> void:
	assert_false(_spawner().is_fog_enabled(), "Nebel des Krieges aus")
	assert_true(_spawner().has_enemy_ai(), "Gegner-KI vorhanden")
	assert_false(_spawner().is_enemy_ai_enabled(), "Gegner-KI angehalten")


func test_panel_has_a_button_for_every_unit_of_both_sides() -> void:
	var panel := _panel()
	for faction: Faction.Id in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		for type in SquadTypes.all():
			assert_not_null(panel.get_button(faction, type.id), "Knopf %s für Partei %d" % [type.id, faction])
		for type in TankTypes.all():
			var button := panel.get_button(faction, type.id)
			if type.faction == faction:
				assert_not_null(button, "Panzer %s für die eigene Partei" % type.id)
			else:
				assert_null(button, "kein Panzer %s für die andere Partei" % type.id)


# --- Absetzen -----------------------------------------------------------------------------

func test_can_spawn_rules() -> void:
	for type in SquadTypes.all():
		assert_true(SandboxSpawner.can_spawn(Faction.Id.GERMAN, type.id), "Trupp %s deutsch" % type.id)
		assert_true(SandboxSpawner.can_spawn(Faction.Id.SOVIET, type.id), "Trupp %s sowjetisch" % type.id)
	for type in TankTypes.all():
		assert_true(SandboxSpawner.can_spawn(type.faction, type.id), "Panzer %s eigene Partei" % type.id)
		assert_false(SandboxSpawner.can_spawn(Faction.opponent_of(type.faction), type.id), "Panzer %s nicht für die andere" % type.id)
	assert_false(SandboxSpawner.can_spawn(Faction.Id.GERMAN, &"gibt_es_nicht"), "unbekannter Typ")


func test_spawn_every_squad_type_for_both_sides_on_the_ground() -> void:
	var spawner := _spawner()
	var x := -150.0
	for faction: Faction.Id in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		for type in SquadTypes.all():
			var spot := Vector3(x, 0, OWN_SPOT.z if faction == Faction.Id.GERMAN else ENEMY_SPOT.z)
			x += 14.0
			var squad := spawner.spawn(faction, type.id, _ground(spot)) as Squad
			assert_not_null(squad, "Trupp %s/%d abgesetzt" % [type.id, faction])
			if squad == null:
				continue
			assert_eq(squad.get_faction(), faction, "richtige Partei")
			assert_eq(squad.get_type_id(), type.id, "richtiger Typ")
			assert_eq(squad.is_player_controlled(), faction == Faction.Id.GERMAN, "nur eigene Trupps steuert der Spieler")
			for s in squad.alive_soldiers():
				var ground := _terrain().height_at(s.global_position.x, s.global_position.z)
				assert_true(absf(s.global_position.y - ground) < 0.6,
						"%s/%s steht auf dem Gelände (y %.2f, Boden %.2f)" % [squad.get_display_name(), s.name, s.global_position.y, ground])
	await wait_seconds(1.0)
	for squad in SquadRegistry.get_all():
		for s in squad.alive_soldiers():
			var ground := _terrain().height_at(s.global_position.x, s.global_position.z)
			assert_true(s.global_position.y > ground - 0.5, "%s ist nicht durch das Gelände gefallen" % s.name)


func test_player_units_face_north_enemies_south() -> void:
	var own := _spawner().spawn(Faction.Id.GERMAN, &"rifle", _ground(OWN_SPOT)) as Squad
	var enemy := _spawner().spawn(Faction.Id.SOVIET, &"rifle", _ground(ENEMY_SPOT)) as Squad
	assert_true(own.get_enemy_direction().dot(GameSetup.NORTH) > 0.9, "eigener Trupp blickt nach Norden")
	assert_true(enemy.get_enemy_direction().dot(GameSetup.SOUTH) > 0.9, "Gegner blickt nach Süden")


func test_spawn_tanks_for_both_sides() -> void:
	var watch_spawn := watch(_spawner().unit_spawned)
	var x := -100.0
	for type in TankTypes.all():
		var spot := Vector3(x, 0, OWN_SPOT.z if type.faction == Faction.Id.GERMAN else ENEMY_SPOT.z)
		x += 25.0
		var tank := _spawner().spawn(type.faction, type.id, _ground(spot)) as Tank
		assert_not_null(tank, "Panzer %s abgesetzt" % type.id)
		if tank:
			assert_eq(tank.player_controlled, type.faction == Faction.Id.GERMAN, "nur eigene Panzer steuert der Spieler")
			assert_true(absf(tank.global_position.y - _terrain().height_at(tank.global_position.x, tank.global_position.z)) < 1.0, "auf dem Boden")
	assert_eq(watch_spawn["count"], TankTypes.all().size(), "unit_spawned je Panzer")
	# Panzer des Spielers bekommen ihre Steuerung verzögert (TankController.ensure_for)
	await wait_frames(3)


func test_no_limit_cost_or_delivery_time() -> void:
	var manager := _manager()
	var before := manager.get_points(Faction.Id.GERMAN)
	for i in 8:
		_spawner().spawn(Faction.Id.GERMAN, &"elite", _ground(OWN_SPOT + Vector3(i * 12.0, 0, 0)))
	assert_eq(SquadRegistry.get_player_squads().size(), 8, "mehr als 6 Trupps zugleich, sofort da")
	assert_eq(manager.get_points(Faction.Id.GERMAN), before, "kostet keine Punkte")


# --- Wahl und Klick -------------------------------------------------------------------------

func test_arm_and_disarm_signal_and_toggle() -> void:
	var spawner := _spawner()
	var w := watch(spawner.armed_changed)
	spawner.arm(Faction.Id.SOVIET, &"mg")
	assert_true(spawner.is_armed(), "gewählt")
	assert_eq(spawner.get_armed_faction(), Faction.Id.SOVIET, "Partei")
	assert_eq(spawner.get_armed_type(), &"mg", "Typ")
	assert_true(_panel().get_button(Faction.Id.SOVIET, &"mg").button_pressed, "Knopf zeigt die Wahl")
	spawner.arm(Faction.Id.SOVIET, &"mg")
	assert_false(spawner.is_armed(), "dieselbe Wahl noch einmal hebt sie auf")
	assert_false(_panel().get_button(Faction.Id.SOVIET, &"mg").button_pressed, "Knopf wieder aus")
	assert_eq(w["count"], 2, "zwei Meldungen")


func test_left_click_spawns_and_disarms() -> void:
	var pos := await _look_at_ground(OWN_SPOT)
	_spawner().arm(Faction.Id.GERMAN, &"recon")
	var w := watch(_spawner().unit_spawned)
	await _push_click(MOUSE_BUTTON_LEFT, pos)
	assert_eq(w["count"], 1, "ein Trupp abgesetzt")
	assert_false(_spawner().is_armed(), "Wahl danach aufgehoben")
	if w["count"] == 1:
		var squad := w["args"][0][0] as Squad
		assert_true(Vector2(squad.get_center().x, squad.get_center().z).distance_to(Vector2(OWN_SPOT.x, OWN_SPOT.z)) < 6.0,
				"dort, wo geklickt wurde (%s)" % squad.get_center())


func test_shift_click_keeps_the_choice() -> void:
	var pos := await _look_at_ground(OWN_SPOT)
	_spawner().arm(Faction.Id.SOVIET, &"sniper")
	var w := watch(_spawner().unit_spawned)
	await _push_click(MOUSE_BUTTON_LEFT, pos, true)
	await _push_click(MOUSE_BUTTON_LEFT, pos + Vector2(60, 0), true)
	assert_eq(w["count"], 2, "zwei Trupps mit Shift")
	assert_true(_spawner().is_armed(), "Wahl bleibt")


func test_right_click_and_escape_cancel() -> void:
	var pos := await _look_at_ground(OWN_SPOT)
	var w := watch(_spawner().unit_spawned)
	_spawner().arm(Faction.Id.GERMAN, &"rifle")
	await _push_click(MOUSE_BUTTON_RIGHT, pos)
	assert_false(_spawner().is_armed(), "Rechtsklick hebt auf")
	_spawner().arm(Faction.Id.GERMAN, &"rifle")
	var esc := InputEventAction.new()
	esc.action = &"cancel_order"
	esc.pressed = true
	get_viewport().push_input(esc)
	await wait_frames(1)
	assert_false(_spawner().is_armed(), "Esc hebt auf")
	assert_eq(w["count"], 0, "nichts abgesetzt")


func test_armed_click_does_not_order_the_selected_squad() -> void:
	var squad := _spawner().spawn(Faction.Id.GERMAN, &"rifle", _ground(OWN_SPOT + Vector3(30, 0, 0))) as Squad
	await wait_frames(2)
	player_controller().get_selection().select_only(squad)
	var start := squad.get_center()
	var pos := await _look_at_ground(OWN_SPOT + Vector3(-30, 0, 0))
	_spawner().arm(Faction.Id.GERMAN, &"mg")
	await _push_click(MOUSE_BUTTON_LEFT, pos)
	await wait_seconds(1.5)
	assert_true(squad.get_center().distance_to(start) < 1.5, "der Klick zum Absetzen bewegt keinen eigenen Trupp")
	assert_eq(SquadRegistry.get_player_squads().size(), 2, "neuer Trupp abgesetzt")


func test_unarmed_clicks_go_to_the_player_controller() -> void:
	var pos := await _look_at_ground(OWN_SPOT)
	var w := watch(_spawner().unit_spawned)
	await _push_click(MOUSE_BUTTON_LEFT, pos)
	assert_eq(w["count"], 0, "ohne Wahl wird nichts abgesetzt")


# --- Schalter --------------------------------------------------------------------------------

func test_fog_switch() -> void:
	_spawner().set_fog_enabled(true)
	assert_true(_spawner().is_fog_enabled(), "Nebel an")
	_spawner().set_fog_enabled(false)
	assert_false(_spawner().is_fog_enabled(), "Nebel aus")


func test_enemy_ai_takes_over_units_spawned_before() -> void:
	var enemy := _spawner().spawn(Faction.Id.SOVIET, &"rifle", _ground(ENEMY_SPOT)) as Squad
	await wait_frames(2)
	var start := enemy.get_center()
	await wait_seconds(3.0)
	assert_true(enemy.get_center().distance_to(start) < 2.0, "ohne KI bleibt der Gegner stehen")
	_spawner().set_enemy_ai(true)
	assert_true(_spawner().is_enemy_ai_enabled(), "KI läuft sofort (keine Wartezeit)")
	var has_ai := false
	for ai in _commander().get_squad_ais():
		if ai.get_squad() == enemy:
			has_ai = true
	assert_true(has_ai, "die KI führt auch den vorher abgesetzten Trupp")
	var moved := await wait_until(func() -> bool: return enemy.get_center().distance_to(start) > 5.0, 20.0)
	assert_true(moved, "der Trupp rückt unter KI-Führung vor")
	_spawner().set_enemy_ai(false)
	assert_false(_spawner().is_enemy_ai_enabled(), "KI wieder angehalten")


func test_enemy_ai_does_not_buy_units() -> void:
	_spawner().spawn(Faction.Id.SOVIET, &"rifle", _ground(ENEMY_SPOT))
	_spawner().set_enemy_ai(true)
	await wait_seconds(EnemyCommander.PURCHASE_INTERVAL + 2.0)
	assert_eq(SquadRegistry.get_all().size(), 1, "keine gekauften Trupps")
	assert_eq(_manager().pending_count(Faction.Id.SOVIET), 0, "nichts angefordert")


# --- F7 -----------------------------------------------------------------------------------------

func test_f7_is_bound_and_named_in_the_help() -> void:
	assert_true(InputMap.has_action(&"toggle_sandbox"), "Aktion toggle_sandbox")
	var keys: Array = []
	for ev in InputMap.action_get_events(&"toggle_sandbox"):
		if ev is InputEventKey:
			keys.append((ev as InputEventKey).physical_keycode)
	assert_has(keys, KEY_F7, "F7 schaltet um")
	assert_true(HelpPanel.HELP_TEXT.contains("F7"), "Hilfe nennt F7")
