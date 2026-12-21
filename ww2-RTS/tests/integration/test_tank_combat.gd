extends "res://tests/framework/integration_case.gd"
## Schießen der Panzer in der Testwelt: Aufklärung, Zielwahl, Kanone mit
## Spreng- und Panzergranaten, achsparalleles MG und Bug-MG, Richtantrieb,
## Panzerung und Wrack.
## Spezifikation: PANZER_KAMPF.md.

const UNIT_SCENES: Dictionary = {
	TankBlueprint.Kind.T34: "res://scenes/vehicles/tank_unit_t34.tscn",
	TankBlueprint.Kind.PANZER_3: "res://scenes/vehicles/tank_unit_panzer3.tscn",
	TankBlueprint.Kind.PANZER_4: "res://scenes/vehicles/tank_unit_panzer4.tscn",
}


func get_timeout_seconds() -> float:
	return 90.0


## Stellt einen Panzer des Typs [param kind] an die Stelle [param at]; er
## schaut nach −Z, [param yaw_degrees] dreht ihn nach links.
func _tank(kind: TankBlueprint.Kind, at: Vector3, yaw_degrees: float = 0.0) -> Tank:
	var tank := Tank.create(kind, 0)
	tank.position = at  # vor dem Einhängen, damit der Körper nie am Ursprung steht
	tank.rotation.y = deg_to_rad(yaw_degrees)
	sandbox.add_child(tank)
	return tank


## Hält [param targets] [param seconds] lang im Lagebild der Besatzung von
## [param tank] (als würde ein Trupp sie laufend melden).
func _keep_known(tank: Tank, targets: Array, seconds: float) -> void:
	for i in int(seconds * 60.0):
		for target: Soldier in targets:
			if is_instance_valid(target) and target.is_alive():
				tank.get_observer().get_knowledge().report_seen(target, VisionService.now())
		await get_tree().physics_frame


## Zählt in der Aufzeichnung [param record] eines Signals die Einträge, deren
## Argument [param index] gleich [param value] ist.
func _count(record: Dictionary, index: int, value: Variant) -> int:
	var count := 0
	for args: Array in record["args"]:
		if args[index] == value:
			count += 1
	return count


func test_tank_is_a_unit_with_body_and_three_weapons() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3.ZERO)
	await wait_frames(2)
	assert_true(tank.is_in_group(Tank.GROUP), "in der Gruppe der Panzer")
	assert_true(tank.is_alive(), "fahrbereit")
	assert_eq(tank.get_faction(), Faction.Id.GERMAN, "Panzer IV ist deutsch")
	assert_eq(_tank(TankBlueprint.Kind.T34, Vector3(40, 0, 0)).get_faction(), Faction.Id.SOVIET, "T-34 ist sowjetisch")
	assert_true(tank.get_node_or_null(^"Visual") is TankVisual, "Modell als Kind")
	var body := tank.get_node_or_null(^"Body") as StaticBody3D
	assert_not_null(body, "Körper")
	assert_eq(body.collision_layer, PhysicsLayers.WORLD, "Körper sperrt wie ein Gebäude")
	assert_eq(Surface.of(body), Surface.METAL, "Einschläge auf Metall")
	assert_eq(tank.get_stations().size(), 3, "Kanone, achsparalleles MG, Bug-MG")
	assert_eq(tank.get_main_gun().get_weapon().id, &"kwk40", "Kanone")
	assert_true(tank.get_coaxial_mg().get_weapon() == Weapons.get_weapon(&"mg34"), "achsparalleles MG 34")
	assert_true(tank.get_bow_mg().get_weapon() == Weapons.get_weapon(&"mg34"), "Bug-MG 34")
	assert_true(tank.get_coaxial_mg().get_weapon_handler() is WeaponHandler, "Feuerstöße und Nachladen wie bei den Trupps")
	assert_true(tank.get_eye_position().y > tank.get_blueprint().height, "Besatzung schaut über das Turmdach")
	# Der Körper hält eine Sichtlinie quer durch den Panzer auf.
	var hit := LineOfSight.new(sandbox.get_world_3d().direct_space_state).trace(Vector3(-10, 1.0, 0), Vector3(10, 1.0, 0))
	assert_true(hit.is_hit and hit.collider == body, "Sichtlinie endet am Panzer")


func test_unit_scenes_build_their_tank() -> void:
	for kind: TankBlueprint.Kind in UNIT_SCENES:
		var packed := load(UNIT_SCENES[kind]) as PackedScene
		assert_not_null(packed, "%s lädt" % UNIT_SCENES[kind])
		var tank := packed.instantiate() as Tank
		assert_not_null(tank, "Wurzel ist ein Tank")
		tank.position = Vector3(float(kind) * 15.0, 0.0, 0.0)
		sandbox.add_child(tank)
		assert_eq(tank.kind, kind, "Typ kommt vom Modell in der Szene")
		assert_eq(tank.get_visual().kind, kind, "Modell passt zum Typ")
		assert_eq(tank.get_main_gun().get_gun(), TankSpec.for_kind(kind).gun, "Kanone des Typs")
	await wait_frames(3)


func test_cannon_reaches_about_300_meters_and_not_further() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, 150))
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -140), Vector3.BACK)
	await wait_frames(3)
	assert_true(tank.get_main_gun().can_engage(target), "290 m: in Reichweite")
	assert_true(tank.get_coaxial_mg().can_engage(target), "auch das MG reicht so weit")
	sandbox.place(target, Vector3(0, 0, -165))
	await wait_frames(2)
	assert_false(tank.get_main_gun().can_engage(target), "315 m: außer Reichweite")
	assert_false(tank.get_coaxial_mg().can_engage(target), "die MGs schießen nicht weiter als die Kanone")


func test_wall_blocks_the_line_of_fire() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_3, Vector3(0, 0, 50))
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -50), Vector3.BACK)
	await wait_frames(3)
	assert_true(tank.get_main_gun().can_engage(target), "freies Feld")
	var wall := sandbox.add_wall(Vector3(0, 0, 0), Vector3(20, 6, 1))
	await wait_frames(2)
	assert_false(tank.get_main_gun().can_engage(target), "Mauer dazwischen")
	assert_false(tank.get_bow_mg().can_engage(target), "auch für das Bug-MG")
	wall.free()
	sandbox.add_destructible(&"trees", Vector3(0, 0, 0))
	await wait_frames(2)
	assert_true(tank.get_main_gun().can_engage(target), "ein Baum sperrt die Schussbahn nicht")


func test_never_engages_the_own_faction() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, 40))
	var comrade := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, -20), Vector3.FORWARD)
	var other := _tank(TankBlueprint.Kind.PANZER_3, Vector3(15, 0, -40))
	var enemy := _tank(TankBlueprint.Kind.T34, Vector3(-15, 0, -40), 180.0)
	enemy.set_hold_fire(true)
	tank.set_hold_fire(true)
	other.set_hold_fire(true)
	await wait_frames(3)
	assert_false(tank.get_main_gun().can_engage(comrade), "nie auf eigene Soldaten")
	assert_false(tank.get_main_gun().can_engage(other), "nie auf eigene Panzer")
	assert_true(tank.get_main_gun().can_engage(enemy), "wohl aber auf den T-34")
	assert_false(tank.get_bow_mg().engages_vehicles(), "MGs greifen keine Panzer an")
	assert_eq(tank.get_observer().enemy_tanks(), [enemy] as Array[Tank], "nur der gegnerische Panzer zählt als Ziel")


func test_own_infantry_spots_for_the_tank() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, 120))
	tank.set_hold_fire(true)
	var scout := lone_soldier(Faction.Id.GERMAN, Vector3(30, 0, 0), Vector3.FORWARD)
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -80), Vector3.BACK)
	await wait_seconds(1.0)
	assert_not_has(tank.get_observer().known_soldiers(), target, "200 m entfernt: die Besatzung sieht ihn nicht selbst")
	assert_true(tank.get_main_gun().can_engage(target), "erreichen könnte ihn die Kanone")
	assert_null(tank.get_main_gun()._choose_target(), "ohne Aufklärung kein Ziel")
	reveal_to(scout, target)
	assert_has(tank.get_observer().known_soldiers(), target, "ein eigener Trupp meldet ihn")
	assert_eq(tank.get_main_gun()._choose_target(), target, "jetzt ist er das Ziel der Kanone")


func test_crew_spots_close_infantry_itself() -> void:
	var tank := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, 10))
	tank.set_hold_fire(true)
	var near := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, -10), Vector3.BACK)
	var hidden := lone_soldier(Faction.Id.GERMAN, Vector3(40, 0, -40), Vector3.BACK)
	sandbox.add_wall(Vector3(30, 0, -30), Vector3(30, 6, 1)).rotation.y = deg_to_rad(-45.0)  # quer zur Blickrichtung
	await wait_seconds(1.0)
	var knowledge := tank.get_observer().get_knowledge()
	assert_true(knowledge.is_current(near, VisionService.now()), "20 m vor dem Panzer: sicher entdeckt")
	assert_false(knowledge.is_current(hidden, VisionService.now()), "hinter der Mauer bleibt verborgen")


func test_unknown_infantry_is_left_alone() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, 120))
	lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -80), Vector3.BACK)
	var fired := watch(GameEvents.shot_fired)
	await wait_seconds(4.0)
	assert_eq(fired["count"], 0, "200 m entfernt und von niemandem gemeldet: kein Schuss")
	assert_null(tank.get_main_gun().get_target(), "kein Ziel")


func test_cannon_shells_infantry_with_high_explosive() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, 60))
	var squad := sandbox.spawn_squad("Rot", Faction.Id.SOVIET, Vector3(0, 0, -30), Vector3.BACK)
	var fired := watch(GameEvents.shot_fired)
	var explosion := watch(GameEvents.explosion)
	var died := watch(GameEvents.soldier_died)
	var hit := watch(GameEvents.soldier_hit)
	var shell := watch(tank.get_main_gun().shell_fired)
	await _keep_known(tank, squad.alive_soldiers(), 0.2)
	var exploded := await wait_until(func() -> bool: return explosion["count"] > 0, 12.0)
	assert_true(exploded, "die Sprenggranate schlägt ein")
	assert_true(_count(fired, 0, &"kwk40") >= 1, "Schuss der Kanone gemeldet")
	assert_eq(fired["args"][0][3], Faction.Id.GERMAN, "Partei des Schützen")
	assert_eq(shell["count"], _count(fired, 0, &"kwk40"), "eine Granate je Schuss")
	if exploded:
		var point: Vector3 = explosion["args"][0][0]
		assert_almost(explosion["args"][0][1], TankGuns.get_gun(&"kwk40").blast.power, 0.001, "Stärke der Sprenggranate")
		assert_true(point.distance_to(Vector3(0, 0, -30)) < 16.0, "Einschlag beim Trupp")
		assert_true(point.y < 1.0, "Einschlag am Boden")
	await wait_frames(3)
	assert_true(died["count"] + hit["count"] >= 1, "die Splitter treffen")
	assert_true(tank.get_main_gun().get_weapon_handler().is_reloading() or shell["count"] > 1, "nach dem Schuss wird geladen")


func test_shell_needs_flight_time() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, 100))
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -80), Vector3.BACK)
	var frames := {"shot": -1, "blast": -1}
	var on_shot := func(id: StringName, _m: Vector3, _d: Vector3, _f: Faction.Id) -> void:
		if id == &"kwk40" and frames["shot"] < 0:
			frames["shot"] = Engine.get_physics_frames()
	var on_blast := func(_p: Vector3, _power: float) -> void:
		if frames["blast"] < 0:
			frames["blast"] = Engine.get_physics_frames()
	GameEvents.shot_fired.connect(on_shot)
	GameEvents.explosion.connect(on_blast)
	for i in 12 * 60:
		if frames["blast"] >= 0:
			break
		if target.is_alive():
			tank.get_observer().get_knowledge().report_seen(target, VisionService.now())
		await get_tree().physics_frame
	GameEvents.shot_fired.disconnect(on_shot)
	GameEvents.explosion.disconnect(on_blast)
	assert_true(frames["shot"] >= 0 and frames["blast"] >= 0, "Schuss und Einschlag")
	var flight := float(frames["blast"] - frames["shot"]) / 60.0
	assert_between(flight, 0.15, 0.4, "180 m bei 740 m/s: rund eine Viertelsekunde unterwegs")
	assert_eq(get_tree().get_nodes_in_group(TankShell.GROUP).size(), 0, "die Granate ist nach dem Einschlag weg")


func test_machine_guns_fire_bursts_with_tracers_like_the_squads() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_3, Vector3(0, 0, 40))
	var squad := sandbox.spawn_squad("Rot", Faction.Id.SOVIET, Vector3(0, 0, -30), Vector3.BACK)
	var fired := watch(GameEvents.shot_fired)
	var path := watch(GameEvents.bullet_path)
	await _keep_known(tank, squad.alive_soldiers(), 6.0)
	var shots := _count(fired, 0, &"mg34")
	assert_true(shots >= 6, "die MGs schießen Feuerstöße (%d Schuss)" % shots)
	var tracers := 0
	var bullets := 0
	for args: Array in path["args"]:
		if args[2] == &"mg34":
			bullets += 1
			if args[3]:
				tracers += 1
	assert_eq(bullets, shots, "jede Kugel hat eine Flugbahn")
	assert_true(tracers >= 1 and tracers <= bullets / 2, "nur ein Teil der Kugeln ist Leuchtspur (%d von %d)" % [tracers, bullets])
	assert_true(tank.get_coaxial_mg().get_seconds_since_fired() < 60.0 or tank.get_bow_mg().get_seconds_since_fired() < 60.0,
			"eine MG-Station hat geschossen")


func test_mounted_machine_gun_hits_like_a_prone_gunner() -> void:
	var gunner := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 60), Vector3.FORWARD)
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -60), Vector3.BACK)
	gunner._weapon = Weapons.get_weapon(&"mg34")
	await set_stance(gunner, Stance.Id.PRONE)
	var infantry := RealisticHitChance.new().chance(gunner, target)
	var mounted := MountedHitChance.new().chance(Weapons.get_weapon(&"mg34"), gunner.global_position, target)
	assert_almost(mounted, infantry, 0.0001, "gleiche Rechnung wie für das MG eines liegenden Schützen")
	await set_stance(target, Stance.Id.PRONE)
	assert_true(MountedHitChance.new().chance(Weapons.get_weapon(&"mg34"), gunner.global_position, target) < mounted,
			"liegende Ziele sind schwerer zu treffen")
	var cover := sandbox.add_cover(target.global_position, Vector3.BACK, 0.6)
	put_in_cover(target, cover)
	await wait_frames(2)
	assert_almost(MountedHitChance.cover_factor(gunner.global_position, target), 0.4, 0.001, "Deckung zum Panzer hin schützt")
	assert_almost(MountedHitChance.cover_factor(Vector3(0, 0, -200), target), 1.0, 0.001, "von hinten schützt sie nicht")


func test_bow_machine_gun_covers_only_its_arc() -> void:
	var tank := _tank(TankBlueprint.Kind.T34, Vector3.ZERO)
	tank.set_hold_fire(true)
	var ahead := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, -50), Vector3.BACK)
	var slightly_left := lone_soldier(Faction.Id.GERMAN, Vector3(-8, 0, -50), Vector3.BACK)
	var far_left := lone_soldier(Faction.Id.GERMAN, Vector3(-40, 0, -40), Vector3.BACK)
	var behind := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 50), Vector3.FORWARD)
	await wait_frames(3)
	var bow := tank.get_bow_mg()
	assert_true(bow.can_engage(ahead), "geradeaus")
	assert_true(bow.can_engage(slightly_left), "10° seitlich liegt im Schwenkbereich")
	assert_false(bow.can_engage(far_left), "45° seitlich nicht")
	assert_false(bow.can_engage(behind), "hinter dem Panzer nicht")
	assert_true(tank.get_main_gun().can_engage(behind), "der Turm erreicht jedes Ziel ringsum")
	assert_true(bow.get_muzzle_position().distance_to(tank.global_position) < tank.get_bounding_radius(), "Mündung am Panzer")


func test_turret_turns_with_limited_speed_before_the_gun_fires() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_3, Vector3.ZERO)
	var squad := sandbox.spawn_squad("Rot", Faction.Id.SOVIET, Vector3(-70, 0, 0), Vector3.RIGHT)
	var fired := watch(GameEvents.shot_fired)
	var targets := squad.alive_soldiers()
	await _keep_known(tank, targets, 1.5)
	var speed := tank.get_spec().turret_speed
	var yaw := tank.get_visual().turret_yaw_degrees
	assert_between(yaw, speed * 0.4, speed * 1.5 + 0.5, "nach 1,5 s hat der Turm höchstens seine Geschwindigkeit gedreht")
	assert_eq(fired["count"], 0, "noch kein Schuss: Die Kanone liegt nicht auf dem Ziel, das Bug-MG erreicht es nicht")
	await _keep_known(tank, targets, 8.0)
	assert_true(fired["count"] > 0, "nach dem Schwenk wird gefeuert")
	assert_between(absf(tank.get_visual().turret_yaw_degrees), 70.0, 110.0, "der Turm zeigt nach links zum Trupp")
	assert_eq(_count(fired, 0, &"dp28"), 0, "nur deutsche Waffen")


func test_no_high_explosive_next_to_own_soldiers() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, 60))
	tank.set_hold_fire(true)
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -20), Vector3.BACK)
	var comrade := lone_soldier(Faction.Id.GERMAN, Vector3(3, 0, -18), Vector3.FORWARD)
	await wait_frames(3)
	var gun := tank.get_main_gun()
	assert_false(gun._may_fire_at(target), "eigener Soldat im Splitterbereich: keine Sprenggranate")
	assert_true(tank.get_coaxial_mg()._may_fire_at(target), "das MG darf trotzdem schießen")
	sandbox.place(comrade, Vector3(60, 0, 40))
	await wait_frames(2)
	assert_true(gun._may_fire_at(target), "ohne eigene Soldaten in der Nähe schon")
	sandbox.place(target, Vector3(0, 0, 50))
	await wait_frames(2)
	assert_false(gun._may_fire_at(target), "10 m vor dem eigenen Panzer: zu nah für die Sprenggranate")


func test_hold_fire_silences_all_weapons() -> void:
	var tank := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, 30))
	tank.set_hold_fire(true)
	var squad := sandbox.spawn_squad("Grau", Faction.Id.GERMAN, Vector3(0, 0, -20), Vector3.BACK)
	var fired := watch(GameEvents.shot_fired)
	await _keep_known(tank, squad.alive_soldiers(), 3.0)
	assert_true(tank.is_holding_fire(), "Feuerverbot gilt")
	assert_eq(fired["count"], 0, "kein Schuss bei Feuerverbot")
	assert_null(tank.get_main_gun().get_target(), "kein Ziel bei Feuerverbot")
	tank.set_hold_fire(false)
	await _keep_known(tank, squad.alive_soldiers(), 4.0)
	assert_true(fired["count"] > 0, "nach der Freigabe wird gefeuert")
	assert_true(_count(fired, 0, &"dp28") + _count(fired, 0, &"f34") == fired["count"], "nur Waffen des T-34")


func test_armor_decides_and_a_destroyed_tank_becomes_a_wreck() -> void:
	var tough := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, 0))
	tough.set_hold_fire(true)
	tough._rng.seed = 1  # fester Startwert: kein Glückstreffer unter den ersten Würfen
	var bounced := watch(tough.shell_bounced)
	var metal := watch(GameEvents.bullet_impact)
	for i in 20:
		tough.receive_shell(20.0, Vector3(0, 0, 1), tough.get_aim_point())
	assert_true(bounced["count"] >= 17, "20 mm Durchschlag prallen am Bug des T-34 fast immer ab (%d von 20)" % bounced["count"])
	assert_eq(bounced["args"][0][1], TankArmor.Facing.FRONT, "Treffer von vorn")
	assert_eq(_count(metal, 1, Surface.METAL), 20, "jeder Treffer schlägt auf Metall ein")

	var victim := _tank(TankBlueprint.Kind.PANZER_4, Vector3(30, 0, 0))
	victim._rng.seed = 1
	var destroyed := watch(victim.destroyed)
	var explosion := watch(GameEvents.explosion)
	var penetrations := 0
	for i in 20:
		if victim.receive_shell(500.0, Vector3(1, 0, 0), victim.get_aim_point()):
			penetrations += 1
		if not victim.is_alive():
			break
	assert_false(victim.is_alive(), "500 mm Durchschlag zerstören den Panzer IV")
	assert_between(float(penetrations), 1.0, 2.0, "spätestens der zweite Durchschlag zerstört")
	assert_eq(destroyed["count"], 1, "Zerstörung wird einmal gemeldet")
	assert_eq(victim.get_condition(), Tank.Condition.DESTROYED, "Zustand")
	assert_true(victim.get_visual().wrecked, "das Modell zeigt das Wrack")
	assert_false(victim.is_in_group(Tank.GROUP), "kein Ziel mehr")
	assert_true(victim.is_in_group(Tank.WRECK_GROUP), "zählt als Wrack")
	assert_true(explosion["count"] >= 1, "Explosion gemeldet")
	assert_false(victim.receive_shell(500.0, Vector3(1, 0, 0), victim.get_aim_point()), "ein Wrack nimmt keinen Schaden mehr")
	assert_eq(victim.get_body().collision_layer, PhysicsLayers.WORLD, "das Wrack bleibt als Hindernis stehen")
	assert_false(tough.get_main_gun().can_engage(victim), "auf Wracks wird nicht geschossen")
	await wait_frames(3)


func test_wreck_stops_fighting() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, 40))
	var squad := sandbox.spawn_squad("Rot", Faction.Id.SOVIET, Vector3(0, 0, -30), Vector3.BACK)
	await wait_frames(3)
	tank.destroy()
	var fired := watch(GameEvents.shot_fired)
	await _keep_known(tank, squad.alive_soldiers(), 3.0)
	assert_eq(fired["count"], 0, "ein Wrack schießt nicht")


func test_tanks_duel_with_armor_piercing_shells() -> void:
	var panzer := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, 75))
	var t34 := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, -75), 180.0)
	var fired := watch(GameEvents.shot_fired)
	var explosion := watch(GameEvents.explosion)
	var impact := watch(GameEvents.bullet_impact)
	var decided := await wait_until(func() -> bool: return not panzer.is_alive() or not t34.is_alive(), 75.0)
	assert_true(decided, "nach spätestens 75 s ist einer der beiden zerstört")
	var cannon_shots := _count(fired, 0, &"kwk40") + _count(fired, 0, &"f34")
	assert_true(cannon_shots >= 1, "die Kanonen haben gefeuert")
	assert_eq(fired["count"], cannon_shots, "gegen Panzer schweigen die MGs")
	assert_true(_count(impact, 1, Surface.METAL) >= 1, "Panzergranaten schlagen auf Metall ein")
	for args: Array in explosion["args"]:
		assert_almost(args[1], Tank.WRECK_BLAST_POWER, 0.001, "keine Sprenggranaten gegen Panzer, nur das explodierende Wrack")
	await wait_frames(3)
