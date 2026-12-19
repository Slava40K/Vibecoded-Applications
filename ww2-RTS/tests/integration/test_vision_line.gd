extends "res://tests/integration/qa_scene_case.gd"
## Integrationstests für LineOfSight.visibility_between (Restsicht einer Sichtlinie).
##
## Spezifikation (docs/ARCHITEKTUR.md, „Sicht“ Punkt 1; HANDOFF.md „Sichtsystem“):
## Gelände und Gebäude (Kollisionsebene 1) sperren ganz. Jeder Baum lässt 50 % Sicht
## durch, jeder Zaun 85 %, mehrere multiplizieren sich; unter 10 % gilt die Linie als
## gesperrt. Soldaten sperren nicht. Hindernisse im Deckungsradius der Endpunkte werden
## übersprungen.

## Augenhöhe stehend.
const EYE: Vector3 = Vector3(0, 1.6, 0)
const FROM: Vector3 = Vector3(0, 1.6, 100)
const TO: Vector3 = Vector3(0, 1.6, 0)
const TREE_SIZE: Vector3 = Vector3(0.5, 6.0, 0.5)
const FENCE_SIZE: Vector3 = Vector3(4.0, 2.0, 0.2)

var los: LineOfSight


func before_each() -> void:
	await super()
	los = LineOfSight.new(sandbox.get_world_3d().direct_space_state)


func _tree(z: float) -> Destructible:
	return sandbox.add_destructible(&"trees", Vector3(0, 0, z), TREE_SIZE)


func _fence(z: float) -> Destructible:
	return sandbox.add_destructible(&"fences", Vector3(0, 0, z), FENCE_SIZE)


func _visibility() -> float:
	return los.visibility_between(FROM, TO, 0.0, 0.0)


# ---------------------------------------------------------------- frei und gesperrt

func test_free_line_is_fully_visible() -> void:
	await wait_frames(2)
	assert_eq(_visibility(), 1.0, "freie Linie")


func test_building_blocks_completely() -> void:
	sandbox.add_wall(Vector3(0, 0, 50), Vector3(8, 5, 1))
	await wait_frames(2)
	assert_eq(_visibility(), 0.0, "Gebäude sperrt ganz")


func test_terrain_blocks_completely() -> void:
	# Hügel als Kollision auf Ebene 1 (Gruppe ground), wie das Gelände der Karte.
	sandbox.add_wall(Vector3(0, 0, 50), Vector3(40, 3, 20), &"ground")
	await wait_frames(2)
	assert_eq(_visibility(), 0.0, "Gelände sperrt ganz")
	assert_eq(los.visibility_between(FROM, Vector3(0, -1.0, 0), 0.0, 0.0), 0.0, "Punkt unter dem Boden ist nicht zu sehen")


func test_low_wall_only_blocks_below_its_top() -> void:
	sandbox.add_wall(Vector3(0, 0, 50), Vector3(8, 1.0, 0.5))
	await wait_frames(2)
	assert_eq(_visibility(), 1.0, "Stehende sehen über eine 1 m hohe Mauer")
	var prone_a := Vector3(0, 0.35, 100)
	var prone_b := Vector3(0, 0.35, 0)
	assert_eq(los.visibility_between(prone_a, prone_b, 0.0, 0.0), 0.0, "Liegende sehen nicht hindurch")


func test_soldiers_do_not_block() -> void:
	var between := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 50))
	await wait_frames(2)
	assert_almost(between.global_position, Vector3(0, 0, 50), 0.1, "Vorbedingung: Soldat steht auf der Linie")
	assert_eq(_visibility(), 1.0, "Soldaten versperren die Sicht nicht")


# ---------------------------------------------------------------- Bäume und Zäune

func test_one_tree_halves_visibility() -> void:
	_tree(50)
	await wait_frames(2)
	assert_almost(_visibility(), 0.5, 0.0001, "ein Baum: 50 %")


func test_one_fence_leaves_85_percent() -> void:
	_fence(50)
	await wait_frames(2)
	assert_almost(_visibility(), 0.85, 0.0001, "ein Zaun: 85 %")


func test_obstacles_multiply() -> void:
	_tree(30)
	_tree(60)
	await wait_frames(2)
	assert_almost(_visibility(), 0.25, 0.0001, "zwei Bäume: 25 %")
	_fence(45)
	await wait_frames(2)
	assert_almost(_visibility(), 0.2125, 0.0001, "zwei Bäume und ein Zaun: 21,25 %")
	_tree(80)
	await wait_frames(2)
	assert_almost(_visibility(), 0.10625, 0.0001, "drei Bäume und ein Zaun: 10,6 % (noch offen)")


func test_below_ten_percent_counts_as_blocked() -> void:
	for z: float in [20.0, 40.0, 60.0]:
		_tree(z)
	await wait_frames(2)
	assert_almost(_visibility(), 0.125, 0.0001, "drei Bäume: 12,5 %")
	_tree(80)
	await wait_frames(2)
	assert_eq(_visibility(), 0.0, "vier Bäume (6,25 %) sperren")


func test_seven_fences_still_transparent() -> void:
	for i in 7:
		_fence(20.0 + i * 10.0)
	await wait_frames(2)
	assert_almost(_visibility(), pow(0.85, 7), 0.0001, "sieben Zäune: 32 %")


func test_eight_fences_multiply_like_any_other_number() -> void:
	# 0,85^8 = 27 % liegt über der Sperrgrenze von 10 %; VisionConfig.MAX_OBSTACLES = 8 ist die
	# „Höchstzahl Hindernisse, die ein Sichtstrahl durchläuft“ – acht müssen also noch gehen.
	for i in 8:
		_fence(15.0 + i * 10.0)
	await wait_frames(2)
	assert_almost(_visibility(), pow(0.85, 8), 0.0001, "acht Zäune: 27 % (über der Sperrgrenze von 10 %)")


func test_building_behind_tree_still_blocks() -> void:
	_tree(70)
	sandbox.add_wall(Vector3(0, 0, 30), Vector3(8, 5, 1))
	await wait_frames(2)
	assert_eq(_visibility(), 0.0, "Baum davor ändert nichts: Gebäude sperrt")


func test_fallen_tree_no_longer_dampens() -> void:
	var tree := _tree(50)
	await wait_frames(2)
	assert_almost(_visibility(), 0.5, 0.0001, "Vorbedingung: Baum dämpft")
	tree.knock_down(Vector3.RIGHT)
	await wait_frames(3)
	assert_eq(_visibility(), 1.0, "umgestürzter Baum dämpft nicht mehr")


func test_visibility_is_symmetric() -> void:
	_tree(20)
	_fence(55)
	_tree(90)
	await wait_frames(2)
	var forth := los.visibility_between(FROM, TO, 0.0, 0.0)
	var back := los.visibility_between(TO, FROM, 0.0, 0.0)
	assert_almost(forth, 0.2125, 0.0001, "hin")
	assert_almost(back, forth, 0.0001, "zurück gleich (Auge zu Auge)")


func test_tree_beside_the_line_does_not_dampen() -> void:
	sandbox.add_destructible(&"trees", Vector3(3, 0, 50), TREE_SIZE)
	await wait_frames(2)
	assert_eq(_visibility(), 1.0, "Baum 3 m neben der Linie")


func test_tree_is_only_counted_once() -> void:
	# Dicker Stamm: der Strahl verlässt und betritt dasselbe Objekt nicht doppelt.
	sandbox.add_destructible(&"trees", Vector3(0, 0, 50), Vector3(3.0, 6.0, 3.0))
	await wait_frames(2)
	assert_almost(_visibility(), 0.5, 0.0001, "ein dicker Baum zählt einmal")


# ---------------------------------------------------------------- Deckungsradius

func test_own_cover_is_looked_over() -> void:
	sandbox.add_wall(Vector3(0, 0, 99), Vector3(6, 2.5, 0.4))  # 1 m vor dem Betrachter
	await wait_frames(2)
	assert_eq(los.visibility_between(FROM, TO, 0.0, 0.0), 0.0, "ohne Deckungsradius sperrt die Wand")
	assert_eq(los.visibility_between(FROM, TO, LineOfSight.COVER_PEEK_RADIUS, 0.0), 1.0, "aus der Deckung späht der Betrachter darüber")


func test_target_cover_is_looked_over() -> void:
	sandbox.add_wall(Vector3(0, 0, 1), Vector3(6, 2.5, 0.4))  # 1 m vor dem Ziel
	await wait_frames(2)
	assert_eq(los.visibility_between(FROM, TO, 0.0, 0.0), 0.0, "ohne Deckungsradius sperrt die Wand")
	assert_eq(los.visibility_between(FROM, TO, 0.0, LineOfSight.COVER_PEEK_RADIUS), 1.0, "das Ziel schaut über seine Deckung und ist zu sehen")


func test_wall_outside_cover_radius_blocks() -> void:
	sandbox.add_wall(Vector3(0, 0, 99), Vector3(6, 2.5, 0.4))
	sandbox.add_wall(Vector3(0, 0, 50), Vector3(6, 5, 1))
	await wait_frames(2)
	assert_eq(los.visibility_between(FROM, TO, LineOfSight.COVER_PEEK_RADIUS, LineOfSight.COVER_PEEK_RADIUS), 0.0,
			"Wand auf halber Strecke sperrt trotz Deckungsradius")


func test_peek_radius_depends_on_cover() -> void:
	var soldier := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	assert_eq(LineOfSight.peek_radius_of(soldier), 0.0, "ohne Deckung kein Radius")
	put_in_cover(soldier, sandbox.add_cover(Vector3(0, 0, 100), Vector3.FORWARD))
	assert_eq(LineOfSight.peek_radius_of(soldier), 2.5, "in Deckung 2,5 m")


func test_eye_height_by_stance() -> void:
	var soldier := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	await set_stance(soldier, Stance.Id.STAND)
	assert_almost(LineOfSight.eye_of(soldier).y - soldier.global_position.y, 1.6, 0.001, "stehend 1,6 m")
	await set_stance(soldier, Stance.Id.CROUCH)
	assert_almost(LineOfSight.eye_of(soldier).y - soldier.global_position.y, 1.1, 0.001, "hockend 1,1 m")
	await set_stance(soldier, Stance.Id.PRONE)
	assert_almost(LineOfSight.eye_of(soldier).y - soldier.global_position.y, 0.35, 0.001, "liegend 0,35 m")
