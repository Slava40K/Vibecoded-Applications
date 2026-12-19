extends "res://tests/framework/map_case.gd"
## Block H: ScreenRaycaster.cast auf der echten Karte.

func _center() -> Vector2:
	return get_viewport().get_visible_rect().size / 2.0


func test_cast_hits_ground_in_screen_center() -> void:
	var caster := ScreenRaycaster.new(get_viewport())
	var hit := caster.cast(_center(), PhysicsLayers.GROUND_PICK)
	assert_true(hit.is_hit, "Bildmitte trifft den Boden")
	assert_finite(hit.position, "Trefferpunkt gültig")
	assert_not_null(hit.collider, "Treffer hat ein Objekt")
	assert_almost(hit.direction.length(), 1.0, 0.001, "Strahlrichtung normiert")
	assert_true(hit.direction.y < 0.0, "die Kamera blickt nach unten")
	assert_almost(camera().unproject_position(hit.position).distance_to(_center()), 0.0, 1.5, "Trefferpunkt liegt unter dem Mauszeiger")


func test_cast_with_empty_mask_or_short_ray_misses() -> void:
	var caster := ScreenRaycaster.new(get_viewport())
	var none := caster.cast(_center(), 0)
	assert_false(none.is_hit, "ohne Ebene kein Treffer")
	assert_null(none.collider, "kein Objekt")
	var short := caster.cast(_center(), PhysicsLayers.GROUND_PICK, 0.5)
	assert_false(short.is_hit, "zu kurzer Strahl trifft nichts")


func test_cast_to_sky_misses() -> void:
	var caster := ScreenRaycaster.new(get_viewport())
	var rig := camera()
	var before := rig.global_transform
	rig.look_at(rig.global_position + Vector3(0, 1, -0.2), Vector3.BACK)
	var hit := caster.cast(_center(), PhysicsLayers.GROUND_PICK)
	rig.global_transform = before
	assert_false(hit.is_hit, "Blick in den Himmel: kein Treffer")


func test_cast_hits_unit_layer_on_soldier() -> void:
	var caster := ScreenRaycaster.new(get_viewport())
	var soldier: Soldier = player_squads()[0].alive_soldiers()[0]
	var rig := camera().get_parent().get_parent() as Node3D
	rig.global_position = Vector3(soldier.global_position.x, rig.global_position.y, soldier.global_position.z)
	await wait_frames(3)
	var screen := camera().unproject_position(soldier.global_position + Vector3.UP * 0.9)
	var hit := caster.cast(screen, PhysicsLayers.UNITS)
	assert_true(hit.is_hit, "Strahl auf Ebene Einheiten trifft den Soldaten")
	assert_true(hit.collider is Soldier, "getroffen: ein Soldat")


func test_default_ray_hit_is_a_miss() -> void:
	var hit := RayHit.new()
	assert_false(hit.is_hit, "leerer Treffer")
	assert_null(hit.collider, "ohne Objekt")
	assert_eq(ScreenRaycaster.DEFAULT_LENGTH, 3000.0, "Standardlänge 3000 m")
