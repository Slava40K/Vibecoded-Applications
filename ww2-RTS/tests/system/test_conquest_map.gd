extends "res://tests/framework/map_case.gd"
## Runde 6: "Flaggen halten" auf der echten Karte. GameSetup stellt Flaggen,
## Spielregeln, Verstärkung, Anzeigen und Gegner-KI auf; die Karte kommt aus dem
## Kartengenerator (maps_src/test_map/karte.json).
## Seit dem Verstärkungssystem (21.12.2026): drei Flaggen A, B, C (Marker
## Flag1–3), je Seite ein Schützentrupp zum Start, 500 Siegpunkte,
## Verstärkungspunkte am Kartenrand.
## Die Tests laufen in dieser Reihenfolge: Der erste prüft die Startaufstellung,
## bevor die KI (start_delay 5 s) losläuft.

const MARKERS := ["PlayerSquad1", "EnemySquad1", "EnemyPosition1", "PlayerReinforcement1", "PlayerReinforcement2",
	"EnemyReinforcement1", "EnemyReinforcement2", "Flag1", "Flag2", "Flag3"]
const FLAG_MARKERS := ["Flag1", "Flag2", "Flag3"]


## Die Flaggen in der Reihenfolge A, B, C.
func _flags() -> Array[CapturePoint]:
	var result: Array[CapturePoint] = []
	for letter in ["A", "B", "C"]:
		var flag := scene.get_node_or_null(NodePath("Flag" + letter)) as CapturePoint
		if flag:
			result.append(flag)
	return result


func _setup() -> GameSetup:
	return scene.get_node(^"GameSetup") as GameSetup


func _commander() -> EnemyCommander:
	return _setup().get_node_or_null(^"EnemyCommander") as EnemyCommander


func _marker(marker_name: String) -> Node3D:
	return scene.get_node_or_null(NodePath("SpawnPoints/" + marker_name)) as Node3D


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _nav_gap(p: Vector3) -> float:
	var c := NavigationServer3D.map_get_closest_point(scene.get_viewport().world_3d.navigation_map, p)
	return _flat(c, p)


func test_enemies_start_at_their_markers() -> void:
	assert_true(_setup().enemy_ai_enabled, "Vorbedingung: Gegner-KI an")
	assert_false(_setup().enemy_start_in_trench, "Vorbedingung: Start am eigenen Startpunkt")
	var squads := enemy_squads()
	assert_eq(squads.size(), 1, "ein Gegner-Trupp zum Start")
	assert_eq(player_squads().size(), 1, "ein Spieler-Trupp zum Start")
	for squad in squads + player_squads():
		assert_eq(squad.get_type_id(), _setup().start_squad_type, "%s ist ein Schützentrupp" % squad.get_display_name())
	for squad in squads:
		var marker := _marker(GameSetup.ENEMY_SQUADS.values()[0][1])
		assert_not_null(marker, "Startmarker der KI")
		if marker:
			assert_true(_flat(squad.get_center(), marker.global_position) < 10.0,
				"%s startet am Startmarker (Abstand %.1f m)" % [squad.get_display_name(), _flat(squad.get_center(), marker.global_position)])
	var player_marker := _marker(GameSetup.PLAYER_SQUADS.values()[0][0])
	assert_true(_flat(player_squads()[0].get_center(), player_marker.global_position) < 10.0, "Spieler startet am Marker PlayerSquad1")


func test_flags_stand_on_their_markers_and_on_navigation() -> void:
	var flags := _flags()
	assert_eq(flags.size(), FLAG_MARKERS.size(), "drei Flaggen aufgestellt")
	assert_eq(get_tree().get_nodes_in_group(&"capture_points").size(), FLAG_MARKERS.size(), "genau drei Flaggen")
	for i in flags.size():
		var flag := flags[i]
		assert_eq(flag.global_position, _marker(FLAG_MARKERS[i]).global_position, "%s am Marker %s" % [flag.display_name, FLAG_MARKERS[i]])
		assert_eq(flag.display_name, "Flagge %s" % String.chr(65 + i), "Name %s" % flag.display_name)
		assert_true(_nav_gap(flag.global_position) < 1.0, "%s auf dem Wegnetz" % flag.display_name)
		assert_eq(flag.get_owner_faction(), CapturePoint.NEUTRAL, "%s beginnt neutral" % flag.display_name)


## Fairness: Jede Seite hat eine nahe Flagge gleich weit vor sich, die mittlere
## Flagge liegt für beide gleich weit, und im Mittel sind alle Flaggen für
## beide Seiten gleich weit (je höchstens 5 % Unterschied).
func test_start_positions_are_fair_to_the_flags() -> void:
	var player := _marker("PlayerSquad1").global_position
	var enemy := _marker("EnemySquad1").global_position
	var to_player: Array[float] = []
	var to_enemy: Array[float] = []
	for marker_name: String in FLAG_MARKERS:
		var flag := _marker(marker_name).global_position
		to_player.append(_flat(player, flag))
		to_enemy.append(_flat(enemy, flag))
	var near_player: float = to_player.min()
	var near_enemy: float = to_enemy.min()
	assert_true(absf(near_player - near_enemy) <= 0.05 * near_player, "nächste Flagge gleich weit: Spieler %.0f m, Gegner %.0f m" % [near_player, near_enemy])
	assert_ne(to_player.find(near_player), to_enemy.find(near_enemy), "die nächste Flagge ist für beide eine andere")
	var mean_player: float = (to_player[0] + to_player[1] + to_player[2]) / 3.0
	var mean_enemy: float = (to_enemy[0] + to_enemy[1] + to_enemy[2]) / 3.0
	assert_true(absf(mean_player - mean_enemy) <= 0.05 * mean_player, "im Mittel gleich weit: Spieler %.0f m, Gegner %.0f m" % [mean_player, mean_enemy])
	assert_true(absf(to_player[1] - to_enemy[1]) <= 0.05 * to_player[1], "Flagge B in der Mitte: %.0f m / %.0f m" % [to_player[1], to_enemy[1]])


## Runde 6: Deckung an der Flagge bringen die Sandsackstellungen selbst mit
## (FlagCover entfällt nach K3). Geprüft: genug Deckungsplätze im Radius, alle
## auf dem Wegnetz, jetzt für jede der drei Flaggen.
func test_enough_cover_inside_every_capture_radius() -> void:
	for flag in _flags():
		var count := 0
		for node in get_tree().get_nodes_in_group(&"cover_points"):
			var cover := node as CoverPoint
			if cover == null or not flag.contains(cover.global_position):
				continue
			count += 1
			assert_true(_nav_gap(cover.global_position) < 0.5, "%s auf dem Wegnetz (%.2f m)" % [cover.get_path(), _nav_gap(cover.global_position)])
		assert_true(count >= CapturePoint.MAX_CAPTURERS, "genug Deckung an %s (%d)" % [flag.display_name, count])


func test_rules_and_huds_are_wired_to_the_flags() -> void:
	var rules := _setup().get_node_or_null(^"ConquestRules") as ConquestRules
	assert_not_null(rules, "ConquestRules angelegt")
	if rules:
		assert_eq(rules.score_to_win, _setup().score_to_win, "Punkte zum Sieg aus GameSetup")
		assert_eq(rules.score_to_win, 500.0, "500 Siegpunkte (Hilfetext)")
		assert_eq(rules.reinforcements, reinforcements(), "Regeln kennen die Verstärkung (kein Aus ohne Soldaten, solange Nachschub möglich)")
		assert_false(rules.is_over(), "Runde läuft")
	var hud := scene.get_node_or_null(^"HUD/ObjectiveHud") as ObjectiveHud
	assert_not_null(hud, "Anzeige oben in der Mitte")
	if hud:
		assert_eq(hud._points, _flags(), "Anzeige liest alle drei Flaggen")
		assert_eq(hud._flag_rows.size(), 3, "eine Spalte je Flagge")
		assert_eq(hud._rules, rules, "Anzeige liest die Spielregeln")
		assert_eq(hud._player_faction, _setup().player_faction, "aus Sicht des Spielers")
	var panel := scene.get_node_or_null(^"HUD/ReinforcementPanel") as ReinforcementPanel
	assert_not_null(panel, "Verstärkungsmenü oben rechts")
	if panel:
		assert_eq(panel._manager, reinforcements(), "Menü fordert beim Verstärkungssystem an")
		assert_eq(panel._faction, _setup().player_faction, "für die Partei des Spielers")


func test_reinforcement_points_come_from_the_markers() -> void:
	var manager := reinforcements()
	assert_not_null(manager, "Verstärkungssystem angelegt")
	if manager == null:
		return
	var player_faction := _setup().player_faction
	for pair in [[player_faction, GameSetup.PLAYER_REINFORCEMENT, GameSetup.NORTH],
			[Faction.opponent_of(player_faction), GameSetup.ENEMY_REINFORCEMENT, GameSetup.SOUTH]]:
		var spawns: Array = manager._spawns[pair[0]]
		assert_eq(spawns.size(), 2, "zwei Verstärkungspunkte für %s" % Faction.display_name(pair[0]))
		for i in spawns.size():
			var marker := _marker("%s%d" % [pair[1], i + 1])
			assert_eq(spawns[i][0], marker.global_position, "%s%d" % [pair[1], i + 1])
			assert_true((spawns[i][1] as Vector3).dot(pair[2]) > 0.99, "Blick zum Feind")
			assert_true(_nav_gap(spawns[i][0]) < 1.0, "auf dem Wegnetz")
		assert_eq(manager.check_request(pair[0], &"rifle"), ReinforcementManager.NOT_ENOUGH_POINTS,
			"zu Beginn reicht es für keinen Trupp (%.0f Punkte)" % manager.get_points(pair[0]))


func test_commander_leads_the_start_squad_with_trench_rally() -> void:
	var commander := _commander()
	assert_not_null(commander, "EnemyCommander angelegt")
	if commander == null:
		return
	assert_eq(commander.get_objectives(), _flags(), "Ziele sind alle drei Flaggen")
	assert_eq(commander._reinforcements, reinforcements(), "KI kauft beim Verstärkungssystem")
	assert_eq(commander._faction, Faction.opponent_of(_setup().player_faction), "für die Gegnerpartei")
	var ais := commander.get_squad_ais()
	assert_eq(ais.size(), 1, "der Starttrupp der KI")
	var trench := _marker(GameSetup.ENEMY_SQUADS.values()[0][0])
	for ai in ais:
		var squad := ai.get_squad()
		assert_false(squad.is_player_controlled(), "nur Gegner")
		assert_true(_flat(ai.get_rally(), trench.global_position) < 0.5, "%s sammelt im Graben" % squad.get_display_name())
		assert_true(_nav_gap(ai.get_rally()) < 1.0, "Sammelpunkt auf dem Wegnetz")
		assert_eq(ai.get_objective(), _flags()[2], "zuerst die nächste Flagge (C)")


func test_enemy_ai_advances_on_its_flag() -> void:
	var before: Dictionary = {}
	for ai in _commander().get_squad_ais():
		before[ai] = _flat(ai.get_squad().get_center(), ai.get_objective().global_position)
	await wait_seconds(45.0)
	for ai: SquadAI in before:
		var now := _flat(ai.get_squad().get_center(), ai.get_objective().global_position)
		assert_true(now < before[ai] - 30.0, "%s rückt vor: %.0f m -> %.0f m" % [ai.get_squad().get_display_name(), before[ai], now])
	for ai in _commander().get_squad_ais():
		assert_true(ai.get_state() is SquadAIAdvanceState or ai.get_state() is SquadAICaptureState,
			"ohne Feindberührung weiter Vorrücken oder Einnehmen: %s" % ai.get_state().get_state_name())


## Ablauf wie im Spiel: Punkte reichen, Knopf im Menü, nach der Lieferzeit
## steht der Trupp am ersten Verstärkungspunkt und erscheint in der Truppleiste.
func test_player_requests_a_squad_and_it_arrives() -> void:
	var manager := reinforcements()
	var faction := _setup().player_faction
	var panel := scene.get_node(^"HUD/ReinforcementPanel") as ReinforcementPanel
	var squad_panel := scene.get_node(^"HUD/SquadPanel")
	var buttons_before := squad_panel.get_child_count()
	manager.add_points(faction, SquadTypes.get_type(&"assault").cost - manager.get_points(faction) + 1.0)
	panel._refresh()
	assert_false((panel._buttons[&"assault"] as Button).disabled, "Sturmtrupp bezahlbar")
	assert_true((panel._buttons[&"elite"] as Button).disabled, "Elite noch zu teuer")
	var arrived := watch(GameEvents.reinforcement_arrived)
	(panel._buttons[&"assault"] as Button).pressed.emit()
	assert_eq(manager.pending_count(faction), 1, "angefordert")
	assert_true(manager.get_points(faction) < SquadTypes.get_type(&"rifle").cost, "Punkte abgezogen")
	await wait_seconds(manager.delivery_time + 1.0)
	var own: Array = arrived.args.filter(func(a: Array) -> bool: return (a[0] as Squad).get_faction() == faction)
	assert_eq(own.size(), 1, "eingetroffen")
	if own.is_empty():
		return
	var squad: Squad = own[0][0]
	assert_true(squad.is_player_controlled(), "Spieler steuert ihn")
	assert_eq(squad.get_type_id(), &"assault", "Sturmtrupp")
	assert_eq(squad.get_display_name(), "1. Sturmtrupp", "Name mit Nummer")
	assert_true(_flat(squad.get_center(), _marker("PlayerReinforcement1").global_position) < 10.0, "am ersten Verstärkungspunkt")
	await wait_frames(2)
	assert_eq(squad_panel.get_child_count(), buttons_before + 1, "neuer Knopf in der Truppleiste")
	assert_has(player_squads(), squad, "im SquadRegistry")


func test_help_panel_shows_help_text() -> void:
	var label := scene.get_node_or_null(^"HUD/Help/Label") as Label
	assert_not_null(label, "Label im Hilfefenster")
	if label:
		assert_eq(label.text, HelpPanel.HELP_TEXT, "Hilfetext kommt aus dem Code")
	assert_true(InputMap.has_action(&"toggle_help"), "Aktion toggle_help")
	var f1 := false
	for event in InputMap.action_get_events(&"toggle_help"):
		var key := event as InputEventKey
		if key and (key.keycode == KEY_F1 or key.physical_keycode == KEY_F1):
			f1 = true
	assert_true(f1, "F1 blendet die Hilfe ein und aus")


func test_markers_match_the_map_source() -> void:
	var text := FileAccess.get_file_as_string("res://maps_src/test_map/karte.json")
	assert_false(text.is_empty(), "karte.json lesbar")
	var spec: Variant = JSON.parse_string(_strip_comments(text))
	assert_true(spec is Dictionary, "karte.json ist gültiges JSON (mit //-Kommentaren)")
	if not spec is Dictionary:
		return
	var markers: Dictionary = spec.get("marker", {})
	for marker_name: String in MARKERS:
		assert_true(markers.has(marker_name), "Marker %s in karte.json" % marker_name)
		var m: Dictionary = markers.get(marker_name, {})
		var node := _marker(marker_name)
		if node and m.has("x"):
			assert_almost(node.global_position.x, float(m["x"]), 0.01, "%s: x wie in karte.json" % marker_name)
			assert_almost(node.global_position.z, float(m["z"]), 0.01, "%s: z wie in karte.json" % marker_name)


## Entfernt "//"-Kommentare außerhalb von Zeichenketten (wie tools/map_builder/spec.py).
static func _strip_comments(text: String) -> String:
	var out := PackedStringArray()
	for line in text.split("\n"):
		var in_string := false
		var cut := line.length()
		var i := 0
		while i < line.length():
			var c := line[i]
			if in_string and c == "\\":
				i += 2
				continue
			if c == "\"":
				in_string = not in_string
			elif not in_string and line.substr(i, 2) == "//":
				cut = i
				break
			i += 1
		out.append(line.substr(0, cut))
	return "\n".join(out)
