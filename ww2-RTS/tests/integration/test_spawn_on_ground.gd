extends "res://tests/framework/integration_case.gd"
## Soldaten-Spawn auf dem Boden (22.12.2026): [SquadBuilder] stellt jeden Soldaten auf den
## Boden unter oder über seinem Formationsplatz (erst [constant SquadBuilder.GROUND_SEARCH] m,
## dann von [constant SquadBuilder.GROUND_SEARCH_FAR] m oben), damit am Hang niemand im Gelände
## steckt und durchfällt. In einem Haus landet niemand auf dem Dach.
## Spezifikation: Kommentar an SquadBuilder._on_ground.


## Rampe (Ebene Welt), die von z = [param z0] bis z = [param z1] von 0 auf [param rise] m ansteigt,
## quer [param width] m breit.
func _add_ramp(z0: float, z1: float, rise: float, width: float = 60.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.WORLD
	body.add_to_group(&"ground")
	var shape := CollisionShape3D.new()
	var length := Vector2(z1 - z0, rise).length()
	var box := BoxShape3D.new()
	box.size = Vector3(width, 0.4, length)
	shape.shape = box
	body.add_child(shape)
	sandbox.add_child(body)
	var angle := atan2(rise, z1 - z0)
	# Oberkante: von (z0, 0) nach (z1, rise); Kippung um x, Mitte 0,2 m unter der Oberkante
	var top_mid := Vector3(0.0, rise * 0.5, (z0 + z1) * 0.5)
	body.global_transform = Transform3D(Basis(Vector3.RIGHT, -angle), top_mid)
	body.global_position -= body.global_basis.y * 0.2
	return body


## Bodenhöhe an (x, z) per Strahl von weit oben.
func _ground_y(x: float, z: float) -> float:
	var space := sandbox.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 50, z), Vector3(x, -10, z), PhysicsLayers.WORLD))
	return (hit["position"] as Vector3).y if hit else 0.0


func _spawn(position: Vector3, size: int = 10) -> Squad:
	return sandbox.spawn_squad("Hang", Faction.Id.GERMAN, position, Vector3.FORWARD, size)


func test_soldiers_on_a_slope_stand_on_the_ground() -> void:
	_add_ramp(-20.0, 20.0, 8.0)   # 20 % Steigung
	await wait_frames(2)
	var squad := _spawn(Vector3(0, 4.0, 0))
	var heights := {}
	for s in squad.alive_soldiers():
		var expected := _ground_y(s.global_position.x, s.global_position.z)
		assert_almost(s.global_position.y, expected, 0.05, "%s steht auf dem Hang, nicht darin oder darüber" % s.name)
		heights[snappedf(s.global_position.y, 0.1)] = true
	assert_true(heights.size() > 1, "die Formation folgt dem Hang (verschiedene Höhen)")


func test_soldiers_on_a_slope_do_not_fall_through() -> void:
	_add_ramp(-20.0, 20.0, 8.0)
	await wait_frames(2)
	var squad := _spawn(Vector3(0, 4.0, 0))
	await wait_seconds(2.0)
	for s in squad.alive_soldiers():
		var expected := _ground_y(s.global_position.x, s.global_position.z)
		assert_true(s.global_position.y > expected - 0.3, "%s ist nicht durch den Boden gefallen (y %.2f, Boden %.2f)" % [s.name, s.global_position.y, expected])
		assert_true(s.global_position.y < expected + 0.3, "%s schwebt nicht (y %.2f, Boden %.2f)" % [s.name, s.global_position.y, expected])


func test_center_in_a_trench_puts_the_rim_soldiers_on_the_rim() -> void:
	# Truppmitte auf der Sohle, rundherum 1,2 m höherer Rand (wie ein Graben der Karte)
	sandbox.add_wall(Vector3(0, 0, -9), Vector3(60, 1.2, 14), &"ground")
	sandbox.add_wall(Vector3(0, 0, 9), Vector3(60, 1.2, 14), &"ground")
	await wait_frames(2)
	var squad := _spawn(Vector3(0, 0, 0))
	var on_rim := 0
	for s in squad.alive_soldiers():
		var expected := _ground_y(s.global_position.x, s.global_position.z)
		assert_almost(s.global_position.y, expected, 0.05, "%s steht auf Sohle oder Rand" % s.name)
		if expected > 1.0:
			on_rim += 1
	assert_true(on_rim > 0, "einige Plätze liegen auf dem Rand und wurden hochgestellt")


func test_deep_crater_uses_the_far_search() -> void:
	# Platz liegt 4 m unter der Geländeoberfläche: erst die Suche von weit oben findet den
	# Boden. Außerhalb des Sandkasten-Bodens, damit darunter nichts liegt (wie beim Gelände).
	sandbox.add_wall(Vector3(260, 3.6, 0), Vector3(60, 0.4, 60), &"ground")
	await wait_frames(2)
	var squad := _spawn(Vector3(260, 0, 0), 8)
	for s in squad.alive_soldiers():
		assert_almost(s.global_position.y, 4.0, 0.05, "%s steht oben auf dem Gelände, nicht darin" % s.name)


func test_soldiers_in_a_house_do_not_land_on_the_roof() -> void:
	# Decke 3 m über dem Boden über der ganzen Formation
	sandbox.add_wall(Vector3(0, 3.0, 0), Vector3(40, 0.3, 40))
	await wait_frames(2)
	var squad := _spawn(Vector3(0, 0, 0))
	for s in squad.alive_soldiers():
		assert_almost(s.global_position.y, 0.0, 0.05, "%s steht im Haus am Boden, nicht auf dem Dach" % s.name)


func test_flat_ground_keeps_the_formation_slots() -> void:
	var squad := _spawn(Vector3(10, 0, 30))
	var slots := squad.compute_formation(Vector3(10, 0, 30), Vector3.FORWARD, squad.alive_soldiers().size(), false)
	var soldiers := squad.alive_soldiers()
	for i in soldiers.size():
		assert_true(Vector2(soldiers[i].global_position.x, soldiers[i].global_position.z).distance_to(Vector2(slots[i].x, slots[i].z)) < 0.01,
				"%s steht auf seinem Formationsplatz" % soldiers[i].name)
		assert_almost(soldiers[i].global_position.y, 0.0, 0.05, "auf dem ebenen Boden")


func test_without_ground_the_slot_stays() -> void:
	# Weit über dem Boden: keine Fläche in Reichweite, der Platz bleibt (Soldat fällt dann)
	var squad := _spawn(Vector3(0, 30, 0), 8)
	for s in squad.alive_soldiers():
		assert_almost(s.global_position.y, 30.0, 0.05, "%s bleibt auf seinem Platz" % s.name)


func test_on_ground_outside_the_tree_returns_the_slot() -> void:
	var squad := Squad.new()
	var slot := Vector3(3, 7, -2)
	assert_eq(SquadBuilder._on_ground(squad, slot), slot, "ohne Szenenbaum unverändert")
	squad.free()
