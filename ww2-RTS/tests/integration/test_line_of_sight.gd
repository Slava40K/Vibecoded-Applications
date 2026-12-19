extends "res://tests/framework/integration_case.gd"
## Integrationstests für LineOfSight in einer echten Physikwelt.

var los: LineOfSight


func before_each() -> void:
	await super()
	los = LineOfSight.new(sandbox.get_world_3d().direct_space_state)


func test_open_field_mutual_sight() -> void:
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 50))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -50))
	await wait_frames(3)
	assert_true(los.can_see(a, b), "A sieht B")
	assert_true(los.can_see(b, a), "B sieht A")


func test_wall_blocks_sight() -> void:
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 50))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -50))
	sandbox.add_wall(Vector3(0, 0, 0), Vector3(10, 5, 1))
	await wait_frames(3)
	assert_false(los.can_see(a, b), "Wand blockiert A→B")
	assert_false(los.can_see(b, a), "Wand blockiert B→A")


func test_trees_do_not_block_sight() -> void:
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 50))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -50))
	sandbox.add_destructible(&"trees", Vector3(0, 0, 0), Vector3(1, 8, 1))
	await wait_frames(3)
	assert_true(los.can_see(a, b), "Bäume verdecken nicht (Kugeln fangen sie zu 70 %)")


func test_target_in_cover_visible_over_own_sandbags() -> void:
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 80))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -20))
	# Seit dem Sichtsystem geht die Sichtlinie Auge zu Auge (ARCHITEKTUR „Sicht“ Punkt 1,
	# HANDOFF „Sichtsystem“), nicht mehr Auge zu Körpermitte. Die Sandsäcke sind deshalb 1,3 m
	# hoch (über der Augenhöhe 1,1 m des Hockenden), damit sie ohne Deckungspunkt verdecken.
	sandbox.add_wall(Vector3(0, 0, -18.8), Vector3(4, 1.3, 0.6), &"sandbags")  # 1,2 m vor B
	await set_stance(b, Stance.Id.CROUCH)
	await set_stance(a, Stance.Id.PRONE)
	await wait_frames(2)
	assert_false(los.can_see(a, b), "ohne Deckungspunkt: Sandsäcke verdecken den Hockenden")
	assert_false(los.can_see(b, a), "ohne Deckungspunkt: und der Hockende sieht nicht hinüber")
	var cover := sandbox.add_cover(Vector3(0, 0, -20), Vector3.BACK)
	put_in_cover(b, cover)
	await wait_frames(2)
	assert_true(los.can_see(a, b), "mit Deckungspunkt: Hindernis im 2,5-m-Umkreis wird ignoriert")
	assert_true(los.can_see(b, a), "und B sieht über seine Sandsäcke hinweg")


func test_sight_is_eye_to_eye_and_symmetric() -> void:
	# Spezifikation (ARCHITEKTUR „Sicht“ Punkt 1): Strahl vom Auge zum Auge (Kopf), also symmetrisch:
	# Wer über die Brustwehr schaut, ist auch zu sehen. Hockender (Augen 1,1 m) hinter 1,0-m-Sandsäcken,
	# Körpermitte (0,85 m) verdeckt, ohne Deckungspunkt.
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 80))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -20))
	sandbox.add_wall(Vector3(0, 0, -18.8), Vector3(4, 1.0, 0.6), &"sandbags")
	await set_stance(b, Stance.Id.CROUCH)
	await set_stance(a, Stance.Id.PRONE)
	await wait_frames(2)
	assert_true(los.can_see(a, b), "Kopf über der Brustwehr ist zu sehen")
	assert_true(los.can_see(b, a), "und sieht selbst hinüber")
	var blocked := los.trace(LineOfSight.eye_of(a), LineOfSight.aim_point_of(b))
	assert_true(blocked.is_hit, "Vorbedingung: Körpermitte liegt hinter den Sandsäcken")
	await set_stance(b, Stance.Id.PRONE)
	assert_false(los.can_see(a, b), "liegend (Augen 0,35 m) hinter den Sandsäcken unsichtbar")
	assert_false(los.can_see(b, a), "und sieht selbst nichts")


func test_visibility_between_trees_and_fences_dampen() -> void:
	# Spezifikation (ARCHITEKTUR „Sicht“ Punkt 1): Baum 50 %, Zaun 85 %, mehrere multiplizieren
	# sich, unter 10 % gesperrt; Gebäude sperren ganz.
	var from := Vector3(0, 1.6, 50)
	var to := Vector3(0, 1.6, -50)
	assert_almost(los.visibility_between(from, to, 0.0, 0.0), 1.0, 0.001, "freies Feld")
	sandbox.add_destructible(&"trees", Vector3(0, 0, 30), Vector3(1, 8, 1))
	await wait_frames(3)
	assert_almost(los.visibility_between(from, to, 0.0, 0.0), 0.5, 0.001, "ein Baum")
	sandbox.add_destructible(&"fences", Vector3(0, 0, 20), Vector3(4, 2, 0.2))
	await wait_frames(3)
	assert_almost(los.visibility_between(from, to, 0.0, 0.0), 0.5 * 0.85, 0.001, "Baum und Zaun")
	sandbox.add_destructible(&"trees", Vector3(0, 0, 10), Vector3(1, 8, 1))
	sandbox.add_destructible(&"trees", Vector3(0, 0, 0), Vector3(1, 8, 1))
	await wait_frames(3)
	assert_almost(los.visibility_between(from, to, 0.0, 0.0), 0.5 * 0.85 * 0.25, 0.001, "drei Bäume und Zaun (10,6 %)")
	sandbox.add_destructible(&"trees", Vector3(0, 0, -10), Vector3(1, 8, 1))
	await wait_frames(3)
	assert_eq(los.visibility_between(from, to, 0.0, 0.0), 0.0, "vier Bäume und Zaun (5,3 %) → gesperrt")


func test_visibility_between_wall_blocks_fully() -> void:
	var from := Vector3(0, 1.6, 50)
	var to := Vector3(0, 1.6, -50)
	sandbox.add_wall(Vector3(0, 0, 0), Vector3(10, 5, 1))
	await wait_frames(3)
	assert_eq(los.visibility_between(from, to, 0.0, 0.0), 0.0, "Gebäude sperrt ganz")
	assert_eq(los.visibility_between(to, from, 0.0, 0.0), 0.0, "in beide Richtungen")


func test_obstacle_beyond_peek_radius_still_blocks() -> void:
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 80))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -20))
	sandbox.add_wall(Vector3(0, 0, -16.0), Vector3(6, 4.0, 0.6))  # 4 m vor B
	var cover := sandbox.add_cover(Vector3(0, 0, -20), Vector3.BACK)
	put_in_cover(b, cover)
	await wait_frames(3)
	assert_false(los.can_see(a, b), "Mauer 4 m vor der Deckung blockiert weiterhin")


func test_many_obstacles_near_viewer_do_not_make_far_wall_transparent() -> void:
	# Edge-Case: trace_between überspringt Hindernisse im Deckungsradius höchstens MAX_SKIPS (4)
	# mal und meldet danach „frei“ – auch wenn weiter hinten eine Hauswand steht.
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 50))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -50))
	var cover := sandbox.add_cover(Vector3(0, 0, 50), Vector3.FORWARD)
	put_in_cover(a, cover)
	for i in 5:  # fünf dünne Bretter/Sandsackreihen direkt vor A (Graben mit Brustwehr, Pfählen …)
		sandbox.add_wall(Vector3(0, 0, 49.5 - i * 0.45), Vector3(3, 2.5, 0.1), &"sandbags")
	sandbox.add_wall(Vector3(0, 0, 0), Vector3(20, 8, 1))  # Hauswand dazwischen
	await wait_frames(3)
	assert_false(los.can_see(a, b), "Hauswand 50 m entfernt muss blockieren")


func test_eye_and_aim_heights_per_stance() -> void:
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(3, 0, 3))
	await wait_frames(30)
	for stance in [Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
		await set_stance(a, stance)
		assert_almost(LineOfSight.eye_of(a).y - a.global_position.y, LineOfSight.EYE_HEIGHT[stance], 0.001, "Augenhöhe %d" % stance)
		assert_almost(LineOfSight.aim_point_of(a).y - a.global_position.y, LineOfSight.CHEST_HEIGHT[stance], 0.001, "Zielpunkt %d" % stance)
		assert_true(LineOfSight.CHEST_HEIGHT[stance] < LineOfSight.EYE_HEIGHT[stance], "Brust unter Augen")


func test_prone_target_hidden_by_low_wall() -> void:
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 60))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -20))
	sandbox.add_wall(Vector3(0, 0, -15), Vector3(6, 0.6, 0.5), &"sandbags")
	await set_stance(b, Stance.Id.PRONE)
	await set_stance(a, Stance.Id.PRONE)
	assert_false(los.can_see(a, b), "Liegender hinter 60-cm-Mauer unsichtbar für Liegenden")
	await set_stance(b, Stance.Id.STAND)
	assert_true(los.can_see(a, b), "Stehender sichtbar")
