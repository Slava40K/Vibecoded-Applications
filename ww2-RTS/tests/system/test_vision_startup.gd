extends "res://tests/framework/map_case.gd"
## Block A: Sichtsystem auf der echten Karte.
## Beim Start liegen rund 255 m zwischen den Parteien: niemand sieht den anderen.

## Zählt die Meldungen „Gegner entdeckt" seit Spielstart.
var _spotted: Dictionary


func before_all() -> void:
	await super.before_all()
	_spotted = watch(GameEvents.enemy_spotted)


func _all_alive(squads: Array[Squad]) -> Array[Soldier]:
	var result: Array[Soldier] = []
	for squad in squads:
		result.append_array(squad.alive_soldiers())
	return result


func test_start_distance_is_beyond_sight() -> void:
	# Runde 5: große Karte, Spieler bei z = +430, Gegner im Graben bei z = −160 (rund 590 m).
	# Vorgabe: Beim Start sieht niemand niemanden; der Abstand muss über der Sichtweite liegen.
	var d: float = player_squads()[0].get_center().distance_to(enemy_squads()[0].get_center())
	assert_true(d > VisionConfig.MAX_SIGHT_RANGE * 1.5, "Startabstand %.0f m deutlich über der Sichtweite %.0f m" % [d, VisionConfig.MAX_SIGHT_RANGE])
	# Runde 6: Die Gegner starten mit KI an EnemySquad1/2 (nicht mehr im Graben); kein fester Abstand mehr.


func test_nobody_sees_anybody_at_start() -> void:
	await wait_seconds(3.0)
	for squad in player_squads() + enemy_squads():
		assert_eq(squad.get_knowledge().current_contacts(VisionService.now()).size(), 0,
				"%s hat beim Start keine Kontakte" % squad.name)
	assert_eq(_spotted.count, 0, "kein enemy_spotted beim Start")


func test_enemies_are_hidden_at_start() -> void:
	await wait_seconds(1.0)
	for soldier in _all_alive(enemy_squads()):
		assert_false(soldier.visible, "Gegner ist beim Start ausgeblendet")
	for soldier in _all_alive(player_squads()):
		assert_true(soldier.visible, "eigene Soldaten sind sichtbar")


func test_no_hostile_icons_at_start() -> void:
	# Steht bewusst vor dem Picker-Test: Der meldet einen Feind, den die Trupps
	# danach weiterverfolgen (Verfolgen bis zum 1,5-Fachen der Reichweite).
	await wait_seconds(0.5)
	var layer := player_controller()._selection_box.get_parent().get_node("SquadIcons") as SquadIconLayer
	for squad in enemy_squads():
		assert_false((layer._icons[squad] as SquadIcon).visible, "ungesehener Feind: keine Raute")


func test_hidden_enemy_cannot_be_picked() -> void:
	await wait_seconds(1.0)
	var enemy: Soldier = enemy_squads()[0].alive_soldiers()[0]
	var cam := camera()
	(cam.get_parent().get_parent() as Node3D).global_position = enemy.global_position
	await wait_frames(5)
	var picker := UnitPicker.new(get_viewport())
	var screen := cam.unproject_position(enemy.global_position + Vector3.UP)
	assert_null(picker.enemy_squad_at(screen), "ungesehener Gegner ist nicht anklickbar")
	for own in player_squads():
		own.get_knowledge().report_seen(enemy, VisionService.now())
	assert_eq(picker.enemy_squad_at(screen), enemy.get_squad(), "gesehener Gegner ist anklickbar")
