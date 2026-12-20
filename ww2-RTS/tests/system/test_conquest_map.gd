extends "res://tests/framework/map_case.gd"
## Runde 6: "Flagge halten" auf der echten Karte. GameSetup stellt Flagge,
## Spielregeln, Anzeige und Gegner-KI auf; die Karte kommt aus dem
## Kartengenerator (maps_src/test_map/karte.json).
## Die Tests laufen in dieser Reihenfolge: Der erste prüft die Startaufstellung,
## bevor die KI (start_delay 5 s) losläuft.

const MARKERS := ["PlayerSquad1", "PlayerSquad2", "EnemySquad1", "EnemySquad2", "EnemyPosition1", "EnemyPosition2", "Flag"]


func _flag() -> CapturePoint:
	return scene.get_node_or_null(^"Flag") as CapturePoint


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
	assert_eq(squads.size(), 2, "zwei Gegner-Trupps")
	for squad in squads:
		var marker_name: String = GameSetup.ENEMY_SQUADS[squad.get_display_name()][1]
		var marker := _marker(marker_name)
		assert_not_null(marker, "Marker %s" % marker_name)
		if marker:
			assert_true(_flat(squad.get_center(), marker.global_position) < 10.0,
				"%s startet bei %s (Abstand %.1f m)" % [squad.get_display_name(), marker_name, _flat(squad.get_center(), marker.global_position)])


func test_flag_stands_on_its_marker_and_on_navigation() -> void:
	var flag := _flag()
	assert_not_null(flag, "Flagge aufgestellt")
	if flag == null:
		return
	assert_eq(flag.global_position, _marker("Flag").global_position, "am Marker Flag")
	assert_true(_nav_gap(flag.global_position) < 1.0, "auf dem Wegnetz")
	assert_eq(get_tree().get_nodes_in_group(&"capture_points").size(), 1, "genau eine Flagge")


func test_start_positions_are_equally_far_from_the_flag() -> void:
	var flag := _marker("Flag").global_position
	var player := (_flat(_marker("PlayerSquad1").global_position, flag) + _flat(_marker("PlayerSquad2").global_position, flag)) / 2.0
	var enemy := (_flat(_marker("EnemySquad1").global_position, flag) + _flat(_marker("EnemySquad2").global_position, flag)) / 2.0
	assert_true(absf(player - enemy) <= 0.05 * player, "gleich weit zur Flagge: Spieler %.0f m, Gegner %.0f m" % [player, enemy])


func test_flag_cover_points_lie_inside_the_capture_radius() -> void:
	var root := scene.get_node_or_null(^"FlagCover")
	assert_not_null(root, "Knoten FlagCover")
	if root == null:
		return
	var flag := _flag()
	var count := 0
	for node in root.get_children():
		var cover := node as CoverPoint
		assert_not_null(cover, "%s ist ein Deckungspunkt" % node.name)
		if cover == null:
			continue
		count += 1
		assert_true(flag.contains(cover.global_position), "%s im Eroberungsradius" % cover.name)
		assert_true(_nav_gap(cover.global_position) < 0.5, "%s auf dem Wegnetz (%.2f m)" % [cover.name, _nav_gap(cover.global_position)])
	assert_true(count >= CapturePoint.MAX_CAPTURERS, "genug Deckung an der Flagge (%d)" % count)


func test_rules_and_hud_are_wired_to_the_flag() -> void:
	var rules := _setup().get_node_or_null(^"ConquestRules") as ConquestRules
	assert_not_null(rules, "ConquestRules angelegt")
	if rules:
		assert_eq(rules.score_to_win, _setup().score_to_win, "Punkte zum Sieg aus GameSetup")
		assert_eq(rules.score_to_win, 300.0, "300 Punkte (Hilfetext)")
		assert_false(rules.is_over(), "Runde läuft")
	var hud := scene.get_node_or_null(^"HUD/ObjectiveHud") as ObjectiveHud
	assert_not_null(hud, "Anzeige oben in der Mitte")
	if hud:
		assert_eq(hud._point, _flag(), "Anzeige liest die Flagge")
		assert_eq(hud._rules, rules, "Anzeige liest die Spielregeln")
		assert_eq(hud._player_faction, _setup().player_faction, "aus Sicht des Spielers")


func test_commander_leads_both_enemy_squads_with_trench_rally() -> void:
	var commander := _commander()
	assert_not_null(commander, "EnemyCommander angelegt")
	if commander == null:
		return
	assert_eq(commander.get_objective(), _flag(), "Ziel ist die Flagge")
	var ais := commander.get_squad_ais()
	assert_eq(ais.size(), 2, "beide Gegner-Trupps")
	for ai in ais:
		var squad := ai.get_squad()
		assert_false(squad.is_player_controlled(), "nur Gegner")
		var trench := _marker(GameSetup.ENEMY_SQUADS[squad.get_display_name()][0])
		assert_true(_flat(ai.get_rally(), trench.global_position) < 0.5, "%s sammelt im Graben" % squad.get_display_name())
		assert_true(_nav_gap(ai.get_rally()) < 1.0, "Sammelpunkt auf dem Wegnetz")
	if ais.size() == 2:
		assert_ne(ais[0].get_goal(), ais[1].get_goal(), "eigene Angriffsbahnen")


func test_enemy_ai_advances_on_the_flag() -> void:
	var flag := _flag().global_position
	var before: Dictionary = {}
	for squad in enemy_squads():
		before[squad] = _flat(squad.get_center(), flag)
	await wait_seconds(45.0)
	for squad: Squad in before:
		var now := _flat(squad.get_center(), flag)
		assert_true(now < before[squad] - 30.0, "%s rückt vor: %.0f m -> %.0f m" % [squad.get_display_name(), before[squad], now])
	for ai in _commander().get_squad_ais():
		assert_true(ai.get_state() is SquadAIAdvanceState, "ohne Feindberührung weiter Vorrücken: %s" % ai.get_state().get_state_name())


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
