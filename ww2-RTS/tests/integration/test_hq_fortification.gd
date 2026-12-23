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
	assert_eq(fort.get_sandbag_body().get_child_count(), solid.size() + 2 * FieldHQLayout.AT_GUN_POSITIONS.size(), "ein Kasten je massivem Wall, dazu je Geschützstand Standfläche und Rampe")
	# Haus: Mauer sperrt, Fenster und Tür sind offen, das Dach hat keinen Körper.
	assert_false(_clear(Vector3(-4, 1.4, -14), Vector3(-4, 1.4, 0)), "Hauswand zwischen den Fenstern sperrt")
	assert_true(_clear(Vector3(-2, 1.4, -8), Vector3(-2, 1.4, 0)), "durch ein Fenster der Vorderwand sieht man hinein")
	assert_false(_clear(Vector3(-2, 0.5, -5), Vector3(-2, 0.5, 0)), "unter dem Fenster die Brüstung")
	assert_true(_clear(Vector3(15, 1.0, 0), Vector3(11, 1.0, 0)), "die Tür am Ostgiebel ist offen")
	assert_false(_clear(Vector3(-15, 1.0, 0), Vector3(-11, 1.0, 0)), "der Westgiebel hat keine Tür")
	assert_true(_clear(Vector3(FieldHQLayout.roof_opening(0).get_center().x, 4.2, -1.5), Vector3(-5, 4.2, -40)), "aus der Dachöffnung freie Sicht nach vorn")
	assert_false(_clear(Vector3(0, 4.0, 0), Vector3(0, 1.0, 0)), "der Dachboden trennt Dachstuhl und Erdgeschoss")
	# Wälle: brusthoch an den Seiten, halb so hoch vorn, Eingang hinten.
	assert_false(_clear(Vector3(-24, 1.2, 10), Vector3(-18, 1.2, 10)), "der Westwall sperrt in 1,2 m Höhe")
	assert_true(_clear(Vector3(-24, 1.7, 10), Vector3(-18, 1.7, 10)), "über den brusthohen Wall sieht man hinweg")
	assert_false(_clear(Vector3(0, 0.6, -19), Vector3(0, 0.6, -10)), "der Vorderwall sperrt in 0,6 m Höhe")
	assert_true(_clear(Vector3(0, 1.2, -19), Vector3(0, 1.2, -10)), "in 1,2 m Höhe ist er schon überschaut (halb so hoch)")
	assert_true(_clear(Vector3(0, 1.0, 22), Vector3(0, 1.0, 15.5)), "der Eingang hinten ist offen")
	assert_false(_clear(Vector3(0, 1.0, 22), Vector3(0, 1.0, 12.5)), "dahinter fängt der Splitterwall den Blick")
	assert_false(_clear(Vector3(8, 1.0, 19), Vector3(8, 1.0, 15.5)), "neben dem Eingang ist die Rückseite zu")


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
	assert_eq(fort.get_cover(&"Side5").cover_type, CoverPoint.CoverType.HIGH, "hinter dem brusthohen Wall steht man")
	assert_eq(fort.get_cover(&"Front0").cover_type, CoverPoint.CoverType.LOW, "hinter dem niedrigen Wall hockt man")
	var window := fort.get_cover(&"Window0")
	assert_not_null(window, "Fensterplätze im Haus")
	assert_eq(window.cover_type, CoverPoint.CoverType.WINDOW, "Fenster")
	assert_true(absf(hq.to_local(window.global_position).z) < FieldHQLayout.HOUSE_HALF_WIDTH, "im Haus")
	for section in FieldHQLayout.SECTIONS:
		assert_eq(fort.get_section_covers(section).size(), 4, "vier Plätze der Abteilung %d" % section)
	for i in fort.get_at_guns().size():
		assert_eq(fort.get_cover(StringName("Gun%dCrew0" % i)), fort.get_at_guns()[i].get_crew_posts()[0], "die Plätze der Bedienung gehören zum Geschütz %d" % i)


func test_each_faction_gets_its_own_gun_facing_the_enemy() -> void:
	var german := _fortify(_hq(GERMAN, Vector3(0, 0, 100)), &"").get_fortification()
	var soviet := _fortify(_hq(SOVIET, Vector3(0, 0, -100), 180.0), &"").get_fortification()
	await wait_frames(2)
	assert_eq(german.get_at_guns().size(), 2, "zwei Geschütze")
	assert_eq(soviet.get_at_guns().size(), 2, "auf beiden Seiten")
	for gun in german.get_at_guns():
		assert_eq(gun.kind, AtGunBlueprint.Kind.PAK40, "deutsches Feldquartier: Pak 40")
		assert_eq(gun.get_faction(), GERMAN, "Partei des Geschützes")
		assert_true(gun.get_visual().get_muzzle_direction().is_equal_approx(Vector3.FORWARD), "die Pak im Süden schaut nach Norden")
		assert_false(gun.is_manned(), "ohne Besatzung ist die Pak verwaist")
	for gun in soviet.get_at_guns():
		assert_eq(gun.kind, AtGunBlueprint.Kind.ZIS3, "sowjetisches Feldquartier: ZiS-3")
		assert_eq(gun.get_faction(), SOVIET, "Partei des Geschützes")
		assert_true(gun.get_visual().get_muzzle_direction().is_equal_approx(Vector3.BACK), "die ZiS-3 im Norden schaut nach Süden")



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
	assert_eq(total, 24, "24 Mann")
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
		if String(post.name).begins_with("Roof"):
			assert_between(holder.global_position.y, FieldHQLayout.ATTIC_HEIGHT - 0.1, FieldHQLayout.ATTIC_HEIGHT + 0.3,
					"%s: steht auf dem Dachboden und fällt nicht durch" % post.name)
		else:
			assert_between(holder.global_position.y - post.position.y, -0.1, 0.3, "%s: steht am Boden bzw. auf dem Geschützstand" % post.name)
	for gun in fort.get_at_guns():
		assert_true(gun.is_manned(), "%s ist bedient" % gun.name)
		assert_eq(gun.get_crew().get_strength(), 2, "von zwei Mann")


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
	var guns := builder.get_fortification().get_at_guns()
	var tank := Tank.create(TankBlueprint.Kind.T34, 0)
	tank.position = Vector3(8, 0, -40)
	tank.rotation.y = PI
	tank.hold_fire = true
	sandbox.add_child(tank)
	# Welches der beiden Geschütze zuerst schießt, ist Zufall; danach kann der Panzer schon zerstört sein.
	var shots := guns.map(func(gun: AntiTankGun) -> Dictionary: return watch(gun.shell_fired))
	var fired := func() -> Array: return shots.filter(func(shot: Dictionary) -> bool: return shot["count"] > 0)
	assert_true(await wait_until(func() -> bool: return not fired.call().is_empty(), 10.0), "eine Pak des Feldquartiers feuert auf den Panzer")
	if fired.call().is_empty():
		return
	var impact: Vector3 = fired.call()[0]["args"][0][0]
	assert_true(impact.z < hq.global_position.z - FieldHQLayout.RING.y - 2.0, "die Granate verlässt die eigene Stellung (Einschlag bei z = %.1f)" % impact.z)


func test_gun_turns_to_the_rear_and_its_crew_walks_along() -> void:
	var hq := _hq(GERMAN)
	var fort := _fortify(hq).get_fortification()
	await wait_frames(5)
	var tank := Tank.create(TankBlueprint.Kind.T34, 0)
	tank.position = Vector3(-20, 0, 70)
	tank.hold_fire = true
	sandbox.add_child(tank)
	var gun := fort.get_at_guns()[0]
	var shots := watch(gun.shell_fired)
	assert_true(await wait_until(func() -> bool: return shots["count"] > 0, 25.0), "die Pak dreht sich um und feuert nach hinten")
	assert_true(gun.get_visual().get_muzzle_direction().z > 0.9, "das Rohr zeigt nach hinten")
	await wait_seconds(1.5)
	assert_true(gun.is_manned(), "das Geschütz blieb bedient")
	for post in gun.get_crew_posts():
		var holder: Soldier = null
		for soldier in gun.get_crew().members():
			if post.is_held_by(soldier):
				holder = soldier
		assert_not_null(holder, "%s ist noch besetzt" % post.name)
		if holder:
			assert_true(holder.global_position.distance_to(post.global_position) < 0.5, "der Kanonier ist mitgelaufen")


func test_wire_stops_soldiers_but_not_bullets_and_views() -> void:
	var hq := _hq(GERMAN)
	_fortify(hq, &"")
	await wait_frames(3)
	var space := sandbox.get_world_3d().direct_space_state
	assert_true(_clear(Vector3(9.5, 1.1, -26), Vector3(9.5, 1.1, -19.5)), "ein hockender Schütze sieht über den Draht")
	var body := PhysicsRayQueryParameters3D.create(Vector3(9.5, Soldier.MAX_STEP_HEIGHT + 0.05, -26), Vector3(9.5, Soldier.MAX_STEP_HEIGHT + 0.05, -19.5), PhysicsLayers.SOLDIER_COLLISION)
	var wire := space.intersect_ray(body).get("collider") as BarbedWire
	assert_not_null(wire, "der Draht ist zu hoch zum Übersteigen")
	assert_true(space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, 0.55, 26), Vector3(0, 0.55, 18), PhysicsLayers.SOLDIER_COLLISION)).is_empty(), "am Eingang ist eine Lücke")
	if wire == null:
		return
	assert_false(wire.can_be_trampled(), "Soldaten drücken ihn nicht um")
	for i in 50:
		wire.take_bullet(Vector3.BACK)
	assert_false(wire.is_destroyed, "Kugeln zerstören ihn nicht")


func test_tank_rolls_down_the_wire() -> void:
	var hq := _hq(GERMAN)
	_fortify(hq, &"")
	var tank := Tank.create(TankBlueprint.Kind.PANZER_4, 0)
	tank.position = Vector3(0, 0, -32)
	tank.rotation.y = PI
	sandbox.add_child(tank)
	await wait_frames(5)
	tank.order_move(Vector3(0, 0, -20.5))
	var flat := func() -> int:
		return get_tree().get_nodes_in_group(&"fences").filter(func(node: Node) -> bool: return node is BarbedWire and (node as BarbedWire).is_destroyed).size()
	assert_true(await wait_until(func() -> bool: return flat.call() > 0, 15.0), "der Panzer walzt den Draht nieder")
	assert_true(flat.call() <= 3, "nur dort, wo er fährt")


func test_roof_nest_sees_over_the_own_walls() -> void:
	var hq := _hq(GERMAN)
	var builder := _fortify(hq)
	await wait_seconds(0.5)
	var roof_mg: Soldier = null
	var cover := builder.get_fortification().get_cover(&"Roof0Mg")
	for soldier in builder.get_garrison()[4].alive_soldiers():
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
