extends "res://tests/framework/integration_case.gd"
## Panzerabwehrkanone in der Testwelt: Aufbau, Bedienung, Zielwahl (Panzer
## zuerst, sonst Infanterie), Richtbereich, Schussbahn und Wirkung.
## Spezifikation: PANZERABWEHRKANONE.md.

const UNIT_SCENES: Dictionary = {
	AtGunBlueprint.Kind.PAK40: "res://scenes/emplacements/at_gun_pak40.tscn",
	AtGunBlueprint.Kind.ZIS3: "res://scenes/emplacements/at_gun_zis3.tscn",
}


func get_timeout_seconds() -> float:
	return 90.0


## Stellt ein Geschütz des Typs [param kind] an die Stelle [param at]; es
## schaut nach −Z.
func _gun(kind: AtGunBlueprint.Kind = AtGunBlueprint.Kind.PAK40, at: Vector3 = Vector3.ZERO) -> AntiTankGun:
	var gun := AntiTankGun.create(kind)
	gun.position = at  # vor dem Einhängen, damit der Körper nie am Ursprung steht
	sandbox.add_child(gun)
	return gun


## Stellt einen Soldaten der Partei von [param gun] auf den Platz
## [param post] der Bedienung (Feuerverbot, damit nur das Geschütz schießt).
func _crew(gun: AntiTankGun, post: int = 0) -> Soldier:
	var soldier := lone_soldier(gun.get_faction(), gun.get_crew_posts()[post].global_position, Vector3.FORWARD)
	gun.refresh_crew()
	return soldier


## Stellt einen Panzer mit Feuerverbot an die Stelle [param at].
func _tank(kind: TankBlueprint.Kind, at: Vector3, yaw_degrees: float = 0.0) -> Tank:
	var tank := Tank.create(kind, 0)
	tank.position = at
	tank.rotation.y = deg_to_rad(yaw_degrees)
	tank.hold_fire = true
	sandbox.add_child(tank)
	return tank


## Hält [param targets] [param seconds] lang im Lagebild des Trupps von
## [param viewer], höchstens bis [param until] wahr wird.
func _keep_known(viewer: Soldier, targets: Array, seconds: float, until: Callable = Callable()) -> void:
	for i in int(seconds * 60.0):
		if until.is_valid() and until.call():
			return
		for target: Soldier in targets:
			if is_instance_valid(target) and target.is_alive():
				reveal_to(viewer, target)
		await get_tree().physics_frame


func test_gun_is_an_emplacement_with_body_and_crew_posts() -> void:
	var gun := _gun(AtGunBlueprint.Kind.PAK40)
	var soviet := _gun(AtGunBlueprint.Kind.ZIS3, Vector3(30, 0, 0))
	await wait_frames(2)
	assert_true(gun.is_in_group(AntiTankGun.GROUP), "in der Gruppe der Panzerabwehrkanonen")
	assert_eq(gun.get_faction(), Faction.Id.GERMAN, "Pak 40 ist deutsch")
	assert_eq(soviet.get_faction(), Faction.Id.SOVIET, "ZiS-3 ist sowjetisch")
	var made := AntiTankGun.create_for(Faction.Id.SOVIET)
	assert_eq(made.kind, AtGunBlueprint.Kind.ZIS3, "Fabrik nach Partei")
	made.free()
	assert_true(gun.get_node_or_null(^"Visual") is AtGunVisual, "Modell als Kind")
	var body := gun.get_node_or_null(^"Body") as StaticBody3D
	assert_not_null(body, "Körper")
	assert_eq(body.collision_layer, PhysicsLayers.WORLD, "Körper sperrt wie ein Gebäude")
	assert_eq(Surface.of(body), Surface.METAL, "Einschläge auf Metall")
	assert_eq(gun.get_gun().id, &"kwk40", "Pak 40 schießt wie die 7,5-cm-KwK 40")
	assert_eq(soviet.get_gun().id, &"f34", "ZiS-3 schießt wie die 76-mm-F-34")
	assert_almost(gun.get_reach(), TankGuns.RANGE, 0.01, "Reichweite der Panzerkanonen")
	var posts := gun.get_crew_posts()
	assert_eq(posts.size(), 2, "zwei Plätze der Bedienung")
	for post in posts:
		assert_true(post.is_in_group(&"cover_points"), "Plätze sind Deckungsplätze")
		assert_true(post.get_facing().is_equal_approx(Vector3.FORWARD), "Schutz nach vorn (Schild)")
		assert_true(gun.to_local(post.global_position).z > 0.5, "hinter dem Schild")
	var hit := LineOfSight.new(sandbox.get_world_3d().direct_space_state).trace(Vector3(0, 0.6, -10), Vector3(0, 0.6, 10))
	assert_true(hit.is_hit and hit.collider == body, "Sichtlinie endet am Geschütz")


func test_unit_scenes_build_their_gun() -> void:
	for kind: AtGunBlueprint.Kind in UNIT_SCENES:
		var packed := load(UNIT_SCENES[kind]) as PackedScene
		assert_not_null(packed, "%s lädt" % UNIT_SCENES[kind])
		var gun := packed.instantiate() as AntiTankGun
		assert_not_null(gun, "Wurzel ist ein AntiTankGun")
		gun.position = Vector3(float(kind) * 15.0, 0.0, 0.0)
		sandbox.add_child(gun)
		assert_eq(gun.kind, kind, "Typ kommt vom Modell in der Szene")
		assert_eq(gun.get_visual().kind, kind, "Modell passt zum Typ")
		assert_eq(gun.get_gun().id, AtGunBlueprint.for_kind(kind).gun_id, "Kanone des Typs")
	await wait_frames(3)


func test_unmanned_gun_stays_silent() -> void:
	var gun := _gun()
	var tank := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, -80), 180.0)
	var shots := watch(gun.shell_fired)
	await wait_seconds(4.0)
	assert_false(gun.is_manned(), "niemand am Geschütz")
	assert_true(gun.can_engage(tank), "bekämpfen könnte es den Panzer")
	assert_null(gun.get_target(), "ohne Bedienung kein Ziel")
	assert_eq(shots["count"], 0, "und kein Schuss")


func test_manned_gun_fires_at_an_enemy_tank() -> void:
	var gun := _gun()
	_crew(gun)
	var tank := _tank(TankBlueprint.Kind.T34, Vector3(12, 0, -80), 180.0)
	var shots := watch(gun.shell_fired)
	var fired := watch(GameEvents.shot_fired)
	var struck := {"count": 0}
	for sig: Signal in [tank.shell_bounced, tank.damaged, tank.destroyed]:
		var arg_count := 2 if sig == tank.shell_bounced else 1
		if arg_count == 2:
			sig.connect(func(_a: Variant, _b: Variant) -> void: struck["count"] += 1)
		else:
			sig.connect(func(_a: Variant) -> void: struck["count"] += 1)
	assert_true(await wait_until(func() -> bool: return shots["count"] > 0, 8.0), "das bediente Geschütz feuert")
	assert_eq(gun.get_target(), tank, "Ziel ist der Panzer")
	assert_true(gun.get_visual().get_traverse() < 0.0, "das Rohr ist nach rechts auf den Panzer geschwenkt")
	assert_eq(fired["args"][0][0], &"kwk40", "Schuss gemeldet (Klang und Effekte)")
	assert_eq(fired["args"][0][3], Faction.Id.GERMAN, "mit der Partei des Geschützes")
	assert_true(await wait_until(func() -> bool: return struck["count"] > 0, 40.0),
			"eine Panzergranate trifft den Panzer (Abpraller, Schaden oder Wrack)")


func test_tanks_come_before_infantry() -> void:
	var gun := _gun()
	var crew := _crew(gun)
	gun.set_hold_fire(true)
	var soldier := lone_soldier(Faction.Id.SOVIET, Vector3(-8, 0, -40), Vector3.BACK)
	var tank := _tank(TankBlueprint.Kind.T34, Vector3(10, 0, -150), 180.0)
	await wait_frames(3)
	reveal_to(crew, soldier)
	var selector := ArmorFirstTargetSelector.new()
	assert_true(gun.can_engage(soldier), "der Soldat ist näher und bekämpfbar")
	assert_eq(selector.select(gun), tank, "trotzdem zuerst der Panzer")
	tank.destroy()
	await wait_frames(2)
	reveal_to(crew, soldier)
	assert_eq(selector.select(gun), soldier, "ohne Panzer die Infanterie")
	kill(soldier)
	await wait_frames(2)
	assert_null(selector.select(gun), "ohne Gegner kein Ziel")


func test_nearest_tank_is_chosen_and_unknown_infantry_ignored() -> void:
	var gun := _gun()
	var crew := _crew(gun)
	gun.set_hold_fire(true)
	var far := _tank(TankBlueprint.Kind.T34, Vector3(-20, 0, -200), 180.0)
	var near := _tank(TankBlueprint.Kind.T34, Vector3(20, 0, -90), 180.0)
	var hidden := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -250), Vector3.BACK)
	await wait_frames(3)
	var selector := ArmorFirstTargetSelector.new()
	assert_eq(selector.select(gun), near, "der nächste Panzer")
	near.destroy()
	assert_eq(selector.select(gun), far, "dann der entferntere")
	far.destroy()
	assert_null(selector.select(gun), "einen Soldaten, den kein eigener Trupp sieht, bekämpft das Geschütz nicht")
	assert_not_has(ArmorFirstTargetSelector.known_soldiers(gun), hidden, "er ist nicht im Lagebild")
	reveal_to(crew, hidden)
	assert_has(ArmorFirstTargetSelector.known_soldiers(gun), hidden, "gemeldet: im Lagebild")


func test_infantry_is_engaged_with_high_explosive() -> void:
	var gun := _gun()
	var crew := _crew(gun)
	var soldier := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -70), Vector3.BACK)
	var shots := watch(gun.shell_fired)
	var blasts := watch(GameEvents.explosion)
	await _keep_known(crew, [soldier], 8.0, func() -> bool: return shots["count"] > 0)
	assert_true(shots["count"] > 0, "ohne Panzer feuert das Geschütz auf Infanterie")
	var impact: Vector3 = shots["args"][0][0]
	assert_true(impact.distance_to(Vector3(0, 0, -70)) < 8.0, "Einschlag beim Soldaten (Streuung, %.1f m)" % impact.distance_to(Vector3(0, 0, -70)))
	assert_true(await wait_until(func() -> bool: return blasts["count"] > 0, 2.0), "die Sprenggranate explodiert")
	assert_almost(blasts["args"][0][1], gun.get_gun().blast.power, 0.001, "mit der Stärke der Sprenggranate")


func test_traverse_is_limited() -> void:
	var gun := _gun()
	_crew(gun)
	gun.set_hold_fire(true)
	var ahead := _tank(TankBlueprint.Kind.T34, Vector3(20, 0, -80), 180.0)
	var flank := _tank(TankBlueprint.Kind.T34, Vector3(80, 0, -10), 90.0)
	var behind := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, 80))
	await wait_frames(3)
	assert_true(gun.can_engage(ahead), "vorn im Richtbereich")
	assert_false(gun.can_engage(flank), "in der Flanke: außerhalb des Richtbereichs")
	assert_false(gun.can_engage(behind), "im Rücken erst recht")
	assert_eq(ArmorFirstTargetSelector.new().select(gun), ahead, "nur der Panzer vorn ist ein Ziel")


func test_wall_blocks_the_line_of_fire_but_the_own_breastwork_does_not() -> void:
	var gun := _gun()
	_crew(gun)
	gun.set_hold_fire(true)
	var tank := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, -100), 180.0)
	await wait_frames(3)
	assert_true(gun.can_engage(tank), "freies Feld")
	var breastwork := sandbox.add_wall(Vector3(0, 0, -2.2), Vector3(4, 0.6, 0.6))
	await wait_frames(2)
	assert_true(gun.can_engage(tank), "die niedrige Brustwehr vor dem Rohr sperrt nicht")
	breastwork.free()
	sandbox.add_wall(Vector3(0, 0, -50), Vector3(20, 6, 1))
	await wait_frames(2)
	assert_false(gun.can_engage(tank), "eine Mauer dazwischen sperrt")


func test_never_engages_the_own_faction() -> void:
	var gun := _gun()
	var crew := _crew(gun)
	gun.set_hold_fire(true)
	var comrade := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, -40), Vector3.FORWARD)
	var own_tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3(10, 0, -60))
	await wait_frames(3)
	reveal_to(crew, comrade)
	assert_false(gun.can_engage(comrade), "nie auf eigene Soldaten")
	assert_false(gun.can_engage(own_tank), "nie auf eigene Panzer")
	assert_null(ArmorFirstTargetSelector.new().select(gun), "kein Ziel")


func test_no_high_explosive_too_close_or_next_to_friends() -> void:
	var gun := _gun()
	_crew(gun)
	gun.set_hold_fire(true)
	var close := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -10), Vector3.BACK)
	var far := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -80), Vector3.BACK)
	await wait_frames(3)
	var control := gun.get_fire_control()
	assert_false(control.may_fire_at(close), "zu nah: Splitter träfen die eigene Bedienung")
	assert_true(control.may_fire_at(far), "auf Abstand: Feuer frei")
	lone_soldier(Faction.Id.GERMAN, Vector3(3, 0, -80), Vector3.FORWARD)
	await wait_frames(2)
	assert_false(control.may_fire_at(far), "eigener Soldat neben dem Ziel: kein Schuss")
	assert_true(control.may_fire_at(_tank(TankBlueprint.Kind.T34, Vector3(0, 0, -10), 180.0)), "Panzergranate auch auf kurze Entfernung")


func test_crew_loss_silences_the_gun_and_new_crew_revives_it() -> void:
	var gun := _gun()
	var crew := _crew(gun)
	var changes := watch(gun.crew_changed)
	assert_true(gun.is_manned(), "ein Soldat am Geschütz")
	assert_eq(gun.get_crew().get_strength(), 1, "ein Mann")
	assert_almost(gun.get_crew().reload_factor(), AtGunCrew.SHORT_HANDED_RELOAD, 0.001, "allein lädt er langsamer")
	kill(crew)
	await wait_seconds(AtGunCrew.CHECK_INTERVAL + 0.2)
	assert_false(gun.is_manned(), "Bedienung gefallen: verwaist")
	assert_eq(changes["args"].back(), [false], "gemeldet")
	var enemy := lone_soldier(Faction.Id.SOVIET, gun.get_crew_posts()[0].global_position, Vector3.BACK)
	await wait_seconds(AtGunCrew.CHECK_INTERVAL + 0.2)
	assert_false(gun.is_manned(), "ein Gegner am Geschütz bedient es nicht")
	kill(enemy)
	_crew(gun, 0)
	_crew(gun, 1)
	await wait_seconds(AtGunCrew.CHECK_INTERVAL + 0.2)
	assert_true(gun.is_manned(), "eigene Soldaten rücken nach: wieder bedient")
	assert_eq(gun.get_crew().get_strength(), 2, "zwei Mann")
	assert_almost(gun.get_crew().reload_factor(), 1.0, 0.001, "volle Bedienung lädt ohne Verzögerung")
	assert_eq(changes["args"].back(), [true], "gemeldet")
	lone_soldier(Faction.Id.GERMAN, gun.global_position + Vector3(0, 0, AtGunCrew.RADIUS + 3.0), Vector3.FORWARD)
	gun.refresh_crew()
	assert_eq(gun.get_crew().get_strength(), 2, "wer weiter weg steht, zählt nicht zur Bedienung")


func test_hold_fire_stops_the_gun() -> void:
	var gun := _gun()
	_crew(gun)
	gun.set_hold_fire(true)
	_tank(TankBlueprint.Kind.T34, Vector3(0, 0, -80), 180.0)
	var shots := watch(gun.shell_fired)
	await wait_seconds(3.0)
	assert_true(gun.is_holding_fire(), "Feuerverbot gilt")
	assert_eq(shots["count"], 0, "kein Schuss unter Feuerverbot")
	assert_null(gun.get_target(), "und kein Ziel")
	gun.set_hold_fire(false)
	assert_true(await wait_until(func() -> bool: return shots["count"] > 0, 8.0), "Feuer frei: das Geschütz schießt")


func test_gun_reloads_between_shots() -> void:
	var gun := _gun()
	_crew(gun, 0)
	_crew(gun, 1)
	# Weit entfernt und frontal: Der Panzer übersteht die ersten Treffer sicher genug.
	var tank := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, -280), 180.0)
	var shots := watch(gun.shell_fired)
	assert_true(await wait_until(func() -> bool: return shots["count"] > 0, 8.0), "erster Schuss")
	var reload := gun.get_gun().weapon.reload_time
	await wait_seconds(reload * 0.5)
	if tank.is_alive():
		assert_eq(shots["count"], 1, "während des Ladens kein zweiter Schuss")
		assert_true(await wait_until(func() -> bool: return shots["count"] > 1 or not tank.is_alive(), reload),
				"nach der Ladezeit der nächste Schuss")
