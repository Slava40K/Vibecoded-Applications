extends "res://tests/framework/test_case.gd"
## Leistungsrunde (22.12.): [NavSourceCache] hält die Geometrie für das Navigationsnetz
## in Stücken vor und liest nur Geändertes neu ein.
##
## Spezifikation: Klassenbeschreibung von NavSourceCache. Geprüft wird über die gemerkten
## Stücke ([code]_pieces[/code]): Bleibt das Stück eines Körpers dasselbe Objekt, wurde
## er nicht neu eingelesen.

var root: Node3D
var settings: NavigationMesh
var cache: NavSourceCache


func before_each() -> void:
	root = Node3D.new()
	add_child(root)
	settings = NavigationMesh.new()
	settings.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	settings.geometry_collision_mask = PhysicsLayers.WORLD | PhysicsLayers.DESTRUCTIBLE
	cache = NavSourceCache.new(root, settings)


func after_each() -> void:
	if is_instance_valid(root):
		root.free()


## Quader-Körper mit Kantenlänge [param size] um [param center].
func _box(center: Vector3, size: float = 2.0, layer: int = PhysicsLayers.WORLD) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3.ONE * size
	shape.shape = box
	body.add_child(shape)
	root.add_child(body)
	body.global_position = center
	return body


## Waagerechtes Quadrat aus zwei Dreiecken (Kantenlänge 10 m) als Dreiecksform an [param corner].
func _patch(body: StaticBody3D, corner: Vector3) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var faces := ConcavePolygonShape3D.new()
	faces.set_faces(PackedVector3Array([
		Vector3(0, 0, 0), Vector3(10, 0, 0), Vector3(0, 0, 10),
		Vector3(10, 0, 0), Vector3(10, 0, 10), Vector3(0, 0, 10)]))
	shape.shape = faces
	body.add_child(shape)
	shape.position = corner
	return shape


func _piece_of(node: Node) -> NavSourceCache.Piece:
	return cache._pieces.get(node.get_instance_id())


func test_every_body_becomes_a_piece_with_its_bounds() -> void:
	var a := _box(Vector3(0, 1, 0))
	var b := _box(Vector3(50, 1, 0))
	cache.refresh_all()
	assert_eq(cache.get_piece_count(), 2, "zwei Körper, zwei Stücke")
	assert_true(_piece_of(a).bounds.has_point(Vector3(0, 1, 0)), "Stück A liegt um A")
	assert_true(_piece_of(b).bounds.has_point(Vector3(50, 1, 0)), "Stück B liegt um B")
	var all := cache.get_bounds()
	assert_almost(all.position.x, -1.0, 0.01, "Gesamtbereich beginnt an der linken Kante von A")
	assert_almost(all.end.x, 51.0, 0.01, "und endet an der rechten Kante von B")


func test_bodies_outside_the_collision_mask_are_ignored() -> void:
	_box(Vector3(0, 1, 0))
	_box(Vector3(20, 1, 0), 2.0, PhysicsLayers.UNITS)
	cache.refresh_all()
	assert_eq(cache.get_piece_count(), 1, "nur der Körper auf einer eingelesenen Ebene zählt")


func test_same_geometry_as_reading_the_whole_tree() -> void:
	_box(Vector3(0, 1, 0))
	_box(Vector3(30, 1, 5), 4.0)
	var ground := StaticBody3D.new()
	root.add_child(ground)
	_patch(ground, Vector3(-5, 0, -5))
	_patch(ground, Vector3(5, 0, -5))
	cache.refresh_all()
	var whole := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(settings, whole, root)
	var pieces := cache.source_for(AABB(Vector3(-1000, -1000, -1000), Vector3(2000, 2000, 2000)))
	assert_eq(pieces.get_vertices().size(), whole.get_vertices().size(), "gleich viele Eckpunkte")
	assert_eq(pieces.get_indices().size(), whole.get_indices().size(), "gleich viele Dreiecke")
	assert_true(pieces.get_bounds().is_equal_approx(whole.get_bounds()), "gleicher Bereich: %s / %s" % [pieces.get_bounds(), whole.get_bounds()])


func test_source_for_takes_only_pieces_touching_the_box() -> void:
	_box(Vector3(0, 1, 0))
	_box(Vector3(50, 1, 0))
	cache.refresh_all()
	var near_a := cache.source_for(AABB(Vector3(-5, -5, -5), Vector3(10, 10, 10)))
	assert_true(near_a.has_data(), "A liegt im Bereich")
	assert_true(near_a.get_bounds().end.x < 10.0, "B ist nicht dabei (Bereich endet bei x = %.1f)" % near_a.get_bounds().end.x)
	var nowhere := cache.source_for(AABB(Vector3(200, -5, 200), Vector3(10, 10, 10)))
	assert_false(nowhere.has_data(), "leerer Bereich: keine Geometrie")


func test_refresh_within_rereads_only_what_touches_the_area() -> void:
	var a := _box(Vector3(0, 1, 0))
	var b := _box(Vector3(50, 1, 0))
	cache.refresh_all()
	var piece_a := _piece_of(a)
	var piece_b := _piece_of(b)
	cache.refresh_within([AABB(Vector3(49, 0, -1), Vector3(2, 2, 2))] as Array[AABB])
	assert_eq(_piece_of(a), piece_a, "A weit weg vom gemeldeten Bereich: Stück bleibt")
	assert_ne(_piece_of(b), piece_b, "B im gemeldeten Bereich: neu eingelesen")


func test_refresh_finds_new_moved_and_removed_bodies_by_itself() -> void:
	var stays := _box(Vector3(0, 1, 0))
	var moves := _box(Vector3(50, 1, 0))
	var falls := _box(Vector3(100, 1, 0))
	var leaves := _box(Vector3(150, 1, 0))
	cache.refresh_all()
	var piece_stays := _piece_of(stays)
	var added := _box(Vector3(0, 1, 50))
	moves.global_position = Vector3(50, 1, 20)
	falls.collision_layer = 0  # wie ein umgestürzter Baum (Destructible)
	leaves.free()
	cache.refresh_within([])
	assert_eq(cache.get_piece_count(), 3, "geblieben, verschoben, neu")
	assert_eq(_piece_of(stays), piece_stays, "Unverändertes wird nicht neu eingelesen")
	assert_not_null(_piece_of(added), "neuer Körper gefunden")
	assert_true(_piece_of(moves).bounds.has_point(Vector3(50, 1, 20)), "verschobener Körper liegt am neuen Ort")
	assert_null(_piece_of(falls), "abgeschalteter Körper fällt weg")


func test_body_of_triangle_shapes_is_split_by_shape() -> void:
	var ground := StaticBody3D.new()
	root.add_child(ground)
	var west := _patch(ground, Vector3(0, 0, 0))
	var east := _patch(ground, Vector3(100, 0, 0))
	cache.refresh_all()
	assert_eq(cache.get_piece_count(), 2, "je Form ein Stück")
	var piece_west := _piece_of(west)
	assert_true(piece_west.bounds.has_point(Vector3(5, 0, 5)), "Stück der westlichen Form liegt im Westen")
	# Wie beim Ausheben eines Grabens: die Form einer Kachel wird ersetzt.
	east.free()
	var dug := _patch(ground, Vector3(100, -2, 0))
	cache.refresh_within([])
	assert_eq(cache.get_piece_count(), 2, "alte Form weg, neue da")
	assert_eq(_piece_of(west), piece_west, "die unberührte Form wird nicht neu eingelesen")
	assert_almost(_piece_of(dug).bounds.position.y, -2.0, 0.01, "die neue Form liegt tiefer")
