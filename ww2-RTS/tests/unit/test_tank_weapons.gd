extends "res://tests/framework/test_case.gd"
## Kampfwerte der Panzer: Kanonen ([TankGuns], [TankGunData]), Bewaffnung und
## Panzerung je Typ ([TankSpec], [TankArmor]).
## Spezifikation: PANZER_KAMPF.md.

const KINDS: Array[TankBlueprint.Kind] = [TankBlueprint.Kind.T34, TankBlueprint.Kind.PANZER_3, TankBlueprint.Kind.PANZER_4]


func test_every_tank_has_its_historic_gun() -> void:
	assert_eq(TankSpec.for_kind(TankBlueprint.Kind.T34).gun.id, &"f34", "T-34: F-34")
	assert_eq(TankSpec.for_kind(TankBlueprint.Kind.PANZER_3).gun.id, &"kwk39", "Panzer III: KwK 39")
	assert_eq(TankSpec.for_kind(TankBlueprint.Kind.PANZER_4).gun.id, &"kwk40", "Panzer IV: KwK 40")
	for kind in KINDS:
		var spec := TankSpec.for_kind(kind)
		var bp := TankBlueprint.for_kind(kind)
		assert_eq(spec.kind, kind, "Typ")
		assert_almost(spec.gun.caliber_mm, bp.caliber * 1000.0, 0.5, "%s: Kaliber passt zum Modell" % bp.display_name)
		assert_true(TankSpec.for_kind(kind) == spec, "%s: Kampfwerte werden geteilt" % bp.display_name)


func test_guns_reach_about_300_meters() -> void:
	assert_almost(TankGuns.RANGE, 300.0, 0.01, "Vorgabe: rund 300 m")
	assert_eq(TankGuns.get_ids().size(), 3, "drei Kanonen")
	for id in TankGuns.get_ids():
		var gun := TankGuns.get_gun(id)
		assert_true(TankGuns.get_gun(id) == gun, "%s: Flyweight" % id)
		assert_almost(gun.weapon.max_range, 300.0, 0.01, "%s: Reichweite" % id)
		assert_eq(gun.weapon.magazine_size, 1, "%s: ein Schuss geladen" % id)
		assert_between(gun.weapon.reload_time, 3.0, 9.0, "%s: Ladezeit" % id)
		assert_true(gun.vehicle_hit_chance(50.0) > gun.vehicle_hit_chance(290.0), "%s: weiter weg trifft schlechter" % id)
		assert_true(gun.vehicle_hit_chance(290.0) > 0.3, "%s: trifft auch an der Reichweitengrenze noch" % id)
		assert_almost(gun.vehicle_hit_chance(301.0), 0.0, 0.0001, "%s: jenseits der Reichweite nie" % id)
		assert_true(gun.spread_at(300.0) > gun.spread_at(50.0), "%s: Streuung wächst mit der Entfernung" % id)
		assert_between(gun.flight_time(300.0), 0.2, 0.8, "%s: Flugzeit auf 300 m" % id)


func test_shells_are_stronger_than_hand_grenades() -> void:
	var grenade := Grenades.get_data(&"m24")
	for id in TankGuns.get_ids():
		var blast := TankGuns.get_gun(id).blast
		assert_true(blast.kill_radius >= grenade.kill_radius, "%s: Todesradius mindestens wie die Stielhandgranate" % id)
		assert_true(blast.wound_radius > grenade.wound_radius, "%s: Splitter fliegen weiter" % id)
		assert_true(blast.power > grenade.power, "%s: größere Explosion" % id)
	var big := TankGuns.get_gun(&"kwk40")
	var small := TankGuns.get_gun(&"kwk39")
	assert_true(big.blast.kill_radius > small.blast.kill_radius, "7,5 cm wirkt stärker als 5 cm")
	assert_true(big.penetration > small.penetration, "7,5 cm schlägt mehr durch als 5 cm")
	assert_true(big.min_blast_range > big.blast.wound_radius, "keine Sprenggranate im eigenen Splitterbereich")


func test_tank_machine_guns_are_the_infantry_machine_guns() -> void:
	var mg34 := Weapons.get_weapon(&"mg34")
	var dp28 := Weapons.get_weapon(&"dp28")
	for kind: TankBlueprint.Kind in [TankBlueprint.Kind.PANZER_3, TankBlueprint.Kind.PANZER_4]:
		var spec := TankSpec.for_kind(kind)
		assert_true(spec.coax_weapon == mg34, "deutsches achsparalleles MG ist das MG 34 der Trupps")
		assert_true(spec.bow_weapon == mg34, "deutsches Bug-MG ist das MG 34 der Trupps")
	var t34 := TankSpec.for_kind(TankBlueprint.Kind.T34)
	assert_true(t34.coax_weapon == dp28 and t34.bow_weapon == dp28, "sowjetische Panzer-MGs sind das DP-28 der Trupps")
	assert_eq(mg34.kind, &"mg", "Waffengattung MG")
	assert_true(mg34.is_automatic, "schießt Feuerstöße")


func test_no_tank_weapon_reaches_beyond_300_meters() -> void:
	for kind in KINDS:
		var spec := TankSpec.for_kind(kind)
		assert_almost(spec.reach_of(spec.gun.weapon), 300.0, 0.01, "Kanone")
		assert_almost(spec.reach_of(spec.coax_weapon), 300.0, 0.01, "MG wird auf die Kampfentfernung des Panzers begrenzt")
	assert_almost(TankSpec.for_kind(TankBlueprint.Kind.T34).reach_of(Weapons.get_weapon(&"mp40")), 120.0, 0.01,
			"kürzere Waffen behalten ihre Reichweite")


func test_armor_side_follows_the_shot_direction() -> void:
	var hull := Basis.IDENTITY  # Panzer schaut nach −Z
	assert_eq(TankArmor.facing_of(hull, Vector3(0, 0, 1)), TankArmor.Facing.FRONT, "Schuss von vorn")
	assert_eq(TankArmor.facing_of(hull, Vector3(0, 0, -1)), TankArmor.Facing.REAR, "Schuss von hinten")
	assert_eq(TankArmor.facing_of(hull, Vector3(1, 0, 0)), TankArmor.Facing.SIDE, "Schuss von links")
	assert_eq(TankArmor.facing_of(hull, Vector3(-1, 0, 0)), TankArmor.Facing.SIDE, "Schuss von rechts")
	assert_eq(TankArmor.facing_of(hull, Vector3(0.3, -0.2, 1).normalized()), TankArmor.Facing.FRONT, "schräg von vorn oben")
	assert_eq(TankArmor.facing_of(hull, Vector3(1, 0, 0.5).normalized()), TankArmor.Facing.SIDE, "60° zur Fahrtrichtung ist Flanke")
	var turned := Basis(Vector3.UP, PI * 0.5)  # nach links gedreht: schaut nach −X
	assert_eq(TankArmor.facing_of(turned, Vector3(1, 0, 0)), TankArmor.Facing.FRONT, "gedrehter Panzer")
	assert_eq(TankArmor.facing_of(hull, Vector3.DOWN), TankArmor.Facing.SIDE, "senkrecht von oben")


func test_penetration_depends_on_the_ratio() -> void:
	assert_almost(TankArmor.penetration_chance(60.0, 60.0), 0.5, 0.001, "gleich stark: die Hälfte")
	assert_almost(TankArmor.penetration_chance(20.0, 90.0), TankArmor.MIN_CHANCE, 0.001, "viel zu schwach: fast nie")
	assert_almost(TankArmor.penetration_chance(200.0, 30.0), TankArmor.MAX_CHANCE, 0.001, "viel stärker: fast immer")
	var last := 0.0
	for penetration in range(20, 140, 10):
		var chance := TankArmor.penetration_chance(float(penetration), 70.0)
		assert_true(chance >= last, "mehr Durchschlag schadet nie (%d mm)" % penetration)
		last = chance
	assert_almost(TankArmor.penetration_chance(50.0, 0.0), TankArmor.MAX_CHANCE, 0.001, "ohne Panzerung")


func test_front_is_the_strongest_side_and_matchups_make_sense() -> void:
	for kind in KINDS:
		var spec := TankSpec.for_kind(kind)
		assert_true(spec.armor(TankArmor.Facing.FRONT) > spec.armor(TankArmor.Facing.SIDE),
				"%s: Bug stärker als Flanke" % TankBlueprint.for_kind(kind).display_name)
	var t34 := TankSpec.for_kind(TankBlueprint.Kind.T34)
	var pz3 := TankSpec.for_kind(TankBlueprint.Kind.PANZER_3)
	var pz4 := TankSpec.for_kind(TankBlueprint.Kind.PANZER_4)
	var pz3_front := TankArmor.penetration_chance(pz3.gun.penetration, t34.armor(TankArmor.Facing.FRONT))
	var pz3_side := TankArmor.penetration_chance(pz3.gun.penetration, t34.armor(TankArmor.Facing.SIDE))
	var pz4_front := TankArmor.penetration_chance(pz4.gun.penetration, t34.armor(TankArmor.Facing.FRONT))
	assert_true(pz3_front < 0.15, "die 5-cm-Kanone scheitert am Bug des T-34")
	assert_true(pz3_side > 0.4, "kommt aber durch die Flanke")
	assert_true(pz4_front > 0.5, "die lange 7,5-cm-Kanone durchschlägt den Bug des T-34 meist")
	assert_true(TankArmor.penetration_chance(t34.gun.penetration, pz4.armor(TankArmor.Facing.FRONT)) > 0.8,
			"die F-34 durchschlägt den Bug des Panzer IV")


func test_turrets_turn_at_different_speeds() -> void:
	var t34 := TankSpec.for_kind(TankBlueprint.Kind.T34)
	var pz3 := TankSpec.for_kind(TankBlueprint.Kind.PANZER_3)
	assert_true(t34.turret_speed > pz3.turret_speed, "der Turm des T-34 dreht schneller als der handgekurbelte des Panzer III")
	for kind in KINDS:
		var spec := TankSpec.for_kind(kind)
		assert_between(spec.turret_speed, 8.0, 40.0, "Turmdrehung in Grad je Sekunde")
		assert_between(spec.bow_arc, 5.0, 25.0, "Schwenkbereich des Bug-MGs")
