extends "res://tests/framework/map_case.gd"
## Panzer als Verstärkung auf der echten Karte (21.12.2026): GameSetup legt
## Verstärkung, Regeln mit 1000 Siegpunkten, Verstärkungsmenü mit Panzern und
## den Nebel des Krieges mit Panzersicht an. Angeforderte Panzer beider
## Seiten treffen an den Verstärkungsmarkern auf dem Gelände ein; der Panzer
## des Spielers lässt sich befehligen, der der KI fährt zur Flagge.
## Spezifikation: Auftrag des Nutzers vom 21.12.2026, PANZER_VERSTAERKUNG.md.


func _setup() -> GameSetup:
	return scene.get_node(^"GameSetup") as GameSetup


func _manager() -> ReinforcementManager:
	return _setup().get_node_or_null(^"Reinforcements") as ReinforcementManager


func _commander() -> EnemyCommander:
	return _setup().get_node_or_null(^"EnemyCommander") as EnemyCommander


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Liefert den nächsten Verstärkungsmarker von [param prefix] zu [param point].
func _nearest_marker(prefix: String, point: Vector3) -> float:
	var best := INF
	for i in range(1, 10):
		var marker := scene.get_node_or_null(NodePath("SpawnPoints/%s%d" % [prefix, i])) as Node3D
		if marker:
			best = minf(best, _flat(marker.global_position, point))
	return best


func test_setup_wires_score_panel_and_fog() -> void:
	var rules := _setup().get_node_or_null(^"ConquestRules") as ConquestRules
	assert_not_null(rules, "Spielregeln angelegt")
	if rules:
		# Seit 22.12.2026 keine Siegpunkte mehr: Die Runde entscheidet das Feldquartier.
		assert_true(rules.has_headquarters(), "Spielregeln kennen die Feldquartiere")
	var panel := scene.get_node_or_null(^"HUD/ReinforcementPanel") as ReinforcementPanel
	assert_not_null(panel, "Verstärkungsmenü angelegt")
	if panel:
		for type in TankTypes.all_for(_setup().player_faction):
			assert_true(panel._buttons.has(type.id), "Knopf für %s" % type.display_name)
	var fog_found := false
	for child in _setup().get_children():
		if child is TankFogOfWar:
			fog_found = true
	assert_true(fog_found, "Nebel des Krieges zeigt auch, was eigene Panzer sehen")


func test_player_tank_arrives_on_the_ground_and_drives() -> void:
	var manager := _manager()
	var faction := _setup().player_faction
	var type := TankTypes.all_for(faction)[TankTypes.all_for(faction).size() - 1]
	manager.add_points(faction, type.cost)
	var arrived := watch(manager.tank_arrived)
	assert_true(manager.request(faction, type.id), "angefordert")
	manager._physics_process(manager.tank_delivery_time + 0.1)
	await wait_frames(5)
	assert_eq(int(arrived["count"]), 1, "eingetroffen")
	if int(arrived["count"]) == 0:
		return
	var tank: Tank = arrived["args"][0][0]
	assert_true(_nearest_marker(GameSetup.PLAYER_REINFORCEMENT, tank.global_position) < ReinforcementManager.CROWD_OFFSET * ReinforcementManager.MAX_CROWD_ROWS,
		"am eigenen Verstärkungspunkt")
	var terrain := scene.get_node_or_null(^"Navigation/Ground") as Terrain
	if terrain:
		assert_almost(tank.global_position.y, terrain.height_at(tank.global_position.x, tank.global_position.z), 0.3, "auf dem Gelände")
	var controller := get_tree().get_first_node_in_group(TankController.GROUP) as TankController
	assert_not_null(controller, "Steuerung für Panzer angelegt")
	if controller == null:
		return
	controller.get_selection().select_only(tank)
	var start := tank.global_position
	controller.request_move(start + Vector3(0, 0, -40))
	await wait_seconds(4.0)
	assert_true(_flat(tank.global_position, start) > 5.0, "fährt auf dem Gelände los (%.1f m)" % _flat(tank.global_position, start))
	tank.order_stop()


func test_enemy_tank_arrives_and_heads_for_a_flag() -> void:
	var manager := _manager()
	var commander := _commander()
	assert_not_null(commander, "Gegner-KI angelegt")
	if commander == null:
		return
	var enemy := Faction.opponent_of(_setup().player_faction)
	var type := TankTypes.all_for(enemy)[0]
	manager.add_points(enemy, type.cost)
	assert_true(manager.request(enemy, type.id), "die KI-Seite fordert einen Panzer an")
	manager._physics_process(manager.tank_delivery_time + 0.1)
	await wait_frames(5)
	assert_eq(commander.get_tank_ais().size(), 1, "die KI übernimmt den Panzer")
	if commander.get_tank_ais().is_empty():
		return
	var ai := commander.get_tank_ais()[0]
	var tank := ai.get_tank()
	assert_true(_nearest_marker(GameSetup.ENEMY_REINFORCEMENT, tank.global_position) < ReinforcementManager.CROWD_OFFSET * ReinforcementManager.MAX_CROWD_ROWS,
		"am Verstärkungspunkt der KI")
	ai.decide()
	assert_not_null(ai.get_objective(), "hat eine Flagge als Ziel")
	assert_eq(tank.get_commander().get_order_kind(), &"move", "fährt los")
	var start := tank.global_position
	await wait_seconds(5.0)
	assert_true(_flat(tank.global_position, start) > 5.0, "kommt voran (%.1f m)" % _flat(tank.global_position, start))
