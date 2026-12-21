extends "res://tests/framework/integration_case.gd"
## Panzer im zusammengeführten Stand (21.12.2026): Panzer (main) treffen auf
## Trupptypen und Verstärkung (gameplay/trupps-verstaerkung). Geprüft wird,
## was erst im Zusammenspiel entsteht: Tarnung der Trupptypen gegenüber der
## Panzerbesatzung, Angriff auf Trupps, die sich nach dem Tod abmelden, und
## Trupptypen, die ein Panzer mit Sprenggranaten bekämpft.
## Spezifikation: PANZER_KAMPF.md, PANZER_FAHREN.md, SquadTypes ("concealment:
## Faktor auf die Entfernung, auf die man selbst entdeckt wird").


func get_timeout_seconds() -> float:
	return 90.0


func _tank(kind: TankBlueprint.Kind, at: Vector3, yaw_degrees: float = 0.0) -> Tank:
	var tank := Tank.create(kind, 0)
	tank.position = at
	tank.rotation.y = deg_to_rad(yaw_degrees)
	sandbox.add_child(tank)
	return tank


func _typed_squad(type_id: StringName, faction: Faction.Id, position: Vector3, facing: Vector3) -> Squad:
	var squad := SquadBuilder.new().named("%s %d" % [type_id, randi()]).of_faction(faction) \
		.facing(facing).of_type(SquadTypes.get_type(type_id)).at(position).build(sandbox)
	squad.execute_fire_mode(true)
	return squad


## Erster Soldat eines Trupps vom Typ [param type_id]; die übrigen fallen weit weg.
func _typed_lone(type_id: StringName, faction: Faction.Id, position: Vector3, facing: Vector3) -> Soldier:
	var squad := _typed_squad(type_id, faction, position, facing)
	var chosen: Soldier = squad._soldiers[0]
	for s in squad._soldiers:
		if s != chosen:
			sandbox.place(s, Vector3(150, 0, 150 + randf() * 10))
			kill(s)
	sandbox.place(chosen, position)
	return chosen


func test_tank_crew_sees_camouflaged_snipers_later() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, 40))
	tank.set_hold_fire(true)
	var sniper := _typed_lone(&"sniper", Faction.Id.SOVIET, Vector3(-8, 0, -20), Vector3.BACK)
	var rifleman := _typed_lone(&"rifle", Faction.Id.SOVIET, Vector3(8, 0, -20), Vector3.BACK)
	await set_stance(sniper, Stance.Id.STAND)
	await set_stance(rifleman, Stance.Id.STAND)
	await wait_seconds(4.0)
	var knowledge := tank.get_observer().get_knowledge()
	assert_true(knowledge.is_current(rifleman, VisionService.now()), "Schütze stehend auf 60 m: entdeckt")
	assert_false(knowledge.is_current(sniper, VisionService.now()),
		"Scharfschütze stehend auf 60 m wirkt wie 100 m (Tarnung %.1f): nicht entdeckt" % SquadTypes.get_type(&"sniper").concealment)


func test_tank_crew_still_spots_a_sniper_up_close() -> void:
	var tank := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, 10))
	tank.set_hold_fire(true)
	var sniper := _typed_lone(&"sniper", Faction.Id.GERMAN, Vector3(0, 0, -5), Vector3.FORWARD)
	await set_stance(sniper, Stance.Id.STAND)
	await wait_seconds(2.0)
	assert_true(tank.get_observer().get_knowledge().is_current(sniper, VisionService.now()), "15 m vor dem Panzer hilft keine Tarnung")


func test_attack_order_on_a_typed_squad_ends_when_it_is_wiped_out() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, 150))
	var squad := _typed_squad(&"mg", Faction.Id.SOVIET, Vector3(0, 0, -150), Vector3.BACK)
	await wait_frames(2)
	tank.order_attack(squad)
	await wait_seconds(1.0)
	assert_eq(tank.get_commander().get_order_kind(), &"attack", "Angriff läuft")
	for s in squad.alive_soldiers():
		kill(s)
	await wait_seconds(1.0)
	assert_not_has(SquadRegistry.get_all(), squad, "Vorbedingung: Trupp abgemeldet")
	assert_eq(tank.get_commander().get_order_kind(), &"idle", "Befehl endet mit dem Trupp")
	assert_null(tank.get_commander().get_focus_selector().get_focus(), "kein befohlenes Ziel mehr")


func test_tank_shells_reinforcement_squads_like_any_infantry() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, 60))
	var squad := _typed_squad(&"assault", Faction.Id.SOVIET, Vector3(0, 0, -30), Vector3.BACK)
	var explosion := watch(GameEvents.explosion)
	for i in 6:
		for s in squad.alive_soldiers():
			tank.get_observer().get_knowledge().report_seen(s, VisionService.now())
		await wait_seconds(0.5)
	var exploded := await wait_until(func() -> bool: return explosion["count"] > 0, 12.0)
	assert_true(exploded, "Sprenggranate auf den Sturmtrupp")
