extends "res://tests/framework/test_case.gd"
## Unit-Tests für CoverPoint, CoverReservation und ScoredCoverSelection.

var root: Node3D


func before_each() -> void:
	root = Node3D.new()
	add_child(root)


func after_each() -> void:
	root.free()


func _cover(pos: Vector3, facing: Vector3 = Vector3.FORWARD, protection: float = 0.6, type: CoverPoint.CoverType = CoverPoint.CoverType.LOW) -> CoverPoint:
	var c := CoverPoint.new()
	c.cover_type = type
	c.protection = protection
	root.add_child(c)
	c.global_position = pos
	if facing != Vector3.FORWARD:
		c.look_at(pos + facing, Vector3.UP)
	return c


func _owner() -> Node3D:
	var n := Node3D.new()
	root.add_child(n)
	return n


# ---------------------------------------------------------------- CoverPoint

func test_cover_point_joins_group() -> void:
	var c := _cover(Vector3.ZERO)
	assert_true(c.is_in_group(&"cover_points"), "Gruppe cover_points")


func test_claim_and_release() -> void:
	var c := _cover(Vector3.ZERO)
	var a := _owner()
	var b := _owner()
	assert_true(c.is_free(), "frei")
	assert_true(c.claim(a), "A belegt")
	assert_true(c.is_held_by(a), "gehört A")
	assert_false(c.claim(b), "B kann nicht belegen")
	assert_true(c.claim(a), "A kann erneut belegen")
	c.release(b)
	assert_true(c.is_held_by(a), "Freigabe durch Fremde wirkungslos")
	c.release(a)
	assert_true(c.is_free(), "wieder frei")
	assert_true(c.claim(b), "jetzt B")


func test_freed_occupant_frees_cover() -> void:
	var c := _cover(Vector3.ZERO)
	var a := _owner()
	c.claim(a)
	a.free()
	assert_true(c.is_free(), "Besitzer gelöscht → frei")
	assert_true(c.claim(_owner()), "neu belegbar")


func test_facing_follows_rotation() -> void:
	var c := _cover(Vector3(5, 0, 5), Vector3(1, 0, 0))
	assert_almost(c.get_facing(), Vector3(1, 0, 0), 0.001, "Blickrichtung = lokale -Z")


func test_standing_cover_types() -> void:
	assert_false(_cover(Vector3.ZERO, Vector3.FORWARD, 0.6, CoverPoint.CoverType.LOW).is_standing_cover(), "LOW")
	assert_true(_cover(Vector3.ZERO, Vector3.FORWARD, 0.6, CoverPoint.CoverType.HIGH).is_standing_cover(), "HIGH")
	assert_true(_cover(Vector3.ZERO, Vector3.FORWARD, 0.6, CoverPoint.CoverType.WINDOW).is_standing_cover(), "WINDOW")


# ---------------------------------------------------------------- CoverReservation

func test_reservation_lifecycle() -> void:
	var c := _cover(Vector3.ZERO)
	var me := _owner()
	var r := CoverReservation.new(me)
	r.reserve(c)
	assert_eq(r.get_reserved(), c, "reserviert")
	assert_null(r.get_occupied(), "noch nicht besetzt")
	assert_true(c.is_held_by(me), "Punkt gehört mir")
	r.occupy()
	assert_eq(r.get_occupied(), c, "besetzt")
	assert_null(r.get_reserved(), "Reservierung übergegangen")
	r.release()
	assert_true(c.is_free(), "freigegeben")
	assert_null(r.get_occupied(), "nichts mehr besetzt")


func test_reserving_new_releases_old() -> void:
	var c1 := _cover(Vector3.ZERO)
	var c2 := _cover(Vector3(3, 0, 0))
	var r := CoverReservation.new(_owner())
	r.reserve(c1)
	r.occupy()
	r.reserve(c2)
	assert_true(c1.is_free(), "alte Deckung frei")
	assert_null(r.get_occupied(), "nicht mehr in alter Deckung")
	assert_eq(r.get_reserved(), c2, "neue reserviert")


func test_reserve_taken_cover_fails_cleanly() -> void:
	var c := _cover(Vector3.ZERO)
	c.claim(_owner())
	var r := CoverReservation.new(_owner())
	r.reserve(c)
	assert_null(r.get_reserved(), "belegte Deckung nicht reservierbar")
	r.occupy()
	assert_null(r.get_occupied(), "occupy ohne Reservierung tut nichts")


func test_reserve_null_releases() -> void:
	var c := _cover(Vector3.ZERO)
	var r := CoverReservation.new(_owner())
	r.reserve(c)
	r.reserve(null)
	assert_true(c.is_free(), "freigegeben")


func test_release_with_freed_cover() -> void:
	var c := _cover(Vector3.ZERO)
	var r := CoverReservation.new(_owner())
	r.reserve(c)
	r.occupy()
	c.free()
	r.release()
	assert_null(r.get_occupied(), "kein Absturz, nichts besetzt")


# ---------------------------------------------------------------- ScoredCoverSelection

func test_selection_filters_and_sorts() -> void:
	var sel := ScoredCoverSelection.new()
	var threat := Vector3.FORWARD
	var good := _cover(Vector3(0, 0, -2), threat, 0.9)
	var ok := _cover(Vector3(5, 0, 0), threat, 0.5)
	var far := _cover(Vector3(20, 0, 0), threat, 1.0)          # außerhalb 14 m
	var backwards := _cover(Vector3(1, 0, 0), Vector3.BACK, 1.0)  # zeigt vom Feind weg
	var taken := _cover(Vector3(0, 0, 1), threat, 1.0)
	taken.claim(_owner())
	var result := sel.select([good, ok, far, backwards, taken] as Array[CoverPoint], Vector3.ZERO, threat, 10)
	assert_eq(result, [good, ok] as Array[CoverPoint], "nur passende, bester zuerst")


func test_selection_respects_max_count() -> void:
	var sel := ScoredCoverSelection.new()
	var list: Array[CoverPoint] = []
	for i in 6:
		list.append(_cover(Vector3(i, 0, 0)))
	assert_eq(sel.select(list, Vector3.ZERO, Vector3.FORWARD, 3).size(), 3, "höchstens 3")
	assert_eq(sel.select(list, Vector3.ZERO, Vector3.FORWARD, 0).size(), 0, "0 → keine")
	assert_eq(sel.select([] as Array[CoverPoint], Vector3.ZERO, Vector3.FORWARD, 5).size(), 0, "leere Liste")


func test_selection_radius_boundary_and_height() -> void:
	var sel := ScoredCoverSelection.new()
	var edge := _cover(Vector3(14, 0, 0))
	var high := _cover(Vector3(0, 30, 0))  # Höhe zählt nicht (z. B. Fenster im Obergeschoss)
	var result := sel.select([edge, high] as Array[CoverPoint], Vector3.ZERO, Vector3.FORWARD, 5)
	assert_has(result, edge, "genau 14 m noch drin")
	assert_has(result, high, "Höhe wird ignoriert")
