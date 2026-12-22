extends "res://tests/framework/test_case.gd"
## Unit-Tests für [BuildingLocator] und [HouseMarkerLayer] ohne Karte:
## Himmelsrichtungen, Grundriss, Hauszuordnung, Häuserzeilen und wann ein
## Trupp als verteilt gilt.


func test_direction_names_follow_the_compass() -> void:
	assert_eq(BuildingLocator.direction_name(Vector3(0, 0, -10)), "Nord", "-Z ist Norden")
	assert_eq(BuildingLocator.direction_name(Vector3(10, 0, -10)), "Nordost")
	assert_eq(BuildingLocator.direction_name(Vector3(10, 0, 0)), "Ost", "+X ist Osten")
	assert_eq(BuildingLocator.direction_name(Vector3(10, 0, 10)), "Südost")
	assert_eq(BuildingLocator.direction_name(Vector3(0, 0, 10)), "Süd")
	assert_eq(BuildingLocator.direction_name(Vector3(-10, 0, 10)), "Südwest")
	assert_eq(BuildingLocator.direction_name(Vector3(-10, 0, 0)), "West")
	assert_eq(BuildingLocator.direction_name(Vector3(-10, 0, -10)), "Nordwest")
	assert_eq(BuildingLocator.direction_name(Vector3(1, 5, -10)), "Nord", "Höhe zählt nicht, kleine Abweichung bleibt Nord")


## Haus aus zwei Wandkästen (Gruppe buildings) mit einem Deckungspunkt darin.
func _house(at: Vector3) -> Node3D:
	var house := Node3D.new()
	house.add_to_group(BuildingLocator.GROUP)
	var walls := StaticBody3D.new()
	house.add_child(walls)
	for offset: float in [-3.0, 3.0]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.3, 3.0, 8.0)
		shape.shape = box
		shape.position = Vector3(offset, 1.5, 0.0)
		walls.add_child(shape)
	var points := Node3D.new()
	house.add_child(points)
	var cover := CoverPoint.new()
	cover.name = "Window0"
	points.add_child(cover)
	cover.position = Vector3(2.5, 0.0, 1.0)
	add_child(house)
	house.global_position = at
	return house


func test_footprint_covers_the_walls() -> void:
	var house := _house(Vector3(300, 0, 300))
	var box := BuildingLocator.footprint(house)
	assert_almost(box.position.x, -3.15, 0.01, "linke Außenkante")
	assert_almost(box.end.x, 3.15, 0.01, "rechte Außenkante")
	assert_almost(box.size.z, 8.0, 0.01, "Tiefe")
	assert_almost(box.end.y, 3.0, 0.01, "Mauerhöhe")
	house.free()


func test_contains_and_building_at() -> void:
	var house := _house(Vector3(320, 0, 320))
	assert_true(BuildingLocator.contains(house, Vector3(320, 0, 320)), "Mitte liegt drinnen")
	assert_true(BuildingLocator.contains(house, Vector3(322.9, 0.5, 323.5)), "Ecke innen")
	assert_false(BuildingLocator.contains(house, Vector3(324, 0, 320)), "östlich der Mauer liegt draußen")
	assert_false(BuildingLocator.contains(house, Vector3(320, 0, 325)), "südlich liegt draußen")
	assert_false(BuildingLocator.contains(house, Vector3(320, 6, 320)), "über dem Dach zählt nicht")
	assert_eq(BuildingLocator.building_at(Vector3(320, 0, 320), get_tree()), house)
	assert_null(BuildingLocator.building_at(Vector3(340, 0, 340), get_tree()), "freies Feld")
	house.free()


func test_contains_respects_rotation() -> void:
	var house := _house(Vector3(340, 0, 340))
	house.rotation.y = PI / 2.0  # Mauern laufen jetzt in X-Richtung
	assert_true(BuildingLocator.contains(house, Vector3(343.5, 0, 340)), "nach der Drehung liegt +X drinnen")
	assert_false(BuildingLocator.contains(house, Vector3(340, 0, 343.5)), "und +Z draußen")
	house.free()


func test_building_owning_walks_up_from_cover() -> void:
	var house := _house(Vector3(360, 0, 360))
	var cover := house.get_node("Node3D/Window0") if house.has_node("Node3D/Window0") else house.find_child("Window0", true, false)
	assert_eq(BuildingLocator.building_owning(cover), house, "Deckungspunkt gehört zum Haus")
	var loose := CoverPoint.new()
	add_child(loose)
	assert_null(BuildingLocator.building_owning(loose), "Deckung im Feld gehört zu keinem Haus")
	loose.free()
	house.free()


func test_marker_point_is_above_the_walls() -> void:
	var house := _house(Vector3(380, 2, 380))
	var point := BuildingLocator.marker_point(house, 3.0)
	assert_almost(point.y, 2.0 + 3.0 + 3.0, 0.01, "Mauerhöhe + Abstand über dem Boden des Hauses")
	assert_almost(point.x, 380.0, 0.01)
	assert_almost(point.z, 380.0, 0.01)
	house.free()


func test_is_spread() -> void:
	var a := [1, 2, 3]
	var b := [4, 5]
	assert_false(HouseMarkerLayer._is_spread({}, 5), "niemand im Haus")
	assert_false(HouseMarkerLayer._is_spread({"a": a}, 3), "alle im selben Haus")
	assert_true(HouseMarkerLayer._is_spread({"a": a}, 5), "teils im Haus, teils draußen")
	assert_true(HouseMarkerLayer._is_spread({"a": a, "b": b}, 5), "zwei Häuser")


func test_location_lines_empty_without_houses() -> void:
	var none: Array[Soldier] = []
	assert_eq(BuildingLocator.location_lines(none).size(), 0)
