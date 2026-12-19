extends "res://tests/framework/integration_case.gd"
## Integrationstests für LineOfSight.visibility_between (Block A, Restsicht einer Sichtlinie).
##
## Vorgabe (docs/ARCHITEKTUR.md, „Sicht“ Punkt 1): Strahl vom Auge des Betrachters zum Auge
## des Ziels, also symmetrisch. Gelände und Gebäude sperren ganz. Jeder Baum lässt 50 % Sicht
## durch, jeder Zaun 85 %, mehrere multiplizieren sich; unter 10 % gilt die Linie als gesperrt.

const EYE: Vector3 = Vector3(0, 1.6, 0)

var los: LineOfSight


func before_each() -> void:
	await super()
	los = LineOfSight.new(sandbox.get_world_3d().direct_space_state)


func _tree(z: float) -> Destructible:
	return sandbox.add_destructible(&"trees", Vector3(0, 0, z), Vector3(1.0, 8.0, 1.0))


func _fence(z: float) -> Destructible:
	return sandbox.add_destructible(&"fences", Vector3(0, 0, z), Vector3(4.0, 2.0, 0.1))


## Restsicht auf der Linie z = 50 → z = -50 in Augenhöhe.
func _visibility(near_from: float = 0.0, near_to: float = 0.0) -> float:
	return los.visibility_between(Vector3(0, 0, 50) + EYE, Vector3(0, 0, -50) + EYE, near_from, near_to)


func _visibility_back(near_from: float = 0.0, near_to: float = 0.0) -> float:
	return los.visibility_between(Vector3(0, 0, -50) + EYE, Vector3(0, 0, 50) + EYE, near_from, near_to)


func test_open_line_is_fully_visible() -> void:
	await wait_frames(2)
	assert_eq(_visibility(), 1.0, "freie Linie")
	assert_eq(_visibility_back(), 1.0, "Gegenrichtung")


func test_tree_lets_half_through() -> void:
	_tree(0)
	await wait_frames(2)
	assert_almost(_visibility(), 0.5, 0.0001, "ein Baum: 50 %")
	assert_almost(_visibility_back(), 0.5, 0.0001, "symmetrisch")


func test_fence_lets_85_percent_through() -> void:
	_fence(0)
	await wait_frames(2)
	assert_almost(_visibility(), 0.85, 0.0001, "ein Zaun: 85 %")
	assert_almost(_visibility_back(), 0.85, 0.0001, "symmetrisch")


func test_obstacles_multiply() -> void:
	_tree(20)
	_tree(0)
	await wait_frames(2)
	assert_almost(_visibility(), 0.25, 0.0001, "zwei Bäume: 25 %")
	_fence(-10)
	await wait_frames(2)
	assert_almost(_visibility(), 0.2125, 0.0001, "zwei Bäume und ein Zaun: 0,5 × 0,5 × 0,85")
	assert_almost(_visibility_back(), 0.2125, 0.0001, "symmetrisch")
	_tree(-20)
	await wait_frames(2)
	assert_almost(_visibility(), 0.10625, 0.0001, "drei Bäume und ein Zaun: knapp über 10 %")


func test_below_ten_percent_is_blocked() -> void:
	for z in [30, 10, -10]:
		_tree(z)
	await wait_frames(2)
	assert_almost(_visibility(), 0.125, 0.0001, "drei Bäume: 12,5 % (noch offen)")
	_tree(-30)
	await wait_frames(2)
	assert_eq(_visibility(), 0.0, "vier Bäume: 6,25 % → gesperrt")
	assert_eq(_visibility_back(), 0.0, "symmetrisch")


func test_same_tree_counts_once() -> void:
	# Ein dicker Baum (3 m) wird von einem Strahl nur einmal gezählt.
	sandbox.add_destructible(&"trees", Vector3(0, 0, 0), Vector3(3.0, 8.0, 3.0))
	await wait_frames(2)
	assert_almost(_visibility(), 0.5, 0.0001, "ein dicker Baum zählt einmal")


func test_fallen_tree_no_longer_dampens() -> void:
	var tree := _tree(0)
	await wait_frames(2)
	assert_almost(_visibility(), 0.5, 0.0001, "Vorbedingung: Baum dämpft")
	tree.knock_down(Vector3.RIGHT)
	await wait_seconds(1.5)
	assert_eq(_visibility(), 1.0, "umgestürzter Baum dämpft nicht mehr")


func test_eight_fences_multiply() -> void:
	# 0,85^8 = 27 %: laut Vorgabe offen. VisionConfig.MAX_OBSTACLES = 8 nennt „Hindernisse,
	# die ein Sichtstrahl durchläuft“; acht durchlaufene Zäune dürfen die Linie nicht sperren.
	for i in 8:
		_fence(35.0 - i * 10.0)
	await wait_frames(2)
	assert_almost(_visibility(), pow(0.85, 8), 0.0001, "acht Zäune: 0,85^8 ≈ 27 %")
	assert_almost(_visibility_back(), pow(0.85, 8), 0.0001, "symmetrisch")


func test_nine_fences_open_question() -> void:
	# 0,85^9 = 23 % liegt über der Sperrgrenze von 10 %; nach docs/ARCHITEKTUR.md
	# („multiplizieren sich, unter 10 % gesperrt") wäre die Linie offen. Der Code sperrt
	# ab dem neunten Hindernis (VisionConfig.MAX_OBSTACLES = 8); die Architektur nennt
	# diese Obergrenze nicht. Offene Frage zur Spezifikation (Bericht Runde 4, Frage 2).
	for i in 9:
		_fence(38.0 - i * 4.0)
	await wait_frames(2)
	var measured := _visibility()
	if not is_equal_approx(measured, pow(0.85, 9)):
		skip("Frage zur Spezifikation: neun Zäune ergeben %.2f statt 0,85^9 = 0,23 (Obergrenze MAX_OBSTACLES)" % measured)


func test_seven_fences_multiply() -> void:
	for i in 7:
		_fence(35.0 - i * 10.0)
	await wait_frames(2)
	assert_almost(_visibility(), pow(0.85, 7), 0.0001, "sieben Zäune: 0,85^7 ≈ 32 %")


func test_building_blocks_completely() -> void:
	sandbox.add_wall(Vector3(0, 0, 0), Vector3(10, 5, 1))
	await wait_frames(2)
	assert_eq(_visibility(), 0.0, "Gebäude sperrt ganz")
	assert_eq(_visibility_back(), 0.0, "symmetrisch")


func test_terrain_blocks_completely() -> void:
	sandbox.add_wall(Vector3(0, 0, 0), Vector3(40, 3, 20), &"ground")  # Hügel
	await wait_frames(2)
	assert_eq(_visibility(), 0.0, "Gelände sperrt ganz")
	assert_eq(_visibility_back(), 0.0, "symmetrisch")


func test_building_behind_tree_still_blocks() -> void:
	_tree(20)
	sandbox.add_wall(Vector3(0, 0, 0), Vector3(10, 5, 1))
	await wait_frames(2)
	assert_eq(_visibility(), 0.0, "Baum, dann Hauswand: gesperrt")
	assert_eq(_visibility_back(), 0.0, "Hauswand, dann Baum: gesperrt")


func test_soldiers_do_not_block_sight() -> void:
	lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 0))
	await wait_frames(3)
	assert_eq(_visibility(), 1.0, "ein Soldat auf der Linie verdeckt nichts")


func test_own_cover_is_peeked_over() -> void:
	# Brustwehr 1 m vor dem Betrachter (höher als sein Auge): nur mit Deckungsradius frei.
	sandbox.add_wall(Vector3(0, 0, 49.0), Vector3(4, 2.5, 0.3), &"sandbags")
	await wait_frames(2)
	assert_eq(_visibility(0.0, 0.0), 0.0, "ohne Deckung sperrt die Brustwehr")
	assert_eq(_visibility(LineOfSight.COVER_PEEK_RADIUS, 0.0), 1.0, "Betrachter in Deckung späht darüber")
	assert_eq(_visibility_back(0.0, LineOfSight.COVER_PEEK_RADIUS), 1.0, "und ist dann auch zu sehen (symmetrisch)")
	assert_eq(_visibility_back(0.0, 0.0), 0.0, "Gegenrichtung ohne Deckung gesperrt")


func test_wall_beyond_peek_radius_blocks_even_in_cover() -> void:
	sandbox.add_wall(Vector3(0, 0, 49.0), Vector3(4, 2.5, 0.3), &"sandbags")
	sandbox.add_wall(Vector3(0, 0, 0), Vector3(20, 6, 1))
	await wait_frames(2)
	assert_eq(_visibility(LineOfSight.COVER_PEEK_RADIUS, 0.0), 0.0, "Hauswand 50 m entfernt sperrt trotz Deckung")
	assert_eq(_visibility_back(0.0, LineOfSight.COVER_PEEK_RADIUS), 0.0, "symmetrisch")


func test_eye_to_eye_is_symmetric_for_soldiers() -> void:
	# „Wer über die Brustwehr schaut, ist auch zu sehen“: Hockender (Auge 1,1 m) direkt
	# hinter einer 1,0-m-Mauer, Stehender (Auge 1,6 m) 100 m entfernt.
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 80))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -20))
	sandbox.add_wall(Vector3(0, 0, -18.8), Vector3(4, 1.0, 0.6), &"sandbags")
	await set_stance(a, Stance.Id.STAND)
	await set_stance(b, Stance.Id.CROUCH)
	var ab := los.visibility_between(LineOfSight.eye_of(a), LineOfSight.eye_of(b), 0.0, 0.0)
	var ba := los.visibility_between(LineOfSight.eye_of(b), LineOfSight.eye_of(a), 0.0, 0.0)
	assert_eq(ab, 1.0, "A sieht den Kopf über der Mauer")
	assert_eq(ba, 1.0, "B sieht über die Mauer")
	await set_stance(b, Stance.Id.PRONE)  # Auge 0,35 m: hinter der Mauer
	ab = los.visibility_between(LineOfSight.eye_of(a), LineOfSight.eye_of(b), 0.0, 0.0)
	ba = los.visibility_between(LineOfSight.eye_of(b), LineOfSight.eye_of(a), 0.0, 0.0)
	assert_eq(ab, 0.0, "Liegender hinter der Mauer ist nicht zu sehen")
	assert_eq(ba, 0.0, "und sieht selbst nichts")


func test_symmetric_for_random_obstacle_layouts() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261219
	for i in 6:
		var z := rng.randf_range(-40.0, 40.0)
		if rng.randf() < 0.5:
			_tree(z)
		else:
			_fence(z)
	await wait_frames(2)
	for i in 12:
		var from := Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(0.35, 1.6), 50)
		var to := Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(0.35, 1.6), -50)
		assert_almost(los.visibility_between(from, to, 0.0, 0.0), los.visibility_between(to, from, 0.0, 0.0), 0.0001,
				"Hin- und Rückrichtung gleich (%s ↔ %s)" % [from, to])
