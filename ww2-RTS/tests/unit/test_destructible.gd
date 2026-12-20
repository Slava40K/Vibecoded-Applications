extends "res://tests/framework/test_case.gd"
## Unit-Tests für Destructible (Bäume, Zäune): Standardwerte, Beschuss, Umwerfen, Fall-Tween.

var root: Node3D


func before_each() -> void:
	root = Node3D.new()
	add_child(root)


func after_each() -> void:
	root.free()


func _make(group: StringName, hits: int = -1, trample: int = -1) -> Destructible:
	var d := Destructible.new()
	if not group.is_empty():
		d.add_to_group(group)
	d.bullet_hits_to_fell = hits
	d.trampleable = trample
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 2, 0.3)
	shape.shape = box
	shape.position.y = 1
	d.add_child(shape)
	root.add_child(d)
	return d


func test_defaults_by_group() -> void:
	var fence := _make(&"fences")
	var tree := _make(&"trees")
	var other := _make(&"")
	assert_eq(fence.bullet_hits_to_fell, 10, "Zaun 10 Treffer")
	assert_true(fence.can_be_trampled(), "Zaun umlaufbar")
	assert_eq(tree.bullet_hits_to_fell, 60, "Baum 60 Treffer")
	assert_false(tree.can_be_trampled(), "Baum nicht umlaufbar")
	assert_eq(other.bullet_hits_to_fell, 0, "sonstiges kugelfest")
	assert_false(other.can_be_trampled(), "sonstiges nicht umlaufbar")
	assert_eq(fence.collision_layer, PhysicsLayers.DESTRUCTIBLE, "Ebene 3")


func test_explicit_exports_override_defaults() -> void:
	var tree := _make(&"trees", 3, 1)
	assert_eq(tree.bullet_hits_to_fell, 3, "eigene Trefferzahl")
	assert_true(tree.can_be_trampled(), "eigene Umlaufbarkeit")
	var fence := _make(&"fences", -1, 0)
	assert_false(fence.can_be_trampled(), "Zaun ausdrücklich nicht umlaufbar")


func test_falls_exactly_at_threshold() -> void:
	var fence := _make(&"fences")
	var destroyed := watch(fence.destroyed)
	var fallen := watch(GameEvents.tree_or_fence_fallen)
	for i in 9:
		fence.take_bullet(Vector3.FORWARD)
	assert_false(fence.is_destroyed, "nach 9 Treffern steht er")
	fence.take_bullet(Vector3.FORWARD)
	assert_true(fence.is_destroyed, "nach 10 Treffern fällt er")
	assert_eq(destroyed["count"], 1, "destroyed einmal")
	assert_eq(fallen["count"], 1, "GameEvents.tree_or_fence_fallen einmal")
	assert_eq(fallen["args"][0][0], fence, "Argument")


func test_bulletproof_when_zero() -> void:
	var d := _make(&"", 0)
	for i in 500:
		d.take_bullet(Vector3.FORWARD)
	assert_false(d.is_destroyed, "kugelfest")


func test_knock_down_idempotent_and_hits_during_fall_ignored() -> void:
	var tree := _make(&"trees")
	var fallen := watch(GameEvents.tree_or_fence_fallen)
	var geo := watch(GameEvents.world_geometry_changed_at)
	var full := watch(GameEvents.world_geometry_changed)
	tree.knock_down(Vector3.RIGHT)
	tree.knock_down(Vector3.LEFT)
	for i in 100:
		tree.take_bullet(Vector3.FORWARD)  # Treffer während des Fallens
	assert_eq(fallen["count"], 1, "nur ein Fall")
	assert_eq(tree.collision_layer, 0, "keine Kollisionsebene mehr")
	assert_false(tree.can_be_trampled(), "nicht mehr umlaufbar")
	await wait_seconds(tree.fall_duration + 0.2)
	assert_eq(geo["count"], 1, "world_geometry_changed_at genau einmal nach dem Fall")
	assert_eq(full["count"], 0, "kein Neuberechnen der ganzen Karte (seit 20.12. nur noch der Bereich)")
	if geo["count"] == 1:
		var area: AABB = geo["args"][0][0]
		assert_true(area.has_point(tree.global_position), "Bereich enthält den Fußpunkt")
		assert_almost(area.size.x, 2.0 * Destructible.FALLEN_AREA_RADIUS, 0.001, "Bereich so breit wie 2 × FALLEN_AREA_RADIUS")
		assert_true(area.size.x > 0.0 and area.size.y > 0.0 and area.size.z > 0.0, "Bereich hat Volumen")
	var shape := tree.get_child(0) as CollisionShape3D
	assert_true(shape.disabled, "Form deaktiviert")


func test_fall_direction_and_angle() -> void:
	var tree := _make(&"trees")
	tree.knock_down(Vector3(1, 0, 0))
	await wait_seconds(tree.fall_duration + 0.1)
	var up := tree.global_basis.y
	assert_almost(rad_to_deg(up.angle_to(Vector3.UP)), Destructible.FALL_ANGLE_DEG, 0.5, "Kippwinkel")
	assert_true(up.x > 0.9, "Spitze zeigt in Schussrichtung +X (up=%s)" % up)


func test_fall_with_degenerate_directions() -> void:
	for dir in [Vector3.ZERO, Vector3.UP, Vector3(0, -5, 0), Vector3(1e-9, 0, 0)]:
		var tree := _make(&"trees")
		tree.knock_down(dir)
		await wait_seconds(tree.fall_duration + 0.05)
		assert_true(tree.global_basis.x.is_finite() and tree.global_basis.y.is_finite(), "Basis endlich für Richtung %s" % dir)
		assert_almost(rad_to_deg(tree.global_basis.y.angle_to(Vector3.UP)), Destructible.FALL_ANGLE_DEG, 0.5, "kippt auch bei Richtung %s" % dir)


func test_zero_fall_duration() -> void:
	var fence := _make(&"fences")
	fence.fall_duration = 0.0
	var geo := watch(GameEvents.world_geometry_changed_at)
	fence.knock_down()
	await wait_frames(3)
	assert_eq(geo["count"], 1, "Fall mit Dauer 0 wird abgeschlossen")


func test_freed_during_fall() -> void:
	# Edge-Case: Objekt wird während des Falls gelöscht (z. B. Szenenwechsel) → keine Fehler.
	var tree := _make(&"trees")
	tree.knock_down()
	await wait_frames(5)
	tree.free()
	await wait_seconds(1.2)
	assert_true(true)
