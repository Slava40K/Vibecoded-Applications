extends "res://tests/framework/map_case.gd"
## Feldquartiere auf der echten Karte (22.12.2026, konzepte/field_hq.md).
## GameSetup stellt an den Markern PlayerHQ und EnemyHQ je ein [FieldHQ] mit
## Besatzung auf und verbindet es mit Spielregeln, Anzeige und Gegner-KI; die
## Marker und die Sandsäcke kommen aus dem Kartengenerator
## (maps_src/test_map/karte.json).
## Der letzte Test beendet die Runde (Feldquartier fällt) und muss am Ende stehen.

const GERMAN := Faction.Id.GERMAN
const SOVIET := Faction.Id.SOVIET
## Sollwerte aus karte.json (marker.PlayerHQ / marker.EnemyHQ).
const PLAYER_HQ_SPOT := Vector2(100, 450)
const ENEMY_HQ_SPOT := Vector2(100, -450)


func _setup() -> GameSetup:
	return scene.get_node(^"GameSetup") as GameSetup


func _marker(marker_name: String) -> Node3D:
	return scene.get_node_or_null(NodePath("SpawnPoints/" + marker_name)) as Node3D


func _player_hq() -> FieldHQ:
	return scene.get_node_or_null(^"FieldPlayerHQ") as FieldHQ


func _enemy_hq() -> FieldHQ:
	return scene.get_node_or_null(^"FieldEnemyHQ") as FieldHQ


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _nav_gap(p: Vector3) -> float:
	var c := NavigationServer3D.map_get_closest_point(scene.get_viewport().world_3d.navigation_map, p)
	return _flat(c, p)


func _garrison_of(faction: Faction.Id) -> Squad:
	for squad in garrison_squads():
		if squad.get_faction() == faction:
			return squad
	return null


func test_map_has_both_headquarters_markers() -> void:
	var player := _marker(GameSetup.PLAYER_HQ_MARKER)
	var enemy := _marker(GameSetup.ENEMY_HQ_MARKER)
	assert_not_null(player, "Marker PlayerHQ")
	assert_not_null(enemy, "Marker EnemyHQ")
	if player == null or enemy == null:
		return
	assert_true(Vector2(player.global_position.x, player.global_position.z).distance_to(PLAYER_HQ_SPOT) < 0.5, "PlayerHQ wie in karte.json")
	assert_true(Vector2(enemy.global_position.x, enemy.global_position.z).distance_to(ENEMY_HQ_SPOT) < 0.5, "EnemyHQ wie in karte.json")
	assert_true((-player.global_basis.z).dot(Vector3.FORWARD) > 0.9, "PlayerHQ blickt nach Norden (zum Feind)")
	assert_true((-enemy.global_basis.z).dot(Vector3.BACK) > 0.9, "EnemyHQ blickt nach Süden (zum Feind)")


func test_headquarters_stand_on_their_markers() -> void:
	var player := _player_hq()
	var enemy := _enemy_hq()
	assert_not_null(player, "Feldquartier des Spielers aufgestellt")
	assert_not_null(enemy, "Feldquartier des Gegners aufgestellt")
	if player == null or enemy == null:
		return
	assert_eq(get_tree().get_nodes_in_group(FieldHQ.GROUP).size(), 2, "genau zwei Feldquartiere")
	assert_eq(player.faction, _setup().player_faction, "eigenes Feldquartier gehört dem Spieler")
	assert_eq(enemy.faction, Faction.opponent_of(_setup().player_faction), "das andere gehört dem Gegner")
	assert_eq(player.global_position, _marker("PlayerHQ").global_position, "am Marker PlayerHQ")
	assert_eq(enemy.global_position, _marker("EnemyHQ").global_position, "am Marker EnemyHQ")
	for hq: FieldHQ in [player, enemy]:
		assert_true(_nav_gap(hq.global_position) < 1.5, "%s erreichbar (Wegnetz %.2f m)" % [hq.name, _nav_gap(hq.global_position)])
		assert_eq(hq.get_progress(), 0.0, "%s ist zu Beginn sicher" % hq.name)
		assert_false(hq.is_under_attack(), "%s wird nicht angegriffen" % hq.name)
		assert_not_null(hq._visual, "%s hat eine Darstellung" % hq.name)


func test_headquarters_lie_behind_the_start_points_far_from_the_flags() -> void:
	var player := _player_hq().global_position
	var enemy := _enemy_hq().global_position
	assert_true(player.z > _marker("PlayerSquad1").global_position.z, "eigenes Feldquartier hinter dem Startpunkt des Spielers")
	assert_true(enemy.z < _marker("EnemySquad1").global_position.z, "feindliches Feldquartier hinter dem Startpunkt des Gegners")
	# Gleich weit zur Mitte: Keine Seite hat den kürzeren Weg.
	assert_true(absf(absf(player.z) - absf(enemy.z)) < 1.0, "beide Feldquartiere gleich weit von der Mitte")
	for flag: CapturePoint in get_tree().get_nodes_in_group(&"capture_points"):
		assert_true(_flat(flag.global_position, player) > 200.0, "%s weit weg vom eigenen Feldquartier" % flag.display_name)
		assert_true(_flat(flag.global_position, enemy) > 200.0, "%s weit weg vom feindlichen Feldquartier" % flag.display_name)
	# Verstärkung erscheint nicht im Einnahmeradius (sonst stünde sie sofort im Gefecht um das Feldquartier).
	for i in range(1, GameSetup.MAX_FLAGS + 1):
		var own := _marker("%s%d" % [GameSetup.PLAYER_REINFORCEMENT, i])
		if own:
			assert_false(_player_hq().contains(own.global_position), "PlayerReinforcement%d außerhalb des Radius" % i)
		var other := _marker("%s%d" % [GameSetup.ENEMY_REINFORCEMENT, i])
		if other:
			assert_false(_enemy_hq().contains(other.global_position), "EnemyReinforcement%d außerhalb des Radius" % i)


func test_each_headquarters_has_a_garrison_inside_its_radius() -> void:
	assert_eq(garrison_squads().size(), 2, "je Seite eine Besatzung")
	for hq: FieldHQ in [_player_hq(), _enemy_hq()]:
		var garrison := _garrison_of(hq.faction as Faction.Id)
		assert_not_null(garrison, "Besatzung für %s" % hq.name)
		if garrison == null:
			continue
		assert_false(garrison.is_player_controlled(), "Besatzung ist nicht steuerbar")
		assert_eq(garrison.get_display_name(), HQDefenseBuilder.GARRISON_NAME, "Name der Besatzung")
		assert_true(garrison.get_alive_strength() > 0, "Besatzung lebt")
		for soldier in garrison.alive_soldiers():
			assert_true(hq.contains(soldier.global_position),
				"%s steht im Radius (%.1f m von der Mitte)" % [soldier.name, _flat(soldier.global_position, hq.global_position)])
			assert_true(_nav_gap(soldier.global_position) < 1.0, "%s steht auf dem Wegnetz" % soldier.name)
	assert_false(player_squads().has(_garrison_of(_setup().player_faction)), "eigene Besatzung gehört nicht zu den steuerbaren Trupps")


func test_garrison_does_not_count_against_the_squad_limit() -> void:
	var manager := _setup().get_node(^"Reinforcements") as ReinforcementManager
	assert_eq(manager.squad_count(_setup().player_faction), player_squads().size(), "Höchstzahl zählt nur steuerbare Trupps")
	assert_eq(manager.squad_count(Faction.opponent_of(_setup().player_faction)), enemy_squads().size(), "auch beim Gegner")


func test_sandbags_give_cover_inside_each_radius() -> void:
	for hq: FieldHQ in [_player_hq(), _enemy_hq()]:
		var count := 0
		for node in get_tree().get_nodes_in_group(&"cover_points"):
			var cover := node as CoverPoint
			if cover and hq.contains(cover.global_position):
				count += 1
		assert_true(count >= FieldHQ.MAX_CAPTURERS, "genug Deckung am %s (%d Plätze)" % [hq.name, count])


func test_rules_hud_and_ai_know_the_headquarters() -> void:
	var rules := _setup().get_node_or_null(^"ConquestRules") as ConquestRules
	assert_not_null(rules, "ConquestRules angelegt")
	if rules:
		assert_eq(rules.get_headquarters().size(), 2, "Spielregeln kennen beide Feldquartiere")
		assert_false(rules.is_over(), "Runde läuft")
	var hud := scene.get_node_or_null(^"HUD/ObjectiveHud") as ObjectiveHud
	assert_not_null(hud, "Anzeige oben in der Mitte")
	if hud:
		assert_eq(hud._headquarters.size(), 2, "Anzeige zeigt beide Feldquartiere")
		assert_eq(hud._headquarters[0], _player_hq(), "das eigene zuerst")
	var notices := 0
	for child in scene.get_node(^"HUD").get_children():
		if child is HQNotice:
			notices += 1
	assert_eq(notices, 1, "Meldungen zum Feldquartier eingehängt")
	var commander := _setup().get_node_or_null(^"EnemyCommander") as EnemyCommander
	assert_not_null(commander, "EnemyCommander angelegt")
	if commander:
		assert_eq(commander.get_own_headquarters(), _enemy_hq(), "KI verteidigt ihr Feldquartier")
		assert_eq(commander.get_enemy_headquarters(), _player_hq(), "KI greift das des Spielers an")
		for ai in commander.get_squad_ais():
			assert_false(ai.get_squad().is_garrison(), "die KI führt die Besatzung nicht")


func test_help_explains_the_new_goal() -> void:
	assert_true(HelpPanel.HELP_TEXT.contains("Feldquartier"), "Hilfe nennt das Feldquartier")
	assert_false(HelpPanel.HELP_TEXT.contains("Siegpunkte"), "Hilfe nennt keine Siegpunkte mehr")


## Muss der letzte Test bleiben: Danach ist die Runde vorbei.
func test_capturing_the_enemy_headquarters_ends_the_match() -> void:
	var rules := _setup().get_node(^"ConquestRules") as ConquestRules
	var hq := _enemy_hq()
	var ended := watch(GameEvents.match_ended)
	hq.set_physics_process(false)  # von Hand takten, die echte Besatzung zählt dann nicht mit
	hq.set_present(0, 4) if hq.faction == SOVIET else hq.set_present(4, 0)
	hq.advance(hq.capture_time)
	assert_true(hq.is_captured(), "Feldquartier gefallen")
	rules._resolve_hq_captures()
	var paused := get_tree().paused
	get_tree().paused = false
	assert_true(rules.is_over(), "Runde beendet")
	assert_true(paused, "Spiel angehalten")
	assert_eq(ended.count, 1, "match_ended einmal gesendet")
	if ended.count == 1:
		assert_eq(ended.args[0][0], _setup().player_faction, "der Spieler gewinnt")
		assert_eq(ended.args[0][1], ConquestRules.REASON_HQ_CAPTURED, "Grund: Feldquartier eingenommen")
