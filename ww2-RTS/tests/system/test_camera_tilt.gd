extends "res://tests/framework/map_case.gd"
## Kamera-Neigung (22.12.2026): Die RTS-Kamera lässt sich mit gedrückter mittlerer Maustaste
## bis parallel zum Boden neigen ([member RTSCamera.min_pitch_deg] = 0) und höchstens bis
## [member RTSCamera.max_pitch_deg]. Auch ganz flach und ganz nah darf sie nie im Gelände stecken.
## Spezifikation: Kommentar an RTSCamera.min_pitch_deg, README (Steuerung: Q/E oder mittlere
## Maustaste drehen und neigen).

## So weit muss die Kamera mindestens über dem Gelände bleiben (m).
const CLEARANCE: float = 1.0

var _rig_before: Transform3D
var _pitch_before: float
var _distance_before: float


func before_each() -> void:
	var rig := _rig()
	_rig_before = rig.global_transform
	_pitch_before = rig._pitch_deg
	_distance_before = rig._distance


func after_each() -> void:
	var rig := _rig()
	_drag(MOUSE_BUTTON_MIDDLE, false)
	rig.global_transform = _rig_before
	rig._pitch_deg = _pitch_before
	rig._distance = _distance_before
	rig._target_distance = _distance_before
	await wait_frames(2)


func _rig() -> RTSCamera:
	return camera().get_parent().get_parent() as RTSCamera


func _terrain() -> Terrain:
	return Terrain.find_for(scene)


func _drag(button: MouseButton, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = pressed
	_rig()._unhandled_input(ev)


## Neigt mit gedrückter mittlerer Maustaste um [param pixels] (positiv = steiler).
func _tilt(pixels: float) -> void:
	_drag(MOUSE_BUTTON_MIDDLE, true)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(0.0, pixels)
	_rig()._unhandled_input(motion)
	_drag(MOUSE_BUTTON_MIDDLE, false)


## Kamera ganz flach, ganz nah, über [param spot] (Welt x/z), dann ein paar Bilder warten.
func _flat_and_close_over(spot: Vector2, distance: float) -> void:
	var rig := _rig()
	_tilt(-100000.0)
	rig._target_distance = distance
	rig._distance = distance
	rig.global_position = Vector3(spot.x, rig.global_position.y, spot.y)
	await wait_frames(2)


func test_camera_can_be_tilted_parallel_to_the_ground() -> void:
	var rig := _rig()
	assert_eq(rig.min_pitch_deg, 0.0, "flachster Winkel 0° (parallel zum Boden)")
	_tilt(-100000.0)
	await wait_frames(2)
	assert_almost(rig._pitch_deg, 0.0, 0.001, "ganz flach geneigt")
	var forward := -camera().global_basis.z
	assert_almost(forward.y, 0.0, 0.01, "Blick waagerecht")


func test_tilt_is_clamped_to_the_steepest_angle() -> void:
	var rig := _rig()
	_tilt(100000.0)
	await wait_frames(2)
	assert_almost(rig._pitch_deg, rig.max_pitch_deg, 0.001, "steilster Winkel")
	assert_true(-camera().global_basis.z.y < -0.9, "Blick fast senkrecht nach unten")


func test_tilt_follows_mouse_only_while_middle_button_is_held() -> void:
	var rig := _rig()
	var pitch := rig._pitch_deg
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(0.0, 40.0)
	rig._unhandled_input(motion)
	assert_almost(rig._pitch_deg, pitch, 0.001, "ohne mittlere Maustaste keine Neigung")
	_drag(MOUSE_BUTTON_MIDDLE, true)
	rig._unhandled_input(motion)
	_drag(MOUSE_BUTTON_MIDDLE, false)
	assert_almost(rig._pitch_deg, clampf(pitch + 40.0 * rig.mouse_sensitivity, rig.min_pitch_deg, rig.max_pitch_deg), 0.001,
			"mit mittlerer Maustaste: Neigung nach Mausweg")


func test_flat_close_camera_never_inside_the_terrain() -> void:
	var terrain := _terrain()
	assert_not_null(terrain, "Gelände vorhanden")
	if terrain == null:
		return
	var rig := _rig()
	var worst := INF
	var worst_at := Vector2.ZERO
	for distance: float in [rig.min_distance, 30.0]:
		for x in range(-450, 451, 50):
			for z in range(-450, 451, 50):
				var spot := Vector2(x + 0.37, z + 0.61)
				await _flat_and_close_over(spot, distance)
				var cam := camera().global_position
				var margin := cam.y - terrain.height_at(cam.x, cam.z)
				if margin < worst:
					worst = margin
					worst_at = Vector2(cam.x, cam.z)
	assert_true(worst >= CLEARANCE, "flache Kamera bleibt über dem Gelände (schlechtester Abstand %.2f m bei %s)" % [worst, worst_at])


func test_flat_camera_over_the_hill_sees_over_the_ground() -> void:
	var terrain := _terrain()
	if terrain == null:
		skip("kein Gelände")
		return
	# höchste Stelle der Karte suchen
	var best := Vector2.ZERO
	var best_h := -INF
	for x in range(-480, 481, 10):
		for z in range(-480, 481, 10):
			var h := terrain.height_at(x, z)
			if h > best_h:
				best_h = h
				best = Vector2(x, z)
	await _flat_and_close_over(best, _rig().min_distance)
	var cam := camera().global_position
	assert_true(cam.y >= terrain.height_at(cam.x, cam.z) + CLEARANCE,
			"auf dem Hügel (%.1f m hoch) steckt die Kamera nicht im Boden (Kamera y %.2f)" % [best_h, cam.y])
	# Blick nach vorne trifft nicht sofort das Gelände unter der Kamera
	var space := camera().get_world_3d().direct_space_state
	var forward := -camera().global_basis.z
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(cam, cam + forward * 2.0, PhysicsLayers.WORLD))
	assert_true(hit.is_empty(), "direkt vor der Linse ist kein Gelände")


func test_steep_camera_keeps_its_height() -> void:
	# Normaler Blick von oben: keine Änderung durch die Bodenfreiheit
	var rig := _rig()
	_tilt(100000.0)
	rig._target_distance = 60.0
	rig._distance = 60.0
	rig.global_position = Vector3(10.37, rig.global_position.y, 40.61)
	await wait_frames(2)
	var expected := rig.global_position.y + 60.0 * sin(deg_to_rad(rig.max_pitch_deg))
	assert_almost(camera().global_position.y, expected, 0.05, "Höhe aus Abstand und Neigung")
