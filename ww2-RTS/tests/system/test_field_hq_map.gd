extends "res://tests/framework/map_case.gd"
## Feldquartiere auf der echten Karte (22.12.2026, konzepte/field_hq.md).
## GameSetup stellt an den Markern PlayerHQ und EnemyHQ je ein [FieldHQ] mit
## Befestigung ([HQFortification]: Haus, Sandsackwälle, MG-Nester,
## Panzerabwehrkanone) und Besatzung auf und verbindet es mit Spielregeln,
## Anzeige und Gegner-KI; die Marker kommen aus dem Kartengenerator
## (maps_src/test_map/karte.json).
## Der letzte Test beendet die Runde (Feldquartier fällt) und muss am Ende stehen.

const GERMAN := Faction.Id.GERMAN
const SOVIET := Faction.Id.SOVIET
## Sollwerte aus karte.json (marker.PlayerHQ / marker.EnemyHQ).
const PLAYER_HQ_SPOT := Vector2(100, 450)
const ENEMY_HQ_SPOT := Vector2(-100, -450)
## So weit dürfen sich entsprechende Wege beider Seiten unterscheiden (Anteil).
const FAIR_PATH_TOLERANCE := 0.1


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


## Alle Trupps der Besatzung von [param faction].
func _garrisons_of(faction: Faction.Id) -> Array[Squad]:
	var result: Array[Squad] = []
	for squad in garrison_squads():
		if squad.get_faction() == faction:
			result.append(squad)
	return result


## Die Befestigung am Feldquartier [param hq].
func _fortification_of(hq: FieldHQ) -> HQFortification:
	for node in get_tree().get_nodes_in_group(HQFortification.GROUP):
		var fortification := node as HQFortification
		if fortification and _flat(fortification.global_position, hq.global_position) < 1.0:
			return fortification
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


## Länge des Laufwegs von [param from] nach [param to] (m), −1 ohne Weg. Lange
## Wege brauchen eine höhere Suchgrenze als die Vorgabe des Servers.
func _walk(from: Vector3, to: Vector3) -> float:
	var query := NavigationPathQueryParameters3D.new()
	query.map = scene.get_viewport().world_3d.navigation_map
	query.start_position = from
	query.target_position = to
	query.path_search_max_polygons = 200000
	var result := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(query, result)
	var path := result.path
	if path.is_empty() or _flat(path[path.size() - 1], to) > 3.0:
		return -1.0
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length


## Faire Lage (22.12.2026): Jeder Weg des Spielers hat beim Gegner ein
## Gegenstück von etwa gleicher Länge. Flagge A liegt auf der Seite des
## Spielers, Flagge C auf der des Gegners, B in der Mitte.
func test_both_sides_have_equally_long_ways_to_the_headquarters() -> void:
	var player := _player_hq().global_position
	var enemy := _enemy_hq().global_position
	var a := _marker("Flag1").global_position
	var b := _marker("Flag2").global_position
	var c := _marker("Flag3").global_position
	var pairs := [
		["Angriff vom Startpunkt", _marker("PlayerSquad1").global_position, enemy, _marker("EnemySquad1").global_position, player],
		["Angriff von der Flagge vor dem Feldquartier", c, enemy, a, player],
		["Angriff von der eigenen Flagge", a, enemy, c, player],
		["Angriff von der Dorfkreuzung", b, enemy, b, player],
	]
	for pair: Array in pairs:
		var own := _walk(pair[1], pair[2])
		var other := _walk(pair[3], pair[4])
		assert_true(own > 0.0 and other > 0.0, "%s: beide Wege vorhanden (%.0f m, %.0f m)" % [pair[0], own, other])
		assert_true(absf(own - other) <= maxf(own, other) * FAIR_PATH_TOLERANCE,
			"%s: Spieler %.0f m, Gegner %.0f m" % [pair[0], own, other])


func test_each_headquarters_has_a_garrison_inside_its_radius() -> void:
	assert_eq(garrison_squads().size(), 2 * FieldHQLayout.SECTIONS, "je Seite sechs Abteilungen der Besatzung")
	for hq: FieldHQ in [_player_hq(), _enemy_hq()]:
		var garrisons := _garrisons_of(hq.faction as Faction.Id)
		assert_eq(garrisons.size(), FieldHQLayout.SECTIONS, "Besatzung für %s" % hq.name)
		var men := 0
		for garrison in garrisons:
			assert_false(garrison.is_player_controlled(), "Besatzung ist nicht steuerbar")
			assert_has(HQDefenseBuilder.SECTION_NAMES, garrison.get_display_name(), "Name der Besatzung")
			assert_true(garrison.get_alive_strength() > 0, "Besatzung lebt")
			men += garrison.get_alive_strength()
			for soldier in garrison.alive_soldiers():
				assert_true(hq.contains(soldier.global_position),
					"%s steht im Radius (%.1f m von der Mitte)" % [soldier.name, _flat(soldier.global_position, hq.global_position)])
				assert_not_null(soldier.get_current_cover(), "%s sitzt auf einem Deckungsplatz" % soldier.name)
		assert_eq(men, 24, "%s: 24 Mann" % hq.name)
	for garrison in _garrisons_of(_setup().player_faction):
		assert_false(player_squads().has(garrison), "eigene Besatzung gehört nicht zu den steuerbaren Trupps")


func test_each_headquarters_is_fortified_with_a_manned_gun() -> void:
	assert_true(_setup().hq_fortified, "Vorbedingung: Feldquartiere werden befestigt")
	for hq: FieldHQ in [_player_hq(), _enemy_hq()]:
		var fortification := _fortification_of(hq)
		assert_not_null(fortification, "%s hat eine Befestigung" % hq.name)
		if fortification == null:
			continue
		assert_true(_setup().get_node(_setup().nav_region_path).is_ancestor_of(fortification), "die Befestigung hängt unter der Wegfindung")
		assert_true(hq._visual is FieldHQVisual, "%s zeigt das befestigte Haus" % hq.name)
		assert_eq((hq._visual as FieldHQVisual).get_flag_faction(), hq.faction, "mit der Fahne der Partei")
		for gun in fortification.get_at_guns():
			assert_eq(gun.get_faction(), hq.faction, "Panzerabwehrkanone der Partei")
			assert_true(gun.is_manned(), "%s: %s ist bedient" % [hq.name, gun.name])
			assert_true(gun.get_visual().get_muzzle_direction().dot(-hq.global_basis.z) > 0.95, "sie schaut zum Feind")
			assert_almost(gun.global_position.y - hq.global_position.y, FieldHQLayout.PLATFORM_HEIGHT, 0.1, "sie steht auf ihrem Stand")
		for post_name: StringName in [&"Roof0Mg", &"Roof1Mg", &"Nest0Mg", &"Nest1Mg", &"Nest2Mg", &"Nest3Mg"]:
			var cover := fortification.get_cover(post_name)
			var holder: Soldier = null
			for garrison in _garrisons_of(hq.faction as Faction.Id):
				for soldier in garrison.alive_soldiers():
					if cover.is_held_by(soldier):
						holder = soldier
			assert_not_null(holder, "%s: %s ist besetzt" % [hq.name, post_name])
			if holder:
				assert_eq(holder.get_weapon().kind, &"mg", "%s: mit einem MG" % post_name)
				assert_true(absf(holder.global_position.y - cover.global_position.y) < 0.4, "%s: der Schütze steht am Platz" % post_name)


func test_paths_lead_around_the_walls_and_through_the_gate() -> void:
	var map := scene.get_viewport().world_3d.navigation_map
	for hq: FieldHQ in [_player_hq(), _enemy_hq()]:
		var inside := hq.to_global(Vector3(-17.0, 0.0, 6.0))
		var outside_front := hq.to_global(Vector3(0.0, 0.0, -26.0))
		var outside_back := hq.to_global(Vector3(0.0, 0.0, 26.0))
		assert_true(_nav_gap(inside) < 0.5, "%s: der Hof ist begehbar" % hq.name)
		assert_true(_nav_gap(hq.to_global(Vector3(-FieldHQLayout.RING.x, 0.0, 10.0))) > 0.25, "%s: auf dem Wall läuft niemand" % hq.name)
		assert_true(_nav_gap(hq.to_global(Vector3(-FieldHQLayout.WIRE.x, 0.0, 0.0))) > 0.25, "%s: durch den Draht läuft niemand" % hq.name)
		for gun in FieldHQLayout.AT_GUN_POSITIONS:
			var stand := hq.to_global(gun + Vector3(0.0, 0.0, 2.2))
			var up := NavigationServer3D.map_get_path(map, outside_back, stand, true)
			assert_true(up.size() >= 2 and up[-1].distance_to(stand) < 1.0, "%s: über die Rampe kommt man auf den Geschützstand" % hq.name)
		var from_back := NavigationServer3D.map_get_path(map, outside_back, inside, true)
		assert_true(from_back.size() >= 2, "%s: Weg von hinten in den Hof" % hq.name)
		if from_back.size() >= 2:
			assert_true(_flat(from_back[from_back.size() - 1], inside) < 0.6, "%s: der Weg endet im Hof" % hq.name)
		var from_front := NavigationServer3D.map_get_path(map, outside_front, inside, true)
		assert_true(from_front.size() >= 2, "%s: Weg von vorn in den Hof" % hq.name)
		if from_front.size() >= 2:
			assert_true(_flat(from_front[from_front.size() - 1], inside) < 0.6, "%s: auch von vorn kommt man hinein" % hq.name)
			var length := 0.0
			for i in range(1, from_front.size()):
				length += from_front[i - 1].distance_to(from_front[i])
			assert_true(length > outside_front.distance_to(inside) * 1.3,
					"%s: von vorn führt der Weg um den Wall herum (%.0f m statt %.0f m Luftlinie)" % [hq.name, length, outside_front.distance_to(inside)])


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


## Einnahme mit echten Soldaten: Fällt die Besatzung und steht ein Trupp des
## Spielers im Hof, ist die Runde gewonnen.
## Muss der letzte Test bleiben: Danach ist die Runde vorbei.
func test_capturing_the_enemy_headquarters_ends_the_match() -> void:
	var rules := _setup().get_node(^"ConquestRules") as ConquestRules
	var hq := _enemy_hq()
	var ended := watch(GameEvents.match_ended)
	hq.capture_time = 4.0  # sonst dauert der Test fast eine Minute
	for squad in SquadRegistry.get_all().duplicate():
		if squad.get_faction() == hq.faction:
			for soldier in squad.alive_soldiers():
				soldier.receive_blast(Vector3.FORWARD, true)
	await wait_frames(5)
	assert_false(rules.is_over(), "alle Gegner gefallen: Die Runde läuft weiter, bis das Feldquartier fällt")
	var manager := _setup().get_node(^"Reinforcements") as ReinforcementManager
	manager.spawn_now(_setup().player_faction, &"rifle", hq.to_global(Vector3(0.0, 0.0, 12.0)), -hq.global_basis.z)
	var deadline := Time.get_ticks_msec() + 30000
	while not rules.is_over() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert_true(hq.is_captured(), "Feldquartier gefallen")
	var paused := get_tree().paused
	get_tree().paused = false
	assert_true(rules.is_over(), "Runde beendet")
	assert_true(paused, "Spiel angehalten")
	assert_eq(ended.count, 1, "match_ended einmal gesendet")
	if ended.count == 1:
		assert_eq(ended.args[0][0], _setup().player_faction, "der Spieler gewinnt")
		assert_eq(ended.args[0][1], ConquestRules.REASON_HQ_CAPTURED, "Grund: Feldquartier eingenommen")
