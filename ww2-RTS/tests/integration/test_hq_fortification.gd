extends "res://tests/framework/integration_case.gd"
## Befestigtes Feldquartier in der Testwelt: Körper von Haus und Wällen,
## Deckungsplätze, Panzerabwehrkanone ([HQFortification]) und die Besatzung
## auf ihren Plätzen ([HQDefenseBuilder]).
## Spezifikation: konzepte/field_hq.md, Abschnitt 11, und PANZERABWEHRKANONE.md.

const GERMAN := Faction.Id.GERMAN
const SOVIET := Faction.Id.SOVIET


func get_timeout_seconds() -> float:
	return 90.0


## Feldquartier von [param faction] an [param position]; es schaut nach −Z,
## [param yaw_degrees] dreht es nach links.
func _hq(faction: Faction.Id = GERMAN, position: Vector3 = Vector3.ZERO, yaw_degrees: float = 0.0) -> FieldHQ:
	var hq := FieldHQ.new()
	hq.faction = faction
	sandbox.add_child(hq)
	hq.global_position = position
	hq.rotation.y = deg_to_rad(yaw_degrees)
	return hq


## Baut die Befestigung von [param hq] mit Besatzung und liefert den Builder.
func _fortify(hq: FieldHQ, garrison_type: StringName = &"mg") -> HQDefenseBuilder:
	var builder := HQDefenseBuilder.new().for_headquarters(hq).facing(-hq.global_basis.z) \
			.with_fortification(sandbox).with_garrison(garrison_type)
	builder.build(sandbox)
	for squad in builder.get_garrison():
		squad.execute_fire_mode(true)  # Feuer halten: nur die Aufstellung zählt
	return builder


## Liefert, ob eine Sichtlinie von [param from] nach [param to] frei ist.
func _clear(from: Vector3, to: Vector3) -> bool:
	return not LineOfSight.new(sandbox.get_world_3d().direct_space_state).trace(from, to).is_hit


func test_fortification_has_bodies_for_house_and_walls() -> void:
	var hq := _hq()
	var fort := _fortify(hq, &"").get_fortification()
	await wait_frames(3)
	assert_not_null(fort, "Befestigung gebaut")
	assert_true(fort.is_in_group(HQFortification.GROUP), "in der Gruppe der Befestigungen")
	assert_eq(fort.get_parent(), sandbox, "unter dem angegebenen Knoten (im Spiel: die Wegfindung)")
	assert_true(fort.global_transform.is_equal_approx(hq.global_transform), "ausgerichtet wie das Feldquartier")
	assert_eq(fort.get_house_body().collision_layer, PhysicsLayers.WORLD, "Haus sperrt")
	assert_eq(Surface.of(fort.get_house_body()), Surface.STONE, "Mauerwerk")
	assert_false(fort.get_house_body().is_in_group(&"buildings"), "kein Haus zum Besetzen über die Oberfläche")
	assert_eq(fort.get_sandbag_body().collision_layer, PhysicsLayers.WORLD, "Wälle sperren")
	assert_eq(Surface.of(fort.get_sandbag_body()), Surface.EARTH, "Sandsäcke: Erde")
	var solid := FieldHQLayout.walls().filter(func(wall: FieldHQLayout.Wall) -> bool: return wall.solid)
	assert_eq(fort.get_sandbag_body().get_child_count(), solid.size(), "ein Kasten je massivem Wall")
	# Haus: Mauer sperrt, Fenster und Tür sind offen, das Dach hat keinen Körper.
	assert_false(_clear(Vector3(-4, 1.4, -12), Vector3(-4, 1.4, 0)), "Hauswand zwischen den Fenstern sperrt")
	assert_true(_clear(Vector3(-2, 1.4, -5), Vector3(-2, 1.4, 0)), "durch ein Fenster der Vorderwand sieht man hinein")
	assert_false(_clear(Vector3(-2, 0.5, -5), Vector3(-2, 0.5, 0)), "unter dem Fenster die Brüstung")
	assert_true(_clear(Vector3(11, 1.0, 0), Vector3(5, 1.0, 0)), "die Tür am Ostgiebel ist offen")
	assert_false(_clear(Vector3(-11, 1.0, 0), Vector3(-5, 1.0, 0)), "der Westgiebel hat keine Tür")
	assert_true(_clear(Vector3(0, 4.2, -1.5), Vector3(0, 4.2, -40)), "aus der Dachöffnung freie Sicht nach vorn")
	assert_false(_clear(Vector3(0, 4.0, 0), Vector3(0, 1.0, 0)), "der Dachboden trennt Dachstuhl und Erdgeschoss")
	# Wälle: brusthoch an den Seiten, halb so hoch vorn, Eingang hinten.
	assert_false(_clear(Vector3(-20, 1.2, 4), Vector3(-10, 1.2, 4)), "der Westwall sperrt in 1,2 m Höhe")
	assert_true(_clear(Vector3(-20, 1.7, 4), Vector3(-10, 1.7, 4)), "über den brusthohen Wall sieht man hinweg")
	assert_false(_clear(Vector3(0, 0.6, -14), Vector3(0, 0.6, -6)), "der Vorderwall sperrt in 0,6 m Höhe")
	assert_true(_clear(Vector3(0, 1.2, -14), Vector3(0, 1.2, -6)), "in 1,2 m Höhe ist er schon überschaut (halb so hoch)")
	assert_true(_clear(Vector3(0, 1.0, 14), Vector3(0, 1.0, 7.5)), "der Eingang hinten ist offen")
	assert_false(_clear(Vector3(0, 1.0, 14), Vector3(0, 1.0, 4.5)), "dahinter fängt der Splitterwall den Blick")
	assert_false(_clear(Vector3(8, 1.0, 14), Vector3(8, 1.0, 7.5)), "neben dem Eingang ist die Rückseite zu")


func test_fortification_offers_cover_at_posts_walls_and_windows() -> void:
	var hq := _hq(GERMAN, Vector3(30, 0, 20), 180.0)
	var fort := _fortify(hq, &"").get_fortification()
	await wait_frames(2)
	for post in FieldHQLayout.posts() + FieldHQLayout.cover_spots():
		var cover := fort.get_cover(post.name)
		assert_not_null(cover, "Deckungsplatz %s" % post.name)
		if cover == null:
			continue
		assert_true(cover.is_in_group(&"cover_points"), "%s ist für Trupps auffindbar" % post.name)
		assert_true(cover.global_position.distance_to(hq.to_global(post.position)) < 0.05, "%s liegt wie im Grundriss (mit dem Feldquartier gedreht)" % post.name)
		assert_true(cover.get_facing().is_equal_approx(hq.global_basis * post.facing), "%s schützt in die richtige Richtung" % post.name)
		assert_true(hq.contains(cover.global_position), "%s liegt im Einnahmebereich" % post.name)
	assert_eq(fort.get_cover(&"Side4").cover_type, CoverPoint.CoverType.HIGH, "hinter dem brusthohen Wall steht man")
	assert_eq(fort.get_cover(&"Front0").cover_type, CoverPoint.CoverType.LOW, "hinter dem niedrigen Wall hockt man")
	var window := fort.get_cover(&"Window0")
	assert_not_null(window, "Fensterplätze im Haus")
	assert_eq(window.cover_type, CoverPoint.CoverType.WINDOW, "Fenster")
	assert_true(absf(hq.to_local(window.global_position).z) < FieldHQLayout.HOUSE_HALF_WIDTH, "im Haus")
	assert_eq(fort.get_section_covers(0).size(), 4, "vier Plätze der ersten Abteilung")
	assert_eq(fort.get_section_covers(1).size(), 4, "vier Plätze der zweiten Abteilung")
	assert_eq(fort.get_cover(&"GunCrew0"), fort.get_at_gun().get_crew_posts()[0], "die Plätze der Bedienung gehören zum Geschütz")


func test_each_faction_gets_its_own_gun_facing_the_enemy() -> void:
	var german := _fortify(_hq(GERMAN, Vector3(0, 0, 100)), &"").get_fortification()
	var soviet := _fortify(_hq(SOVIET, Vector3(0, 0, -100), 180.0), &"").get_fortification()
	await wait_frames(2)
	assert_eq(german.get_at_gun().kind, AtGunBlueprint.Kind.PAK40, "deutsches Feldquartier: Pak 40")
	assert_eq(soviet.get_at_gun().kind, AtGunBlueprint.Kind.ZIS3, "sowjetisches Feldquartier: ZiS-3")
	assert_eq(german.get_at_gun().get_faction(), GERMAN, "Partei des Geschützes")
	assert_eq(soviet.get_at_gun().get_faction(), SOVIET, "Partei des Geschützes")
	assert_true(german.get_at_gun().get_visual().get_muzzle_direction().is_equal_approx(Vector3.FORWARD), "die Pak im Süden schaut nach Norden")
	assert_true(soviet.get_at_gun().get_visual().get_muzzle_direction().is_equal_approx(Vector3.BACK), "die ZiS-3 im Norden schaut nach Süden")
	assert_false(german.get_at_gun().is_manned(), "ohne Besatzung ist die Pak verwaist")


func test_garrison_mans_nests_gun_and_breastwork() -> void:
	var hq := _hq(SOVIET, Vector3(-20, 0, -40), 180.0)
	var builder := _fortify(hq)
	var fort := builder.get_fortification()
	var garrison := builder.get_garrison()
	assert_eq(garrison.size(), FieldHQLayout.SECTIONS, "je Abteilung ein Trupp")
	assert_eq(garrison[0].get_display_name(), HQDefenseBuilder.GARRISON_NAME, "Name der ersten Abteilung")
	var total := 0
	for squad in garrison:
		assert_true(squad.is_garrison(), "feste Besatzung")
		assert_false(squad.is_player_controlled(), "nicht steuerbar")
		assert_eq(squad.get_faction(), SOVIET, "Partei des Feldquartiers")
		assert_eq(squad.get_type_id(), &"mg", "MG-Trupp")
		total += squad.get_alive_strength()
	assert_eq(total, 8, "acht Mann")
	await wait_seconds(1.0)
	for post in FieldHQLayout.posts():
		var cover := fort.get_cover(post.name)
		var holder: Soldier = null
		for squad in garrison:
			for soldier in squad.alive_soldiers():
				if cover.is_held_by(soldier):
					holder = soldier
		assert_not_null(holder, "Platz %s ist besetzt" % post.name)
		if holder == null:
			continue
		var flat := Vector2(holder.global_position.x - cover.global_position.x, holder.global_position.z - cover.global_position.z)
		assert_true(flat.length() < 0.6, "%s: der Soldat steht am Platz (%.2f m)" % [post.name, flat.length()])
		assert_eq(holder.get_squad(), garrison[post.section], "%s: Soldat der Abteilung %d" % [post.name, post.section])
		assert_eq(holder.get_weapon().kind == &"mg", post.role == FieldHQLayout.Role.MACHINE_GUN, "%s: MG-Schütze genau auf dem MG-Platz" % post.name)
		assert_true(hq.contains(holder.global_position), "%s: im Einnahmebereich" % post.name)
		if String(post.name).begins_with("RoofNest"):
			assert_between(holder.global_position.y, FieldHQLayout.ATTIC_HEIGHT - 0.1, FieldHQLayout.ATTIC_HEIGHT + 0.3,
					"%s: steht auf dem Dachboden und fällt nicht durch" % post.name)
		else:
			assert_between(holder.global_position.y, -0.1, 0.3, "%s: steht am Boden" % post.name)
	assert_true(fort.get_at_gun().is_manned(), "die Panzerabwehrkanone ist bedient")
	assert_eq(fort.get_at_gun().get_crew().get_strength(), 2, "von zwei Mann")


func test_garrison_stays_at_its_posts() -> void:
	var hq := _hq(GERMAN)
	var builder := _fortify(hq)
	await wait_seconds(0.5)
	var before: Dictionary = {}
	for squad in builder.get_garrison():
		for soldier in squad.alive_soldiers():
			before[soldier] = soldier.global_position
	await wait_seconds(4.0)
	for soldier: Soldier in before:
		assert_true(soldier.global_position.distance_to(before[soldier]) < 0.4, "%s bleibt an seinem Platz" % soldier.name)


func test_fortified_headquarters_stops_a_tank_from_the_front() -> void:
	var hq := _hq(GERMAN, Vector3(0, 0, 60))
	var builder := _fortify(hq)
	var gun := builder.get_fortification().get_at_gun()
	var tank := Tank.create(TankBlueprint.Kind.T34, 0)
	tank.position = Vector3(8, 0, -40)
	tank.rotation.y = PI
	tank.hold_fire = true
	sandbox.add_child(tank)
	var shots := watch(gun.shell_fired)
	assert_true(await wait_until(func() -> bool: return shots["count"] > 0, 10.0), "die Pak des Feldquartiers feuert auf den Panzer")
	assert_eq(gun.get_target(), tank, "Ziel ist der Panzer")
	var impact: Vector3 = shots["args"][0][0]
	assert_true(impact.z < hq.global_position.z - FieldHQLayout.RING.y - 2.0, "die Granate verlässt die eigene Stellung (Einschlag bei z = %.1f)" % impact.z)


func test_roof_nest_sees_over_the_own_walls() -> void:
	var hq := _hq(GERMAN)
	var builder := _fortify(hq)
	await wait_seconds(0.5)
	var roof_mg: Soldier = null
	var cover := builder.get_fortification().get_cover(&"RoofNestMg")
	for soldier in builder.get_garrison()[1].alive_soldiers():
		if cover.is_held_by(soldier):
			roof_mg = soldier
	assert_not_null(roof_mg, "MG-Schütze im Dachnest")
	if roof_mg == null:
		return
	assert_eq(roof_mg.get_weapon().kind, &"mg", "mit dem MG")
	var enemy := lone_soldier(SOVIET, Vector3(0, 0, -70), Vector3.BACK)
	await wait_frames(3)
	var los := LineOfSight.new(sandbox.get_world_3d().direct_space_state)
	assert_true(los.can_see(roof_mg, enemy), "aus dem Dach freie Sicht ins Vorfeld")
	assert_true(los.can_see(enemy, roof_mg), "und er ist von dort zu sehen (kein unverwundbares Nest)")


func test_builder_without_fortification_keeps_the_simple_garrison() -> void:
	var hq := _hq(GERMAN)
	var builder := HQDefenseBuilder.new().for_headquarters(hq).facing(Vector3.FORWARD).with_fortification(null).with_garrison(&"mg")
	var first := builder.build(sandbox)
	assert_not_null(first, "Besatzung auch ohne Befestigung")
	assert_null(builder.get_fortification(), "keine Befestigung")
	assert_eq(builder.get_garrison().size(), 1, "ein Trupp")
	assert_eq(get_tree().get_nodes_in_group(HQFortification.GROUP).size(), 0, "nichts gebaut")
