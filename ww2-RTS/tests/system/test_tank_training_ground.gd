extends "res://tests/framework/test_case.gd"
## Systemtest: der Übungsplatz der Panzer läuft ohne Fehler, die Panzer des
## Spielers lassen sich auswählen, fahren und greifen auf Befehl an.
## Spezifikation: PANZER_FAHREN.md.

const GROUND: String = "res://scenes/vehicles/tank_training_ground.tscn"

var _ground: TankTrainingGround


func get_timeout_seconds() -> float:
	return 240.0


func before_each() -> void:
	assert_eq(SquadRegistry.get_all().size(), 0, "Vorbedingung: keine Trupps aus anderen Tests übrig")
	var packed := load(GROUND) as PackedScene
	assert_not_null(packed, "Übungsplatz lädt")
	_ground = packed.instantiate() as TankTrainingGround
	add_child(_ground)
	await wait_frames(3)


func after_each() -> void:
	if is_instance_valid(_ground):
		_ground.free()
	for shell in get_tree().get_nodes_in_group(&"tank_shells"):
		shell.free()
	await get_tree().physics_frame


func test_ground_sets_up_both_sides_and_the_controls() -> void:
	assert_not_null(_ground, "Wurzel ist der TankTrainingGround")
	var own := _ground.get_player_tanks()
	assert_eq(own.size(), 2, "zwei Panzer des Spielers")
	assert_eq(_ground.get_tanks().size(), TankTrainingGround.TANKS.size(), "alle Panzer stehen")
	for tank in _ground.get_tanks():
		assert_eq(tank.is_player_controlled(), tank.get_faction() == TankTrainingGround.PLAYER_FACTION, "der Spieler führt genau die eigene Partei")
		assert_almost(tank.global_position.y, _ground.height_at(tank.global_position.x, tank.global_position.z), 0.3, "%s steht auf dem Boden" % tank.name)
		if tank.is_player_controlled():
			continue
		for mine in own:
			assert_true(mine.global_position.distance_to(tank.global_position) > TankGuns.RANGE, "die T-34 stehen außerhalb der Reichweite")
	assert_eq(get_tree().get_nodes_in_group(TankController.GROUP).size(), 1, "genau eine Panzersteuerung")
	assert_not_null(_ground.get_node_or_null(^"PlayerController"), "Steuerung der Trupps")
	assert_not_null(_ground.get_node_or_null(^"FogOfWar") as TankFogOfWar, "Nebel des Krieges, der die Sicht der Panzer kennt")
	assert_true(await _wait_for_squads(), "Trupps stehen, sobald das Wegenetz bereit ist")
	assert_eq(SquadRegistry.get_player_squads().size(), 1, "ein Trupp des Spielers")
	await wait_seconds(0.5)
	var hud := _ground.get_node(^"HUD/Status") as Label
	assert_true(hud.text.contains("Rechtsklick") and hud.text.contains("Panzer IV") and hud.text.contains("Panzer III"), "die Anzeige erklärt die Steuerung und nennt die eigenen Panzer")
	assert_false(hud.text.contains("Wegenetz wird berechnet"), "der Hinweis auf das Wegenetz ist weg")


func test_ordered_tank_drives_straight_through_the_fence() -> void:
	assert_true(await _wait_for_squads(), "Wegenetz bereit")
	var controller := get_tree().get_first_node_in_group(TankController.GROUP) as TankController
	var tank := _ground.get_player_tanks()[0]
	var other := _ground.get_player_tanks()[1]
	_silence_the_enemy()
	var fallen := watch(GameEvents.tree_or_fence_fallen)
	var start := tank.global_position
	var target := Vector3(-95.0, 0.0, start.z)   # hinter der Zaunreihe bei x = −120
	controller.get_selection().select_only(tank)
	controller.request_move(target)
	assert_eq(tank.get_commander().get_order_kind(), &"move", "der ausgewählte Panzer fährt")
	assert_eq(other.get_commander().get_order_kind(), &"idle", "der andere bleibt stehen")
	var widest := 0.0
	for i in 60 * 60:
		await get_tree().physics_frame
		widest = maxf(widest, absf(tank.global_position.z - start.z))
		if tank.get_commander().get_order_kind() == &"idle":
			break
	assert_true(Vector2(tank.global_position.x - target.x, tank.global_position.z - target.z).length() < 1.5, "kommt am Ziel an (%s)" % tank.global_position)
	assert_true(widest < 4.0, "fährt gerade durch den Zaun statt außen herum (seitliche Abweichung %.1f m)" % widest)
	assert_true(int(fallen["count"]) >= 1, "und walzt ihn dabei nieder")
	assert_almost(tank.global_position.y, _ground.height_at(tank.global_position.x, tank.global_position.z), 0.3, "folgt dem Gelände")


func test_attack_order_brings_the_tank_into_range() -> void:
	assert_true(await _wait_for_squads(), "Wegenetz bereit")
	var controller := get_tree().get_first_node_in_group(TankController.GROUP) as TankController
	var tank := _ground.get_player_tanks()[1]
	var enemy := _ground.get_tanks()[2]
	_silence_the_enemy()
	controller.get_selection().select_only(tank)
	controller.request_attack_tank(enemy)
	assert_eq(tank.get_commander().get_order_kind(), &"attack", "Angriffsbefehl läuft")
	var shots := watch(tank.get_main_gun().fired)
	var engaged := func() -> bool:
		return tank.get_main_gun().get_target() == enemy and int(shots["count"]) >= 1
	assert_true(await wait_until(engaged, 90.0), "fährt heran und beschießt den befohlenen Panzer")
	assert_true(tank.global_position.distance_to(enemy.global_position) <= TankGuns.RANGE, "aus Kampfentfernung")


## Wartet, bis die Trupps des Übungsplatzes stehen (Wegenetz fertig).
func _wait_for_squads() -> bool:
	return await wait_until(func() -> bool: return _ground.get_squads().size() == TankTrainingGround.SQUADS.size(), 120.0)


## Lässt Panzer und Trupps des Gegners das Feuer halten, damit die Fahrt der
## eigenen Panzer nicht vom Gefecht abhängt.
func _silence_the_enemy() -> void:
	for tank in _ground.get_tanks():
		if not tank.is_player_controlled():
			tank.set_hold_fire(true)
	for squad in _ground.get_squads():
		if squad.get_faction() != TankTrainingGround.PLAYER_FACTION:
			squad.execute_fire_mode(true)
