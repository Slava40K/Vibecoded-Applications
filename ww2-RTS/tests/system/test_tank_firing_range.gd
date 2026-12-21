extends "res://tests/framework/test_case.gd"
## Systemtest: der Schießstand der Panzer läuft ohne Fehler, die Panzer geben
## nach der Freigabe das Feuer mit Kanone und MG ab.
## Spezifikation: PANZER_KAMPF.md.

const RANGE: String = "res://scenes/vehicles/tank_firing_range.tscn"

var _range: TankFiringRange


func get_timeout_seconds() -> float:
	return 120.0


func before_each() -> void:
	assert_eq(SquadRegistry.get_all().size(), 0, "Vorbedingung: keine Trupps aus anderen Tests übrig")
	var packed := load(RANGE) as PackedScene
	assert_not_null(packed, "Schießstand lädt")
	_range = packed.instantiate() as TankFiringRange
	add_child(_range)
	await wait_frames(3)


func after_each() -> void:
	if is_instance_valid(_range):
		_range.free()
	for shell in get_tree().get_nodes_in_group(&"tank_shells"):
		shell.free()
	await get_tree().physics_frame


func test_range_sets_up_tanks_and_squads() -> void:
	assert_not_null(_range, "Wurzel ist der TankFiringRange")
	var tanks := _range.get_tanks()
	assert_eq(tanks.size(), TankFiringRange.TANKS.size(), "alle Panzer stehen")
	var factions := {Faction.Id.GERMAN: 0, Faction.Id.SOVIET: 0}
	for tank in tanks:
		factions[tank.get_faction()] += 1
		assert_true(tank.is_holding_fire(), "bis zur Freigabe hält jeder Panzer das Feuer")
		assert_true(tank.global_position.length() > 100.0, "Panzer stehen an den Enden der Schussbahn")
	assert_eq(factions[Faction.Id.GERMAN], 2, "zwei deutsche Panzer")
	assert_eq(factions[Faction.Id.SOVIET], 2, "zwei T-34")
	assert_true(await wait_until(func() -> bool: return _range.get_squads().size() == TankFiringRange.SQUADS.size(), 5.0),
		"Trupps stehen, sobald das Wegenetz bereit ist")
	var duels := 0
	for tank in tanks:
		var in_reach := 0
		for other in tanks:
			if other.get_faction() != tank.get_faction() and tank.global_position.distance_to(other.global_position) <= TankGuns.RANGE:
				in_reach += 1
				duels += 1
		for squad in _range.get_squads():
			if squad.get_faction() != tank.get_faction() and tank.global_position.distance_to(squad.get_center()) <= TankGuns.RANGE:
				in_reach += 1
		assert_true(in_reach >= 1, "%s hat einen Gegner innerhalb von %d m" % [tank.name, int(TankGuns.RANGE)])
	assert_eq(duels, 2, "genau ein Panzerpaar steht sich in Reichweite gegenüber")
	assert_not_null(_range.get_node_or_null(^"Hud/Status"), "Anzeige")


func test_tanks_hold_fire_until_released_then_fight() -> void:
	var shots := watch(GameEvents.shot_fired)
	var explosions := watch(GameEvents.explosion)
	var fired := _count_station_shots()
	await wait_seconds(maxf(_range.open_fire_delay - 0.5, 0.0))
	assert_eq(int(fired["count"]), 0, "vor der Freigabe schießt kein Panzer")
	assert_true(await wait_until(func() -> bool: return not _range.is_holding_fire(), 3.0), "Feuer wird freigegeben")
	await wait_seconds(20.0)
	var cannons := 0
	for id: StringName in TankGuns.get_ids():
		cannons += _count(shots, 0, id)
	assert_true(cannons >= 4, "die Kanonen feuern (%d Schüsse)" % cannons)
	assert_true(int(explosions["count"]) >= 2, "Sprenggranaten schlagen ein (%d Explosionen)" % int(explosions["count"]))
	assert_true(int(fired["count"]) > cannons, "auch die MGs der Panzer feuern (%d Schüsse aller Waffen)" % int(fired["count"]))
	var hud := _range.get_node(^"Hud/Status") as Label
	assert_true(hud.text.contains("Panzer IV") and hud.text.contains("T-34"), "die Anzeige nennt die Panzer")


func test_hold_fire_silences_the_tanks() -> void:
	await wait_until(func() -> bool: return not _range.is_holding_fire(), 6.0)
	_range.set_hold_fire(true)
	for tank in _range.get_tanks():
		assert_true(tank.is_holding_fire(), "Feuerverbot kommt bei jedem Panzer an")
	var fired := _count_station_shots()
	await wait_seconds(8.0)
	assert_eq(int(fired["count"]), 0, "unter Feuerverbot fällt kein Schuss")


## Zählt ab jetzt die Schüsse aller Waffen aller Panzer; das Ergebnis steht
## unter [code]count[/code].
func _count_station_shots() -> Dictionary:
	var record := {"count": 0}
	for tank in _range.get_tanks():
		for station in tank.get_stations():
			station.fired.connect(func() -> void: record["count"] += 1)
	return record


## Zählt in der Aufzeichnung [param record] eines Signals die Einträge, deren
## Argument [param index] gleich [param value] ist.
func _count(record: Dictionary, index: int, value: Variant) -> int:
	var count := 0
	for args: Array in record["args"]:
		if args[index] == value:
			count += 1
	return count
