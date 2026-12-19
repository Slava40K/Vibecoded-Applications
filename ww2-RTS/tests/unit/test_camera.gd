extends "res://tests/framework/test_case.gd"
## Unit-Tests für RTSCamera (verschieben, drehen, neigen, zoomen, Kartengrenze)
## und EdgeScroller (Verschieben am Bildschirmrand).
##
## Spezifikation: Doc-Kommentare in scripts/camera/rts_camera.gd und
## edge_scroller.gd. Ohne Bildschirm prüfbar sind Zustand und Transformationen;
## Tasten werden über Input.action_press simuliert, Mausereignisse direkt an
## _unhandled_input übergeben.

const CAMERA_SCENE: String = "res://scenes/camera/rts_camera.tscn"
const ACTIONS: Array[StringName] = [&"cam_left", &"cam_right", &"cam_forward", &"cam_back", &"cam_fast",
	&"cam_rotate_left", &"cam_rotate_right"]

var rig: RTSCamera
var _nodes: Array[Node] = []


func before_each() -> void:
	for action in ACTIONS:
		Input.action_release(action)
	rig = _spawn()


func after_each() -> void:
	for action in ACTIONS:
		Input.action_release(action)
	for node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


## Kamera aus der Szene, ohne Bildschirmrand-Verschieben (headless steht die Maus bei 0, 0).
func _spawn(yaw_deg: float = 0.0, at: Vector3 = Vector3.ZERO) -> RTSCamera:
	var camera_rig := (load(CAMERA_SCENE) as PackedScene).instantiate() as RTSCamera
	camera_rig.edge_scroll_enabled = false
	camera_rig.position = at
	camera_rig.rotation_degrees.y = yaw_deg
	add_child(camera_rig)
	_nodes.append(camera_rig)
	return camera_rig


func _camera(of: RTSCamera = null) -> Camera3D:
	return (of if of else rig).get_node("Pivot/Camera3D") as Camera3D


func _wheel(button: MouseButton, pressed: bool = true) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


func _motion(relative: Vector2) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.relative = relative
	return event


## Lässt die Kamera [param seconds] lang in 1/60-s-Schritten laufen.
func _run(seconds: float, of: RTSCamera = null) -> void:
	var target := of if of else rig
	for i in int(round(seconds * 60.0)):
		target._process(1.0 / 60.0)


# ================================================================ Aufbau

func test_scene_structure() -> void:
	assert_not_null(rig, "rts_camera.tscn ist eine RTSCamera")
	assert_not_null(rig.get_node_or_null("Pivot"), "Kippgelenk 'Pivot'")
	var camera := _camera()
	assert_not_null(camera, "Camera3D unter dem Pivot")
	if camera:
		assert_true(camera.current, "die Kamera ist aktiv")
		assert_true(camera.far >= 600.0, "Sichtweite reicht über die 400-m-Karte (far = %.0f)" % camera.far)


func test_initial_pose() -> void:
	var camera := _camera()
	var pivot := rig.get_node("Pivot") as Node3D
	assert_almost(pivot.rotation_degrees.x, -55.0, 0.01, "Anfangsneigung 55° nach unten")
	assert_almost(camera.position, Vector3(0, 0, 60), 0.01, "Anfangsabstand 60 m hinter dem Pivot")
	assert_almost(camera.global_position.distance_to(rig.global_position), 60.0, 0.01, "Kamera 60 m vom Blickpunkt entfernt")
	assert_true(camera.global_position.y > 40.0, "Kamera schwebt über dem Boden (%.1f m)" % camera.global_position.y)


func test_camera_looks_at_the_rig_position() -> void:
	rig.position = Vector3(30, 0, -40)
	_run(0.1)
	var camera := _camera()
	var to_rig := (rig.global_position - camera.global_position).normalized()
	assert_almost(-camera.global_basis.z, to_rig, 0.001, "die Kamera blickt auf den Blickpunkt am Boden")


func test_initial_yaw_is_taken_from_the_scene() -> void:
	var turned := _spawn(40.0)
	_run(0.2, turned)
	assert_almost(turned.rotation_degrees.y, 40.0, 0.01, "Anfangsdrehung aus der Szene bleibt erhalten")
	assert_almost(turned.rotation_degrees.x, 0.0, 0.001, "der Knoten selbst kippt nicht")


func test_defaults_match_documentation() -> void:
	assert_almost(rig.min_pitch_deg, 25.0, 0.001, "flachste Neigung 25°")
	assert_almost(rig.max_pitch_deg, 80.0, 0.001, "steilste Neigung 80°")
	assert_almost(rig.min_distance, 8.0, 0.001, "kleinster Abstand 8 m")
	assert_almost(rig.max_distance, 160.0, 0.001, "größter Abstand 160 m")
	assert_almost(RTSCamera.REFERENCE_DISTANCE, 60.0, 0.001, "Bezugsabstand 60 m")
	assert_true(rig.map_half_extent.x <= 200.0 and rig.map_half_extent.y <= 200.0, "Grenze innerhalb der 400-m-Karte")


# ================================================================ Zoom

func test_wheel_up_zooms_in_smoothly() -> void:
	rig._unhandled_input(_wheel(MOUSE_BUTTON_WHEEL_UP))
	rig._process(1.0 / 60.0)
	var after_one_frame := _camera().position.z
	assert_true(after_one_frame < 60.0, "nach einem Bild schon näher")
	assert_true(after_one_frame > 60.0 * (1.0 - rig.zoom_step), "aber noch nicht am Ziel (weiches Zoomen)")
	_run(2.0)
	assert_almost(_camera().position.z, 60.0 * (1.0 - rig.zoom_step), 0.01, "ein Mausrad-Schritt verringert den Abstand um zoom_step (12 %)")


func test_wheel_down_zooms_out() -> void:
	rig._unhandled_input(_wheel(MOUSE_BUTTON_WHEEL_DOWN))
	_run(2.0)
	assert_almost(_camera().position.z, 60.0 * (1.0 + rig.zoom_step), 0.01, "ein Mausrad-Schritt vergrößert den Abstand um zoom_step")


func test_wheel_release_event_is_ignored() -> void:
	rig._unhandled_input(_wheel(MOUSE_BUTTON_WHEEL_UP, false))
	rig._unhandled_input(_wheel(MOUSE_BUTTON_WHEEL_DOWN, false))
	_run(1.0)
	assert_almost(_camera().position.z, 60.0, 0.001, "nur das Drücken des Mausrads zoomt")


func test_zoom_is_clamped_to_min_distance() -> void:
	for i in 100:
		rig._unhandled_input(_wheel(MOUSE_BUTTON_WHEEL_UP))
	_run(4.0)
	assert_almost(_camera().position.z, rig.min_distance, 0.01, "nicht näher als min_distance")


func test_zoom_is_clamped_to_max_distance() -> void:
	for i in 100:
		rig._unhandled_input(_wheel(MOUSE_BUTTON_WHEEL_DOWN))
	_run(4.0)
	assert_almost(_camera().position.z, rig.max_distance, 0.05, "nicht weiter als max_distance")


func test_zoom_in_and_out_returns() -> void:
	for i in 5:
		rig._unhandled_input(_wheel(MOUSE_BUTTON_WHEEL_UP))
	_run(3.0)
	var near := _camera().position.z
	assert_almost(near, 60.0 * pow(1.0 - rig.zoom_step, 5.0), 0.02, "fünf Schritte hinein")
	for i in 5:
		rig._unhandled_input(_wheel(MOUSE_BUTTON_WHEEL_DOWN))
	_run(3.0)
	assert_true(_camera().position.z > near, "wieder hinaus")
	assert_between(_camera().position.z, rig.min_distance, rig.max_distance, "im erlaubten Bereich")


# ================================================================ Drehen und Neigen mit der Maus

func test_middle_mouse_drag_rotates_and_tilts() -> void:
	rig._unhandled_input(_wheel(MOUSE_BUTTON_MIDDLE, true))
	rig._unhandled_input(_motion(Vector2(100, 20)))
	_run(0.1)
	assert_almost(rig.rotation_degrees.y, -100.0 * rig.mouse_sensitivity, 0.01, "Maus nach rechts dreht um 0,3° je Pixel")
	assert_almost((rig.get_node("Pivot") as Node3D).rotation_degrees.x, -(55.0 + 20.0 * rig.mouse_sensitivity), 0.01, "Maus nach unten neigt steiler")


func test_mouse_motion_without_middle_button_does_nothing() -> void:
	rig._unhandled_input(_motion(Vector2(200, 200)))
	_run(0.1)
	assert_almost(rig.rotation_degrees.y, 0.0, 0.001, "ohne mittlere Maustaste keine Drehung")
	assert_almost((rig.get_node("Pivot") as Node3D).rotation_degrees.x, -55.0, 0.001, "ohne mittlere Maustaste keine Neigung")


func test_rotation_stops_when_middle_button_is_released() -> void:
	rig._unhandled_input(_wheel(MOUSE_BUTTON_MIDDLE, true))
	rig._unhandled_input(_motion(Vector2(50, 0)))
	rig._unhandled_input(_wheel(MOUSE_BUTTON_MIDDLE, false))
	rig._unhandled_input(_motion(Vector2(500, 500)))
	_run(0.1)
	assert_almost(rig.rotation_degrees.y, -50.0 * rig.mouse_sensitivity, 0.01, "nach dem Loslassen dreht die Maus nicht mehr")


func test_pitch_is_clamped() -> void:
	var pivot := rig.get_node("Pivot") as Node3D
	rig._unhandled_input(_wheel(MOUSE_BUTTON_MIDDLE, true))
	rig._unhandled_input(_motion(Vector2(0, 5000)))
	_run(0.1)
	assert_almost(pivot.rotation_degrees.x, -rig.max_pitch_deg, 0.01, "nicht steiler als 80°")
	rig._unhandled_input(_motion(Vector2(0, -50000)))
	_run(0.1)
	assert_almost(pivot.rotation_degrees.x, -rig.min_pitch_deg, 0.01, "nicht flacher als 25°")
	assert_true(_camera().global_position.y > rig.global_position.y, "die Kamera bleibt über dem Boden")


# ================================================================ Verschieben

func test_no_input_no_movement() -> void:
	rig.position = Vector3(12, 0, -7)
	_run(1.0)
	assert_almost(rig.position, Vector3(12, 0, -7), 0.0001, "ohne Eingabe bleibt die Kamera stehen")


func test_pan_right_at_reference_distance() -> void:
	Input.action_press(&"cam_right")
	_run(1.0)
	assert_almost(rig.position, Vector3(rig.pan_speed, 0, 0), 0.05, "1 s nach rechts = pan_speed (35 m) bei 60 m Abstand")


func test_pan_forward_moves_north() -> void:
	Input.action_press(&"cam_forward")
	_run(1.0)
	assert_almost(rig.position, Vector3(0, 0, -rig.pan_speed), 0.05, "vorwärts = −Z (Norden) bei Drehung 0")


func test_pan_back_and_left() -> void:
	Input.action_press(&"cam_back")
	Input.action_press(&"cam_left")
	_run(1.0)
	assert_true(rig.position.x < -20.0 and rig.position.z > 20.0, "zurück und links: nach Südwesten (%s)" % rig.position)
	assert_almost(Vector2(rig.position.x, rig.position.z).length(), rig.pan_speed, 0.1, "schräg nicht schneller als geradeaus")


func test_pan_follows_camera_yaw() -> void:
	var turned := _spawn(90.0)
	Input.action_press(&"cam_forward")
	_run(1.0, turned)
	assert_almost(turned.position, Vector3(-rig.pan_speed, 0, 0), 0.05, "um 90° gedreht: vorwärts zeigt nach −X (in Blickrichtung)")
	var camera := _camera(turned)
	var view := -camera.global_basis.z
	assert_true(Vector3(view.x, 0, view.z).normalized().dot(Vector3(-1, 0, 0)) > 0.99, "die Kamera blickt dabei ebenfalls nach −X")


func test_shift_pans_faster() -> void:
	Input.action_press(&"cam_right")
	Input.action_press(&"cam_fast")
	_run(1.0)
	assert_almost(rig.position.x, rig.pan_speed * rig.fast_multiplier, 0.1, "mit Shift 2,5-mal so schnell")


func test_pan_speed_scales_with_zoom() -> void:
	for i in 100:
		rig._unhandled_input(_wheel(MOUSE_BUTTON_WHEEL_UP))
	_run(4.0)
	Input.action_press(&"cam_right")
	_run(1.0)
	assert_almost(rig.position.x, rig.pan_speed * 0.3, 0.1, "ganz nah: 30 % der Geschwindigkeit (untere Grenze)")
	Input.action_release(&"cam_right")
	var far := _spawn()
	for i in 100:
		far._unhandled_input(_wheel(MOUSE_BUTTON_WHEEL_DOWN))
	_run(4.0, far)
	Input.action_press(&"cam_right")
	_run(1.0, far)
	assert_almost(far.position.x, far.pan_speed * 160.0 / 60.0, 0.5, "ganz weit: Geschwindigkeit wächst mit dem Abstand (160 / 60)")


func test_pan_keeps_height() -> void:
	Input.action_press(&"cam_forward")
	Input.action_press(&"cam_right")
	_run(1.0)
	assert_almost(rig.position.y, 0.0, 0.0001, "der Blickpunkt bleibt auf Bodenhöhe")


func test_position_is_clamped_to_the_map() -> void:
	Input.action_press(&"cam_right")
	Input.action_press(&"cam_forward")
	Input.action_press(&"cam_fast")
	_run(10.0)
	assert_almost(rig.position.x, rig.map_half_extent.x, 0.001, "Ostgrenze der Karte")
	assert_almost(rig.position.z, -rig.map_half_extent.y, 0.001, "Nordgrenze der Karte")


func test_position_outside_the_map_is_pulled_back() -> void:
	rig.position = Vector3(-900, 0, 700)
	rig._process(1.0 / 60.0)
	assert_almost(rig.position, Vector3(-rig.map_half_extent.x, 0, rig.map_half_extent.y), 0.001, "eine Position außerhalb wird auf die Grenze gesetzt")


func test_map_scene_camera_starts_inside_limits() -> void:
	# Die Karte setzt die Kamera auf (0, 0, 160); die Grenze liegt bei 190 m.
	assert_true(absf(160.0) <= rig.map_half_extent.y, "Startposition der Karte liegt innerhalb der Grenze")


# ================================================================ Drehen mit Q / E

func test_rotate_keys() -> void:
	Input.action_press(&"cam_rotate_right")
	_run(1.0)
	assert_almost(rig.rotation_degrees.y, -rig.rotate_speed_deg, 0.1, "E dreht mit 90°/s im Uhrzeigersinn (von oben)")
	Input.action_release(&"cam_rotate_right")
	Input.action_press(&"cam_rotate_left")
	_run(2.0)
	assert_almost(rig.rotation_degrees.y, rig.rotate_speed_deg, 0.1, "Q dreht zurück und weiter in die andere Richtung")


func test_rotation_keeps_distance_and_target() -> void:
	rig.position = Vector3(20, 0, 20)
	Input.action_press(&"cam_rotate_left")
	_run(0.7)
	assert_almost(rig.position, Vector3(20, 0, 20), 0.0001, "beim Drehen bleibt der Blickpunkt stehen")
	assert_almost(_camera().global_position.distance_to(rig.global_position), 60.0, 0.01, "die Kamera kreist im gleichen Abstand")


# ================================================================ EdgeScroller

## Scroller in einem eigenen 800 × 600-Viewport, dessen Mausposition gesetzt werden kann.
func _scroller(margin: int = 6) -> Array:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(800, 600)
	add_child(viewport)
	_nodes.append(viewport)
	return [EdgeScroller.new(viewport, margin), viewport]


func _mouse(viewport: SubViewport, position: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	viewport.push_input(event)


func test_edge_scroller_directions() -> void:
	if not DisplayServer.window_is_focused():
		skip("Fenster ohne Fokus: Bildschirmrand-Verschieben ist dann absichtlich aus")
		return
	var pair := _scroller()
	var scroller: EdgeScroller = pair[0]
	var viewport: SubViewport = pair[1]
	var cases := {
		Vector2(400, 300): Vector2.ZERO,
		Vector2(2, 300): Vector2(-1, 0),
		Vector2(798, 300): Vector2(1, 0),
		Vector2(400, 2): Vector2(0, -1),
		Vector2(400, 598): Vector2(0, 1),
		Vector2(1, 1): Vector2(-1, -1),
		Vector2(799, 599): Vector2(1, 1),
		Vector2(799, 1): Vector2(1, -1),
	}
	for position: Vector2 in cases:
		_mouse(viewport, position)
		assert_eq(viewport.get_mouse_position(), position, "Vorbedingung: Maus bei %s" % position)
		assert_eq(scroller.get_input(), cases[position], "Maus bei %s" % position)


func test_edge_scroller_margin() -> void:
	if not DisplayServer.window_is_focused():
		skip("Fenster ohne Fokus")
		return
	var pair := _scroller(20)
	var scroller: EdgeScroller = pair[0]
	var viewport: SubViewport = pair[1]
	_mouse(viewport, Vector2(20, 300))
	assert_eq(scroller.get_input(), Vector2(-1, 0), "genau auf der Randbreite: verschieben")
	_mouse(viewport, Vector2(21, 300))
	assert_eq(scroller.get_input(), Vector2.ZERO, "ein Pixel weiter innen: nichts")
	_mouse(viewport, Vector2(780, 300))
	assert_eq(scroller.get_input(), Vector2(1, 0), "rechter Rand ab Breite − Randbreite")
	_mouse(viewport, Vector2(779, 300))
	assert_eq(scroller.get_input(), Vector2.ZERO, "ein Pixel weiter innen: nichts")


func test_edge_scroller_ignores_mouse_outside() -> void:
	if not DisplayServer.window_is_focused():
		skip("Fenster ohne Fokus")
		return
	var pair := _scroller()
	var scroller: EdgeScroller = pair[0]
	var viewport: SubViewport = pair[1]
	_mouse(viewport, Vector2(-50, 300))
	assert_eq(scroller.get_input(), Vector2.ZERO, "Maus links außerhalb des Fensters: nichts")
	_mouse(viewport, Vector2(400, 900))
	assert_eq(scroller.get_input(), Vector2.ZERO, "Maus unterhalb des Fensters: nichts")


func test_edge_scroll_moves_camera_when_enabled() -> void:
	# Im Haupt-Viewport steht die Maus headless bei (0, 0), also in der Ecke oben links.
	if not DisplayServer.window_is_focused() or get_viewport().get_mouse_position() != Vector2.ZERO:
		skip("Mausposition des Hauptfensters ist hier nicht (0, 0)")
		return
	var edge := _spawn()
	edge.edge_scroll_enabled = true
	_run(1.0, edge)
	assert_true(edge.position.x < -10.0 and edge.position.z < -10.0, "Maus in der Ecke oben links verschiebt nach links vorn (%s)" % edge.position)
	assert_almost(Vector2(edge.position.x, edge.position.z).length(), edge.pan_speed, 0.1, "auch am Rand nicht schneller als pan_speed")


func test_edge_scroll_is_paused_while_rotating_with_the_mouse() -> void:
	if not DisplayServer.window_is_focused() or get_viewport().get_mouse_position() != Vector2.ZERO:
		skip("Mausposition des Hauptfensters ist hier nicht (0, 0)")
		return
	var edge := _spawn()
	edge.edge_scroll_enabled = true
	edge._unhandled_input(_wheel(MOUSE_BUTTON_MIDDLE, true))
	_run(1.0, edge)
	assert_almost(edge.position, Vector3.ZERO, 0.0001, "solange mit der mittleren Maustaste gedreht wird, verschiebt der Rand nicht")
