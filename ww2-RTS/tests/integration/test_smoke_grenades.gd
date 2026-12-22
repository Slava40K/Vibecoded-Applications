extends "res://tests/framework/integration_case.gd"
## Integrationstests für Rauchgranaten: Wurf auf Befehl, Rauchwolke, gesperrte
## Sicht für Soldaten, Trefferlosigkeit und Bedienung (Knopf, Taste, Befehl).


## Granaten und Wolken hängen an der Hauptszene, nicht an der Sandbox, und
## würden sonst in den nächsten Test hineinrauchen.
func after_each() -> void:
	for node in get_tree().get_nodes_in_group(&"grenades") + _clouds():
		node.free()
	await super.after_each()


func _medic_squad(position: Vector3) -> Squad:
	return SquadBuilder.new().named("San").of_faction(Faction.Id.GERMAN).player_controlled(true).facing(Vector3.FORWARD) \
		.of_type(SquadTypes.get_type(&"medic")).at(position).build(sandbox)


func _cloud(point: Vector3) -> SmokeCloud:
	return SmokeCloud.spawn(sandbox, point, Grenades.smoke_for_faction(Faction.Id.GERMAN))


func _clouds() -> Array[Node]:
	return get_tree().root.find_children("*", "SmokeCloud", true, false)


func test_smoke_data_is_harmless() -> void:
	for faction: Faction.Id in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		var data := Grenades.smoke_for_faction(faction)
		assert_true(data.is_smoke, "Rauch")
		assert_eq([data.kill_radius, data.wound_radius], [0.0, 0.0], "keine Splitter")
		assert_true(ResourceLoader.exists(data.visual_scene), "Optik vorhanden")
		assert_false(Grenades.for_faction(faction).is_smoke, "Handgranate ist kein Rauch")


func test_ordered_smoke_lands_and_hurts_nobody() -> void:
	var squad := _medic_squad(Vector3(0, 0, 10))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -10))
	var explosions := watch(GameEvents.explosion)
	var warnings := watch(GameEvents.grenade_warning)
	var thrown := watch(GameEvents.grenade_thrown)
	squad.execute_fire_mode(true)
	await wait_frames(5)
	SmokeGrenadeCommand.new(Vector3(0, 0, -10)).execute(squad.as_order_receiver())
	await wait_seconds(5.0)
	var total := 0
	for s in squad.alive_soldiers():
		total += s.get_grenadier().get_smoke_count()
	assert_eq(total, 7, "genau eine verbraucht")
	assert_eq(_clouds().size(), 1, "eine Wolke")
	assert_true((_clouds()[0] as Node3D).global_position.distance_to(Vector3(0, 0, -10)) < 5.0, "am Ziel")
	assert_eq([explosions["count"], warnings["count"], thrown["count"]], [0, 0, 0], "keine Explosion, kein Alarm, kein Ruf „Handgranate!“")
	assert_true(enemy.is_alive() and not enemy.is_wounded(), "niemand verletzt")


func test_no_smoke_left_or_too_close() -> void:
	var rifleman := lone_soldier(Faction.Id.GERMAN, Vector3.ZERO)
	assert_false(rifleman.order_grenade(Vector3(0, 0, -20), true), "Schützen haben keinen Rauch")
	var squad := _medic_squad(Vector3(0, 0, 40))
	assert_false(squad.execute_grenade(Vector3(0, 0, 20)), "Sanitäter haben keine Handgranaten")
	var s := squad.alive_soldiers()[0]
	assert_false(s.order_grenade(s.global_position + Vector3(0, 0, -1), true), "vor die eigenen Füße: abgelehnt")
	for soldier in squad.alive_soldiers():
		soldier.get_grenadier()._smoke_count = 0
	assert_false(squad.has_smoke(), "verbraucht")
	assert_false(squad.execute_grenade(Vector3(0, 0, 20), true), "niemand wirft")


func test_single_soldier_order_detaches_and_throws() -> void:
	var squad := _medic_squad(Vector3(0, 0, 10))
	var s := squad.alive_soldiers()[1]
	await wait_frames(5)
	SoldierOrderAdapter.new(s).receive_smoke(Vector3(0, 0, -10))
	assert_true(s.is_detached(), "Einzelbefehl")
	await wait_seconds(1.5)
	assert_eq(s.get_grenadier().get_smoke_count(), 1, "er selbst hat geworfen")


func test_smoke_depth_geometry() -> void:
	var cloud := _cloud(Vector3.ZERO)
	var radius := cloud._data.smoke_radius
	assert_eq(cloud.depth_between(Vector3(-20, 1, 0), Vector3(20, 1, 0)), 0.0, "am Anfang noch kein Rauch")
	await wait_seconds(SmokeCloud.GROW_TIME + 0.2)
	assert_almost(cloud.depth_between(Vector3(-20, 0, 0), Vector3(20, 0, 0)), radius * 2.0, 0.05, "ganz hindurch")
	assert_almost(cloud.depth_between(Vector3.ZERO, Vector3(20, 0, 0)), radius, 0.05, "von innen nach außen")
	assert_almost(cloud.depth_between(Vector3(-1, 0, 0), Vector3(1, 0, 0)), 2.0, 0.05, "zwei Nachbarn im Rauch")
	assert_eq(cloud.depth_between(Vector3(-20, 0, 0), Vector3(-10, 0, 0)), 0.0, "Strecke endet vorher")
	assert_eq(cloud.depth_between(Vector3(-20, 0, 10), Vector3(20, 0, 10)), 0.0, "daneben")
	assert_eq(cloud.depth_between(Vector3(-20, 8, 0), Vector3(20, 8, 0)), 0.0, "darüber")
	assert_true(SmokeCloud.blocks(Vector3(-20, 1, 0), Vector3(20, 1, 0)), "sperrt")
	assert_false(SmokeCloud.blocks(Vector3(-1, 1, 0), Vector3(1, 1, 0)), "Nachbarn sehen sich")
	cloud.free()
	assert_false(SmokeCloud.blocks(Vector3(-20, 1, 0), Vector3(20, 1, 0)), "Wolke weg, Sicht frei")


func test_smoke_dissolves() -> void:
	var cloud := _cloud(Vector3.ZERO)
	cloud._age = cloud._data.smoke_duration - SmokeCloud.FADE_TIME / 2.0
	assert_almost(cloud.get_radius(), cloud._data.smoke_radius / 2.0, 0.01, "halb verweht")
	await wait_seconds(SmokeCloud.FADE_TIME / 2.0 + 0.2)
	assert_false(is_instance_valid(cloud), "verschwunden")


func test_soldiers_lose_sight_and_cease_fire() -> void:
	var shooter := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 20))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -20), Vector3.BACK)
	await let_vision_run(1.0)
	assert_true(knows(shooter, enemy), "Vorbedingung: gesehen")
	var los := LineOfSight.new(shooter.get_world_3d().direct_space_state)
	var cloud := _cloud(Vector3.ZERO)
	cloud._age = SmokeCloud.GROW_TIME
	assert_false(los.can_see(shooter, enemy), "keine Sichtlinie")
	assert_eq(los.visibility_between(LineOfSight.eye_of(shooter), LineOfSight.eye_of(enemy), 0.0, 0.0), 0.0, "Restsicht 0")
	assert_false(los.trace(LineOfSight.eye_of(shooter), LineOfSight.eye_of(enemy)).is_hit, "Kugeln fliegen durch")
	await wait_seconds(VisionConfig.CONTACT_TIMEOUT + 1.0)
	assert_false(knows(shooter, enemy), "Kontakt verloren")
	shooter.set_hold_fire(false)
	var shots := watch(GameEvents.shot_fired)
	await wait_seconds(5.0)
	assert_eq(shots["count"], 0, "kein Schuss durch den Rauch")
	cloud.free()
	await wait_seconds(5.0)
	assert_true(shots["count"] > 0, "danach sieht und schießt er wieder")


func test_command_reaches_every_member_and_describes_itself() -> void:
	var a := _medic_squad(Vector3(-10, 0, 10))
	var b := _medic_squad(Vector3(10, 0, 10))
	await wait_frames(5)
	var command := SmokeGrenadeCommand.new(Vector3(0, 0, -10))
	var group := OrderGroup.new()
	group.add(a.as_order_receiver())
	group.add(b.as_order_receiver())
	command.execute(group)
	await wait_seconds(1.5)
	for squad: Squad in [a, b]:
		var left := 0
		for s in squad.alive_soldiers():
			left += s.get_grenadier().get_smoke_count()
		assert_eq(left, 7, "je Trupp ein Wurf")
	assert_eq(command.get_order_kind(), &"smoke", "Art")
	assert_true(command.describe().contains("Rauchgranate"), "Beschreibung")
