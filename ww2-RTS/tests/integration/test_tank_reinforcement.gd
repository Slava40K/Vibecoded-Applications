extends "res://tests/framework/integration_case.gd"
## Panzer als Verstärkung (21.12.2026): Katalog [TankTypes], Anfordern und
## Eintreffen über den [ReinforcementManager], Steuerung des Spielers
## ([TankController]), Führung der KI ([EnemyCommander], [TankAI]), Rundenende
## mit Panzern ([ConquestRules]) und Verstärkungsmenü ([ReinforcementPanel]).
## Dazu die verdoppelte Punktzahl zum Sieg (1000).
## Spezifikation: Auftrag des Nutzers vom 21.12.2026, PANZER_VERSTAERKUNG.md.

const GERMAN := Faction.Id.GERMAN
const SOVIET := Faction.Id.SOVIET
## Verstärkungspunkte in der Testwelt (Spieler im Süden, Gegner im Norden).
const PLAYER_SPAWN := Vector3(0, 0, 150)
const ENEMY_SPAWN := Vector3(0, 0, -150)

var _manager: ReinforcementManager
var _units: Node3D
var _extra: Array[Node] = []


func get_timeout_seconds() -> float:
	return 90.0


func after_each() -> void:
	for node in _extra:
		if is_instance_valid(node):
			node.free()
	_extra.clear()
	for node in get_tree().get_nodes_in_group(TankController.GROUP):
		node.free()
	if is_instance_valid(_manager):
		_manager.free()
	_manager = null
	await super.after_each()


## Verstärkungssystem in der Testwelt; der Spieler ist deutsch.
func _reinforcements(player: Faction.Id = GERMAN) -> ReinforcementManager:
	_units = Node3D.new()
	_units.name = "Units"
	sandbox.add_child(_units)
	_manager = ReinforcementManager.new()
	_manager.setup(_units, player)
	_manager.income_rule = FlagIncomeRule.new(0.0, 0.0)  # kein Ertrag (seit 22.12.2026 über die Ertragsregel)
	sandbox.add_child(_manager)
	_manager.set_spawn_points(GERMAN, [[PLAYER_SPAWN, Vector3(0, 0, -1)]])
	_manager.set_spawn_points(SOVIET, [[ENEMY_SPAWN, Vector3(0, 0, 1)]])
	return _manager


## Liefert die Panzer der Testwelt.
func _tanks() -> Array[Tank]:
	var result: Array[Tank] = []
	for node in get_tree().get_nodes_in_group(Tank.GROUP):
		result.append(node as Tank)
	return result


## Lässt alle angeforderten Einheiten sofort eintreffen.
func _deliver_now() -> void:
	_manager._physics_process(_manager.tank_delivery_time + 1.0)
	await wait_frames(3)


# ================================================================ Katalog

func test_catalog_offers_panzer_3_and_4_to_germans_and_t34_to_soviets() -> void:
	var german: Array[StringName] = []
	for type in TankTypes.all_for(GERMAN):
		german.append(type.id)
	var soviet: Array[StringName] = []
	for type in TankTypes.all_for(SOVIET):
		soviet.append(type.id)
	assert_eq(german, [&"panzer3", &"panzer4"] as Array[StringName], "deutsch: Panzer III und IV")
	assert_eq(soviet, [&"t34"] as Array[StringName], "sowjetisch: T-34")


func test_catalog_matches_the_tank_models() -> void:
	for type in TankTypes.all():
		var bp := TankBlueprint.for_kind(type.kind)
		assert_eq(type.id, bp.id, "Kennung gleich Bauplan: %s" % type.id)
		assert_eq(int(type.faction), bp.faction, "Partei aus dem Bauplan: %s" % type.id)
		assert_eq(type.display_name, bp.display_name, "Name aus dem Bauplan: %s" % type.id)
		assert_true(type.cost > SquadTypes.get_type(&"elite").cost, "Panzer kostet mehr als der teuerste Trupp: %s" % type.id)
		assert_true(type.cost <= ReinforcementManager.new().max_points, "Panzer ist bezahlbar: %s" % type.id)
		assert_false(type.description.is_empty(), "Beschreibung für den Tooltip: %s" % type.id)
		assert_true(TankTypes.get_type(type.id) == type, "Flyweight: immer dasselbe Objekt")
	assert_false(TankTypes.has_type(&"rifle"), "Trupps sind keine Panzer")
	assert_false(SquadTypes.has_type(&"panzer4"), "Panzer sind keine Trupps")


func test_cost_of_knows_squads_and_tanks() -> void:
	assert_eq(ReinforcementManager.cost_of(&"rifle"), 100, "Trupp")
	assert_eq(ReinforcementManager.cost_of(&"panzer4"), TankTypes.get_type(&"panzer4").cost, "Panzer")
	assert_eq(ReinforcementManager.cost_of(&"gibtsnicht"), -1, "unbekannt")


# ================================================================ Anfordern

func test_tank_request_needs_points_and_the_own_faction() -> void:
	var manager := _reinforcements()
	assert_eq(manager.check_request(GERMAN, &"panzer4"), ReinforcementManager.NOT_ENOUGH_POINTS, "ohne Punkte")
	manager.add_points(GERMAN, 1000.0)
	manager.add_points(SOVIET, 1000.0)
	assert_eq(manager.check_request(GERMAN, &"panzer4"), ReinforcementManager.OK, "mit Punkten")
	assert_eq(manager.check_request(GERMAN, &"t34"), ReinforcementManager.UNKNOWN_TYPE, "kein T-34 für die Deutschen")
	assert_eq(manager.check_request(SOVIET, &"panzer3"), ReinforcementManager.UNKNOWN_TYPE, "kein Panzer III für die Sowjets")
	assert_eq(manager.check_request(SOVIET, &"t34"), ReinforcementManager.OK, "T-34 für die Sowjets")
	assert_eq(manager.check_request(GERMAN, &"gibtsnicht"), ReinforcementManager.UNKNOWN_TYPE, "unbekannte Kennung")
	var denied := watch(GameEvents.reinforcement_denied)
	assert_false(manager.request(GERMAN, &"t34"), "falsche Partei wird abgelehnt")
	assert_eq(int(denied["count"]), 1, "Ablehnung wird gemeldet")


func test_tank_request_costs_points_and_queues_the_tank() -> void:
	var manager := _reinforcements()
	manager.add_points(GERMAN, 1000.0)
	var requested := watch(GameEvents.reinforcement_requested)
	assert_true(manager.request(GERMAN, &"panzer3"), "angefordert")
	assert_almost(manager.get_points(GERMAN), 1000.0 - TankTypes.get_type(&"panzer3").cost, 0.01, "Kosten abgezogen")
	assert_eq(int(requested["count"]), 1, "Anforderung gemeldet (Funkspruch)")
	assert_eq(requested["args"][0][0], &"panzer3", "mit der Kennung des Panzers")
	var queue := manager.get_queue(GERMAN)
	assert_eq(queue.size(), 1, "einer in der Warteschlange")
	assert_true(queue[0]["is_tank"], "als Panzer markiert")
	assert_true(queue[0]["type"] == TankTypes.get_type(&"panzer3"), "Typ ist der Panzertyp")
	assert_almost(queue[0]["time_left"], manager.tank_delivery_time, 0.01, "Lieferzeit der Panzer")
	assert_eq(manager.pending_tank_count(GERMAN), 1, "ein Panzer unterwegs")
	assert_eq(manager.pending_count(GERMAN), 0, "kein Trupp unterwegs")
	assert_eq(manager.tank_count(GERMAN), 1, "zählt als Panzer")
	assert_eq(manager.squad_count(GERMAN), 0, "zählt nicht als Trupp")


func test_tank_limit_is_separate_from_the_squad_limit() -> void:
	var manager := _reinforcements()
	manager.max_squads = 1
	manager.max_tanks = 2
	manager.add_points(GERMAN, 1000.0)
	assert_true(manager.request(GERMAN, &"rifle"), "ein Trupp")
	assert_eq(manager.check_request(GERMAN, &"assault"), ReinforcementManager.SQUAD_LIMIT, "Trupp-Höchstzahl erreicht")
	assert_eq(manager.check_request(GERMAN, &"panzer3"), ReinforcementManager.OK, "Panzer gehen trotzdem")
	assert_true(manager.request(GERMAN, &"panzer3"), "erster Panzer")
	assert_true(manager.request(GERMAN, &"panzer3"), "zweiter Panzer")
	manager.add_points(GERMAN, 1000.0)
	assert_eq(manager.check_request(GERMAN, &"panzer4"), ReinforcementManager.TANK_LIMIT, "Panzer-Höchstzahl erreicht")


func test_default_limits_and_delivery_time() -> void:
	var manager := ReinforcementManager.new()
	assert_eq(manager.max_tanks, 3, "höchstens 3 Panzer je Seite (Hilfetext)")
	assert_eq(manager.tank_delivery_time, 25.0, "Panzer treffen nach 25 s ein (Hilfetext)")
	manager.free()


# ================================================================ Eintreffen

func test_requested_tank_arrives_after_the_delivery_time() -> void:
	var manager := _reinforcements()
	manager.add_points(GERMAN, 1000.0)
	var arrived := watch(manager.tank_arrived)
	var event := watch(GameEvents.tank_reinforcement_arrived)
	var squad_event := watch(GameEvents.reinforcement_arrived)
	manager.request(GERMAN, &"panzer4")
	manager._physics_process(manager.tank_delivery_time - 1.0)
	await wait_frames(2)
	assert_eq(int(arrived["count"]), 0, "noch nicht da")
	manager._physics_process(1.5)
	await wait_frames(3)
	assert_eq(int(arrived["count"]), 1, "eingetroffen")
	assert_eq(int(event["count"]), 1, "Ereignis für Audio")
	assert_eq(int(squad_event["count"]), 0, "kein Trupp-Ereignis (das erwartet einen Squad)")
	var tank: Tank = arrived["args"][0][0]
	assert_true(is_instance_valid(tank) and tank.is_inside_tree(), "Panzer steht in der Welt")
	assert_eq(tank.get_blueprint().id, &"panzer4", "richtiger Typ")
	assert_eq(tank.get_faction(), GERMAN, "richtige Partei")
	assert_true(tank.is_player_controlled(), "der Spieler führt ihn")
	assert_eq(tank.get_parent(), _units, "unter dem Knoten der Einheiten")
	assert_true(Vector2(tank.global_position.x - PLAYER_SPAWN.x, tank.global_position.z - PLAYER_SPAWN.z).length() < 1.0, "am Verstärkungspunkt")
	assert_almost(tank.global_position.y, 0.0, 0.05, "auf dem Boden")
	var forward := -tank.global_basis.z
	assert_true(forward.dot(Vector3(0, 0, -1)) > 0.99, "schaut zum Feind")
	assert_eq(manager.pending_tank_count(GERMAN), 0, "Warteschlange leer")
	assert_eq(manager.tank_count(GERMAN), 1, "ein fahrbereiter Panzer")


func test_player_tank_gets_the_tank_controller() -> void:
	var manager := _reinforcements()
	manager.add_points(GERMAN, 1000.0)
	manager.request(GERMAN, &"panzer3")
	await _deliver_now()
	var controller := get_tree().get_first_node_in_group(TankController.GROUP) as TankController
	assert_not_null(controller, "Steuerung entsteht mit dem ersten eigenen Panzer")
	var tank := _tanks()[0]
	controller.get_selection().select_only(tank)
	controller.request_move(PLAYER_SPAWN + Vector3(0, 0, -40))
	assert_eq(tank.get_commander().get_order_kind(), &"move", "fährt auf Befehl")


func test_enemy_tank_is_not_player_controlled() -> void:
	var manager := _reinforcements()
	manager.add_points(SOVIET, 1000.0)
	manager.request(SOVIET, &"t34")
	await _deliver_now()
	var tank := _tanks()[0]
	assert_eq(tank.get_faction(), SOVIET, "sowjetisch")
	assert_eq(tank.get_blueprint().id, &"t34", "T-34")
	assert_false(tank.is_player_controlled(), "nicht vom Spieler")
	assert_true(-tank.global_basis.z.dot(Vector3(0, 0, 1)) > 0.99, "schaut nach Süden")
	assert_null(get_tree().get_first_node_in_group(TankController.GROUP), "keine Spielersteuerung für KI-Panzer")


func test_second_tank_does_not_spawn_inside_the_first() -> void:
	var manager := _reinforcements()
	manager.add_points(GERMAN, 1000.0)
	manager.request(GERMAN, &"panzer3")
	await _deliver_now()
	manager.request(GERMAN, &"panzer3")
	await _deliver_now()
	var tanks := _tanks()
	assert_eq(tanks.size(), 2, "zwei Panzer")
	assert_ne(tanks[0].name, tanks[1].name, "eindeutige Namen")
	var gap := Vector2(tanks[0].global_position.x - tanks[1].global_position.x, tanks[0].global_position.z - tanks[1].global_position.z).length()
	assert_true(gap >= ReinforcementManager.TANK_CLEAR_DISTANCE, "weit genug auseinander (%.1f m)" % gap)


func test_squad_does_not_spawn_on_a_tank() -> void:
	var manager := _reinforcements()
	manager.add_points(GERMAN, 1000.0)
	manager.request(GERMAN, &"panzer3")
	await _deliver_now()
	var arrived := watch(GameEvents.reinforcement_arrived)
	manager.request(GERMAN, &"rifle")
	manager._physics_process(manager.delivery_time + 0.5)
	await wait_frames(2)
	assert_eq(int(arrived["count"]), 1, "Trupp eingetroffen")
	var position: Vector3 = arrived["args"][0][1]
	var tank := _tanks()[0]
	var gap := Vector2(position.x - tank.global_position.x, position.z - tank.global_position.z).length()
	assert_true(gap >= ReinforcementManager.TANK_CLEAR_DISTANCE, "Trupp steht nicht im Panzer (%.1f m)" % gap)


func test_destroyed_tank_frees_its_slot() -> void:
	var manager := _reinforcements()
	manager.max_tanks = 1
	manager.add_points(GERMAN, 1000.0)
	manager.request(GERMAN, &"panzer3")
	await _deliver_now()
	assert_eq(manager.check_request(GERMAN, &"panzer3"), ReinforcementManager.TANK_LIMIT, "Höchstzahl erreicht")
	_tanks()[0].destroy()
	await wait_frames(2)
	assert_eq(manager.tank_count(GERMAN), 0, "Wrack zählt nicht")
	assert_eq(manager.check_request(GERMAN, &"panzer3"), ReinforcementManager.OK, "neuer Panzer möglich")


# ================================================================ Rundenende

func test_side_with_a_tank_but_no_soldiers_is_not_beaten() -> void:
	var manager := _reinforcements()
	var rules := ConquestRules.new()
	rules.reinforcements = manager
	sandbox.add_child(rules)
	_extra.append(rules)
	var enemy := sandbox.spawn_squad("Gegner", SOVIET, Vector3(0, 0, -60), Vector3(0, 0, 1), 2)
	manager.add_points(GERMAN, 1000.0)
	manager.request(GERMAN, &"panzer3")
	await _deliver_now()
	manager.add_points(GERMAN, -1000.0)
	var squad := sandbox.spawn_squad("Eigene", GERMAN, Vector3(40, 0, 60), Vector3(0, 0, -1), 2)
	await wait_frames(3)
	for soldier in squad.alive_soldiers():
		kill(soldier)
	await wait_frames(5)
	assert_false(rules.is_over(), "ein fahrbereiter Panzer hält die Seite im Spiel")
	_tanks()[0].destroy()
	await wait_frames(5)
	assert_true(rules.is_over(), "ohne Soldaten, Panzer und Punkte verloren")
	assert_eq(rules.get_winner(), int(SOVIET), "der Gegner gewinnt")
	assert_true(is_instance_valid(enemy), "Gegner lebt noch")


func test_pending_tank_lets_a_side_recover() -> void:
	var manager := _reinforcements()
	manager.add_points(SOVIET, TankTypes.get_type(&"t34").cost)
	manager.request(SOVIET, &"t34")
	assert_true(manager.get_points(SOVIET) < SquadTypes.cheapest_cost(), "kein Trupp mehr bezahlbar")
	assert_true(manager.can_recover(SOVIET), "Panzer unterwegs")


## Spezifikation geändert am 22.12.2026 (konzepte/field_hq.md, Entscheidung des
## Nutzers): Siegpunkte gibt es nicht mehr, also auch kein Ziel von 1000.
func test_victory_points_are_gone() -> void:
	var rules := ConquestRules.new()
	assert_false(&"score_to_win" in rules, "ConquestRules kennt kein Punkteziel mehr")
	rules.free()
	var setup := GameSetup.new()
	assert_false(&"score_to_win" in setup, "GameSetup kennt kein Punkteziel mehr")
	setup.free()
	assert_false(HelpPanel.HELP_TEXT.contains("Siegpunkt"), "Hilfetext nennt keine Siegpunkte mehr")


# ================================================================ Gegner-KI

func test_enemy_commander_takes_over_arriving_enemy_tanks_only() -> void:
	var manager := _reinforcements()
	var commander := EnemyCommander.new()
	sandbox.add_child(commander)
	_extra.append(commander)
	commander.set_reinforcements(manager, SOVIET)
	manager.add_points(SOVIET, 1000.0)
	manager.add_points(GERMAN, 1000.0)
	manager.request(SOVIET, &"t34")
	manager.request(GERMAN, &"panzer4")
	await _deliver_now()
	assert_eq(commander.get_tank_ais().size(), 1, "nur der eigene Panzer")
	assert_eq(commander.get_tank_ais()[0].get_tank().get_faction(), SOVIET, "der T-34")


func test_enemy_tank_drives_towards_the_flag_and_stops_short() -> void:
	var manager := _reinforcements()
	var flag := CapturePoint.new()
	sandbox.add_child(flag)
	_extra.append(flag)
	flag.global_position = Vector3(0, 0, -60)
	var commander := EnemyCommander.new()
	commander.start_delay = 0.0
	sandbox.add_child(commander)
	_extra.append(commander)
	commander.set_objectives([flag] as Array[CapturePoint])
	commander.set_default_rally(ENEMY_SPAWN)
	commander.set_reinforcements(manager, SOVIET)
	manager.add_points(SOVIET, 1000.0)
	manager.request(SOVIET, &"t34")
	await _deliver_now()
	commander.start()
	var ai := commander.get_tank_ais()[0]
	var tank := ai.get_tank()
	ai.decide()
	assert_eq(ai.get_objective(), flag, "Ziel ist die Flagge")
	assert_eq(tank.get_commander().get_order_kind(), &"move", "fährt los")
	var reached := await wait_until(func() -> bool:
		return tank.get_commander().get_order_kind() == &"idle", 60.0)
	assert_true(reached, "kommt an")
	var gap := Vector2(tank.global_position.x - flag.global_position.x, tank.global_position.z - flag.global_position.z).length()
	assert_between(gap, TankAI.STANDOFF - 3.0, TankAI.STANDOFF + 3.0, "hält vor der Flagge (%.1f m)" % gap)
	ai.decide()
	assert_eq(tank.get_commander().get_order_kind(), &"idle", "bleibt stehen, solange die Flagge dieselbe ist")


func test_purchase_plan_buys_tanks_of_the_own_faction() -> void:
	assert_true(EnemyCommander.PURCHASE_PLAN.has(EnemyCommander.TANK_ENTRY), "der Plan enthält Panzer")
	var manager := _reinforcements()
	var commander := EnemyCommander.new()
	sandbox.add_child(commander)
	_extra.append(commander)
	commander.set_reinforcements(manager, SOVIET)
	manager.add_points(SOVIET, 1000.0)
	var requested := watch(GameEvents.reinforcement_requested)
	var first_tank := EnemyCommander.PURCHASE_PLAN.find(EnemyCommander.TANK_ENTRY)
	for i in first_tank + 1:
		manager.add_points(SOVIET, 1000.0)
		commander._purchase()
	var ids: Array = []
	for args: Array in requested["args"]:
		ids.append(args[0])
	assert_has(ids, &"t34", "die sowjetische KI kauft den T-34")
	assert_eq(manager.pending_tank_count(SOVIET), 1, "ein Panzer unterwegs")


func test_purchase_plan_skips_tanks_at_the_limit() -> void:
	var manager := _reinforcements()
	manager.max_tanks = 0
	var commander := EnemyCommander.new()
	sandbox.add_child(commander)
	_extra.append(commander)
	commander.set_reinforcements(manager, SOVIET)
	commander._plan_index = EnemyCommander.PURCHASE_PLAN.find(EnemyCommander.TANK_ENTRY)
	manager.add_points(SOVIET, 1000.0)
	commander._purchase()
	assert_eq(manager.pending_tank_count(SOVIET), 0, "kein Panzer über der Höchstzahl")
	commander._purchase()
	assert_eq(manager.pending_count(SOVIET), 1, "der Plan geht mit dem nächsten Trupp weiter")


# ================================================================ Verstärkungsmenü

func test_panel_offers_the_own_tanks_with_costs() -> void:
	var manager := _reinforcements()
	var panel := ReinforcementPanel.new(manager, GERMAN)
	sandbox.add_child(panel)
	_extra.append(panel)
	await wait_frames(1)
	assert_true(panel._buttons.has(&"panzer3") and panel._buttons.has(&"panzer4"), "Knöpfe für Panzer III und IV")
	assert_false(panel._buttons.has(&"t34"), "kein T-34 für die Deutschen")
	var button: Button = panel._buttons[&"panzer4"]
	assert_true(button.text.contains(str(TankTypes.get_type(&"panzer4").cost)), "Kosten auf dem Knopf")
	assert_true(button.disabled, "ohne Punkte gesperrt")
	assert_true(button.tooltip_text.contains("Zu wenig Punkte"), "Tooltip nennt den Grund")
	assert_true(button.tooltip_text.contains("7,5-cm"), "Tooltip nennt die Kanone")
	assert_true(panel._tank_count_label.text.contains("Panzer: 0 / 3"), "Zahl der Panzer")
	manager.add_points(GERMAN, 1000.0)
	panel._refresh()
	assert_false(button.disabled, "mit Punkten frei")
	button.pressed.emit()
	assert_eq(manager.pending_tank_count(GERMAN), 1, "Knopf fordert an")
	panel._refresh()
	assert_true(panel._tank_count_label.text.contains("Panzer: 1 / 3"), "Zahl steigt")
	assert_true(panel._queue_label.text.contains("Panzer IV trifft in"), "Warteschlange nennt den Panzer")


func test_soviet_panel_offers_the_t34() -> void:
	var manager := _reinforcements(SOVIET)
	var panel := ReinforcementPanel.new(manager, SOVIET)
	sandbox.add_child(panel)
	_extra.append(panel)
	await wait_frames(1)
	assert_true(panel._buttons.has(&"t34"), "T-34")
	assert_false(panel._buttons.has(&"panzer4"), "kein Panzer IV")
