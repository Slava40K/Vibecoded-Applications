extends "res://tests/framework/integration_case.gd"
## Panzerabwehr der Infanterie: Panzerfaust und PTRD-41 gegen Panzer.
## Zielwahl (Panzer vor Soldaten, befohlener Zielpanzer zuerst), Schuss auf
## den Panzer mit Panzerung, Angriffsbefehl auf einen Panzer für Trupps,
## und dass gewöhnliche Waffen Panzer nicht beschießen.
## Anlass: Ein Panzerabwehrtrupp stand mit Panzerfaust neben einem T-34 und
## tat nichts, auch nicht auf Angriffsbefehl.


## Attrappe: feste Trefferchance gegen Soldaten und Panzer.
class FixedChance extends HitChanceModel:
	var value: float
	func _init(v: float) -> void:
		value = v
	func chance(_s: Soldier, _t: Soldier) -> float:
		return value
	func chance_against_tank(_s: Soldier, _t: Tank) -> float:
		return value


func get_timeout_seconds() -> float:
	return 60.0


## Panzer des Typs [param kind] bei [param at], hält das Feuer und steht still.
func _tank(kind: TankBlueprint.Kind, at: Vector3) -> Tank:
	var tank := Tank.create(kind, 0)
	tank.position = at
	sandbox.add_child(tank)
	tank.set_hold_fire(true)
	return tank


## Panzerabwehrtrupp der Partei [param faction] bei [param at]; liefert den
## Schützen mit der Panzerabwehrwaffe. Die Kameraden stehen weit weg und
## sind gefallen, damit nur er handelt.
func _anti_tank_gunner(faction: Faction.Id, at: Vector3, enemy_dir: Vector3, hold_fire: bool = false) -> Soldier:
	var squad := SquadBuilder.new().named("Panzerabwehr%d" % randi()).of_faction(faction) \
		.facing(enemy_dir).of_type(SquadTypes.get_type(&"at")).at(at).build(sandbox)
	squad.execute_fire_mode(hold_fire)
	var gunner: Soldier = null
	for soldier in squad._soldiers:
		if soldier.get_weapon().is_anti_tank:
			gunner = soldier
	for soldier in squad._soldiers:
		if soldier != gunner:
			sandbox.place(soldier, Vector3(150, 0, 150 + randf() * 10))
			kill(soldier)
	sandbox.place(gunner, at)
	return gunner


func test_only_anti_tank_weapons_penetrate_armor() -> void:
	var panzerfaust := Weapons.get_weapon(&"panzerfaust")
	var ptrd := Weapons.get_weapon(&"ptrd41")
	assert_true(panzerfaust.is_anti_tank and ptrd.is_anti_tank, "Panzerfaust und PTRD-41 sind Panzerabwehrwaffen")
	assert_true(panzerfaust.penetration > TankSpec.for_kind(TankBlueprint.Kind.T34).armor(TankArmor.Facing.FRONT),
		"Panzerfaust schlägt den T-34 auch von vorn durch")
	assert_true(ptrd.penetration < TankSpec.for_kind(TankBlueprint.Kind.PANZER_4).armor(TankArmor.Facing.FRONT),
		"PTRD-41 prallt vorn am Panzer IV ab")
	for id: StringName in [&"kar98k", &"mp40", &"mg42", &"mosin", &"ppsh41", &"dp28"]:
		assert_false(Weapons.get_weapon(id).is_anti_tank, "%s ist keine Panzerabwehrwaffe" % id)


func test_panzerfaust_gunner_engages_nearby_t34() -> void:
	var tank := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, 0))
	var gunner := _anti_tank_gunner(Faction.Id.GERMAN, Vector3(0, 0, 14), Vector3.FORWARD)
	var shots := watch(GameEvents.shot_fired)
	var aimed := await wait_until(func() -> bool: return gunner.get_combat().get_tank_target() == tank, 3.0)
	assert_true(aimed, "nimmt den T-34 ins Ziel")
	assert_true(gunner.get_combat().get_aim_target() == tank, "schaut und zielt auf den Panzer")
	var fired := await wait_until(func() -> bool: return shots["count"] > 0, 4.0)
	assert_true(fired, "schießt die Panzerfaust ab")
	assert_eq(shots["args"][0][0], &"panzerfaust", "mit der Panzerfaust")


func test_attack_order_on_tank_reaches_squad_and_picks_that_tank() -> void:
	var near := _tank(TankBlueprint.Kind.T34, Vector3(-6, 0, 0))
	var far := _tank(TankBlueprint.Kind.T34, Vector3(14, 0, -14))
	var gunner := _anti_tank_gunner(Faction.Id.GERMAN, Vector3(0, 0, 14), Vector3.FORWARD, true)
	var squad := gunner.get_squad()
	assert_true(squad.is_holding_fire(), "Vorbedingung: Feuer halten")
	CommandInvoker.new().execute(AttackTankCommand.new(far), squad.as_order_receiver())
	assert_true(squad.get_focus_tank() == far, "Trupp übernimmt den Zielpanzer")
	assert_false(squad.is_holding_fire(), "Angriffsbefehl gibt das Feuer frei")
	assert_true(gunner.get_focus_tank() == far, "Schütze folgt dem Trupp")
	var picked := await wait_until(func() -> bool: return gunner.get_combat().get_tank_target() == far, 3.0)
	assert_true(picked, "bekämpft den befohlenen, nicht den nächsten Panzer")
	assert_true(near.is_alive(), "der nähere Panzer bleibt unbehelligt")
	# Ein Angriffsbefehl auf einen Trupp hebt den Zielpanzer wieder auf.
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -40), Vector3.BACK)
	squad.execute_attack(enemy.get_squad())
	assert_null(squad.get_focus_tank(), "Zieltrupp ersetzt den Zielpanzer")


func test_attack_order_on_tank_for_single_soldier() -> void:
	var tank := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, 0))
	var gunner := _anti_tank_gunner(Faction.Id.GERMAN, Vector3(0, 0, 14), Vector3.FORWARD, true)
	gunner.get_squad().set_member_detached(gunner, true)
	CommandInvoker.new().execute(AttackTankCommand.new(tank), SoldierOrderAdapter.new(gunner))
	assert_true(gunner.get_focus_tank() == tank, "eigenständiger Soldat übernimmt den Zielpanzer")
	assert_false(gunner.is_holding_fire(), "und schießt")
	var picked := await wait_until(func() -> bool: return gunner.get_combat().get_tank_target() == tank, 3.0)
	assert_true(picked, "bekämpft den Panzer")


func test_riflemen_do_not_shoot_at_tanks() -> void:
	_tank(TankBlueprint.Kind.T34, Vector3(0, 0, 0))
	var rifleman := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 14), Vector3.FORWARD, 2, false)
	var shots := watch(GameEvents.shot_fired)
	await wait_seconds(3.0)
	assert_null(rifleman.get_combat().get_aim_target(), "kein Ziel")
	assert_eq(shots["count"], 0, "kein Schuss auf den Panzer")


func test_ptrd_gunner_engages_german_tank() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, 0))
	var gunner := _anti_tank_gunner(Faction.Id.SOVIET, Vector3(0, 0, -120), Vector3.BACK)
	assert_eq(gunner.get_weapon().id, &"ptrd41", "sowjetische Panzerabwehr trägt die PTRD-41")
	var aimed := await wait_until(func() -> bool: return gunner.get_combat().get_tank_target() == tank, 3.0)
	assert_true(aimed, "nimmt den Panzer IV auf 120 m ins Ziel")


func test_no_tank_target_behind_a_wall() -> void:
	var tank := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, 0))
	sandbox.add_wall(Vector3(0, 0, 8), Vector3(12, 4, 0.5))
	var gunner := _anti_tank_gunner(Faction.Id.GERMAN, Vector3(0, 0, 14), Vector3.FORWARD)
	await wait_seconds(2.0)
	assert_null(gunner.get_combat().get_tank_target(), "kein Panzer ohne Sichtlinie")
	assert_true(tank.is_alive(), "Panzer unversehrt")


func test_panzerfaust_hit_knocks_out_t34_without_hurting_comrade() -> void:
	var tank := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, 0))
	var gunner := _anti_tank_gunner(Faction.Id.GERMAN, Vector3(0, 0, 12), Vector3.FORWARD, true)
	var comrade := lone_soldier(Faction.Id.GERMAN, Vector3(6, 0, 6), Vector3.FORWARD)
	await wait_frames(10)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var resolver := ShotResolver.new(FixedChance.new(1.0), LineOfSight.new(sandbox.get_world_3d().direct_space_state), rng)
	var impacts := watch(GameEvents.bullet_impact)
	for i in 10:
		if not tank.is_alive():
			break
		resolver.fire_at_tank(gunner, tank, i)
	assert_false(tank.is_alive(), "Treffer der Panzerfaust schlagen den T-34 durch und zerstören ihn")
	assert_true(_count_surface(impacts, Surface.METAL) >= 1, "Einschlag auf Metall")
	assert_true(comrade.is_alive() and not comrade.is_wounded(), "Hohlladung im Panzer verletzt den Kameraden nicht")
	assert_true(gunner.is_alive() and not gunner.is_wounded(), "Schütze unverletzt")


func test_ptrd_bounces_off_t34_front() -> void:
	var tank := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, 0))
	var gunner := _anti_tank_gunner(Faction.Id.SOVIET, Vector3(0, 0, -60), Vector3.FORWARD, true)
	# Ein sowjetischer Schütze darf hier testweise einen sowjetischen Panzer treffen:
	# geprüft wird nur, dass 35 mm an 90 mm Bugpanzerung fast immer abprallen.
	await wait_frames(10)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var resolver := ShotResolver.new(FixedChance.new(1.0), LineOfSight.new(sandbox.get_world_3d().direct_space_state), rng)
	tank._rng.seed = 1  # fester Startwert: kein Glückstreffer (3 %) unter den Würfen
	var bounced := watch(tank.shell_bounced)
	for i in 10:
		resolver.fire_at_tank(gunner, tank, i)
	assert_eq(bounced["count"], 10, "PTRD-41 prallt vorn am T-34 ab")
	assert_eq(tank.get_condition(), Tank.Condition.INTACT, "Panzer unversehrt")


func test_missed_panzerfaust_explodes_beside_the_tank() -> void:
	var tank := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, 0))
	var gunner := _anti_tank_gunner(Faction.Id.GERMAN, Vector3(0, 0, 25), Vector3.FORWARD, true)
	await wait_frames(10)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var resolver := ShotResolver.new(FixedChance.new(0.0), LineOfSight.new(sandbox.get_world_3d().direct_space_state), rng)
	var explosions := watch(GameEvents.explosion)
	resolver.fire_at_tank(gunner, tank, 0)
	assert_eq(explosions["count"], 1, "Sprengkopf explodiert")
	var point: Vector3 = explosions["args"][0][0]
	var flat := Vector2(point.x, point.z).length()
	assert_true(flat >= tank.get_bounding_radius() - 0.5, "neben dem Panzer (%.1f m von der Mitte)" % flat)
	assert_true(tank.is_alive() and tank.get_condition() == Tank.Condition.INTACT, "Panzer unversehrt")


## Zählt Einschläge auf der Oberfläche [param surface] in der Aufzeichnung [param record].
func _count_surface(record: Dictionary, surface: StringName) -> int:
	var count := 0
	for args: Array in record["args"]:
		if args[1] == surface:
			count += 1
	return count
