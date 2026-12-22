extends "res://tests/framework/test_case.gd"
## Leistungsrunde (22.12.): Hilfen, die Rechenzeit sparen, ohne das Ergebnis zu ändern.
##
## - [method TrenchProps.split_by_chunk]: Der Grabenausbau wird je Kartenkachel gezeichnet;
##   jedes Exemplar muss unverändert in genau einer Kachel landen.
## - [CameraView]: Was nicht im Bild ist, wird seltener animiert. Ohne Kamera gilt alles
##   als sichtbar.
## - [SquadKnowledge]: Eine neue Sichtung nach langer Pause zählt wieder (bleibt als Schutz
##   stehen; eine Abkürzung an dieser Stelle brachte nichts und ist wieder entfernt).

var holder: Node3D


func before_each() -> void:
	holder = Node3D.new()
	add_child(holder)


func after_each() -> void:
	if is_instance_valid(holder):
		holder.free()
	await get_tree().physics_frame  # CameraView merkt sich die Kamera je Physikbild


## Puffer-Eintrag eines Exemplars (12 Zahlen) mit Ursprung ([param x], [param z]) und Kennzahl [param tag].
func _instance(x: float, z: float, tag: float) -> PackedFloat32Array:
	return PackedFloat32Array([tag, 0, 0, x, 0, 1, 0, 0.5, 0, 0, 1, z])


func test_trench_props_land_in_the_chunk_of_their_origin() -> void:
	var size := TrenchProps.CHUNK_SIZE
	var buffer := PackedFloat32Array()
	buffer.append_array(_instance(1.0, 1.0, 1.0))
	buffer.append_array(_instance(size + 1.0, 1.0, 2.0))
	buffer.append_array(_instance(size - 1.0, size - 1.0, 3.0))
	buffer.append_array(_instance(-1.0, -size - 1.0, 4.0))
	var chunks := TrenchProps.split_by_chunk(buffer)
	assert_eq(chunks.size(), 3, "drei Kacheln belegt")
	assert_eq(chunks[Vector2i(0, 0)].size(), 2 * TrenchProps.FLOATS_PER_INSTANCE, "zwei Exemplare in Kachel (0, 0)")
	assert_eq(chunks[Vector2i(1, 0)], _instance(size + 1.0, 1.0, 2.0), "Exemplar unverändert in Kachel (1, 0)")
	assert_eq(chunks[Vector2i(-1, -2)], _instance(-1.0, -size - 1.0, 4.0), "negative Koordinaten: Kachel (-1, -2)")
	var total := 0
	for cell: Vector2i in chunks:
		total += chunks[cell].size()
	assert_eq(total, buffer.size(), "kein Exemplar geht verloren oder doppelt")


func test_trench_props_empty_buffer_gives_no_chunks() -> void:
	assert_eq(TrenchProps.split_by_chunk(PackedFloat32Array()).size(), 0, "leerer Puffer: keine Kachel")


func test_without_camera_everything_counts_as_visible() -> void:
	await get_tree().physics_frame
	assert_true(CameraView.is_near_view(holder, Vector3(0, 0, 0), 0.0), "ohne Kamera sichtbar")
	assert_true(CameraView.is_near_view(holder, Vector3(9999, 0, -9999), 0.0), "auch weit weg")


func test_camera_view_tells_points_in_and_out_of_the_picture() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(320, 180)
	holder.add_child(viewport)
	var camera := Camera3D.new()
	camera.far = 100.0
	viewport.add_child(camera)
	camera.make_current()
	var viewer := Node3D.new()
	viewport.add_child(viewer)
	await get_tree().physics_frame
	# Die Kamera steht im Ursprung und blickt nach -z.
	assert_true(CameraView.is_near_view(viewer, Vector3(0, 0, -20), 0.0), "voraus: im Bild")
	assert_false(CameraView.is_near_view(viewer, Vector3(0, 0, 20), 0.0), "dahinter: nicht im Bild")
	assert_false(CameraView.is_near_view(viewer, Vector3(0, 0, -150), 0.0), "hinter der Sichtweite: nicht im Bild")
	assert_false(CameraView.is_near_view(viewer, Vector3(0, 0, 3), 2.0), "3 m dahinter bei 2 m Rand: nicht im Bild")
	assert_true(CameraView.is_near_view(viewer, Vector3(0, 0, 3), 4.0), "3 m dahinter bei 4 m Rand: zählt noch")


func test_knowledge_still_reports_a_new_sighting_after_a_long_pause() -> void:
	var enemy := FactionFactory.for_faction(Faction.Id.SOVIET).create_soldier(SoldierRole.Id.RIFLEMAN, null)
	holder.add_child(enemy)
	enemy.set_physics_process(false)
	var knowledge := SquadKnowledge.new()
	knowledge.report_seen(enemy, 10.0)
	assert_true(knowledge.is_current(enemy, 10.5), "frisch gesehen")
	assert_false(knowledge.is_current(enemy, 500.0), "lange her: nicht mehr aktuell")
	assert_eq(knowledge.current_contacts(500.0).size(), 0, "lange her: keine aktuellen Kontakte")
	knowledge.report_seen(enemy, 600.0)
	assert_true(knowledge.is_current(enemy, 600.5), "neue Sichtung nach der Pause zählt wieder")
	assert_eq(knowledge.current_contacts(600.5).size(), 1, "und steht in den aktuellen Kontakten")
