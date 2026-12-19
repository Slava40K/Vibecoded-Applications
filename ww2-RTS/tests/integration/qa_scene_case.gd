extends "res://tests/framework/integration_case.gd"
## Gemeinsame Hilfen für die Integrationstests zu Nebel des Krieges, Zielwahl,
## Einzelbefehlen und Oberfläche (keine eigene Suite: der Runner lädt nur test_*.gd).
##
## - Wände und zerstörbare Objekte, deren Position schon vor dem Einfügen gesetzt ist
##   (Sandbox.add_wall setzt sie erst danach; der Körper steht dann einen Physikschritt
##   lang am Ursprung und schiebt dort stehende Soldaten weg).
## - Kamera senkrecht von oben für Bildschirmkoordinaten.
## - Spielersteuerung mit HUD wie auf der Karte (PlayerController, SelectionBox,
##   CommandBar, SquadIconLayer), aber in der kleinen Testwelt.
## - Eingabe-Ereignisse (Taste, Mausklick) direkt an die Spielersteuerung.

## Fester Seed für den Entdeckungswurf des Sichtsystems.
const VISION_SEED: int = 20261219

var cam: Camera3D
var hud: Control
var controller: PlayerController


## Wie IntegrationCase.before_each, wartet aber verlässlich auf das Navigationsnetz.
## Der NavigationServer gleicht sein Netz in einem eigenen Thread ab; headless ohne
## Bildbegrenzung vergehen 60 Physikschritte (die Frist von Sandbox.ready_for_tests) in
## wenigen Millisekunden Echtzeit, und gelegentlich (etwa 1 von 100 Tests) ist das Netz
## dann noch nicht da. Deshalb zählt hier nach den ersten Schritten auch Echtzeit.
func before_each() -> void:
	assert_eq(SquadRegistry.get_all().size(), 0, "Vorbedingung: keine Trupps aus anderen Tests übrig")
	sandbox = Sandbox.new()
	add_child(sandbox)
	await _wait_for_navigation()
	cam = null
	hud = null
	controller = null
	VisionService.set_detection_model(RealisticDetection.new())
	VisionService._rng.seed = VISION_SEED


func after_each() -> void:
	VisionService.set_detection_model(RealisticDetection.new())
	await super()


## Wartet, bis das Navigationsnetz der Sandbox beim NavigationServer angekommen ist
## (gleiche Bedingung wie Sandbox.ready_for_tests, aber mit Echtzeit-Frist von ca. 3 s).
func _wait_for_navigation() -> void:
	var map := sandbox.get_world_3d().navigation_map
	var probe := Vector3(17, 0, -23)
	for i in 1500:
		await get_tree().physics_frame
		if NavigationServer3D.map_get_iteration_id(map) != 0 \
				and NavigationServer3D.map_get_closest_point(map, probe).distance_to(probe) < 0.1:
			return
		if i >= 20:
			OS.delay_msec(2)
	fail("Navigationsnetz der Sandbox nicht bereit")


# ================================================================ Welt

## Massive Wand (Ebene Welt) mit Mittelpunkt am Boden.
func wall(center: Vector3, size: Vector3, group: StringName = &"buildings") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.WORLD
	body.add_to_group(group)
	body.add_child(_box_shape(size))
	body.position = center
	sandbox.add_child(body)
	return body


## Baum (Gruppe trees) oder Zaun (Gruppe fences) als echtes Destructible.
func destructible(group: StringName, position: Vector3, size: Vector3 = Vector3(0.5, 6.0, 0.5)) -> Destructible:
	var object := Destructible.new()
	object.add_to_group(group)
	object.add_child(_box_shape(size))
	object.position = position
	sandbox.add_child(object)
	return object


func _box_shape(size: Vector3) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y / 2.0
	return shape


## Einzelner deutscher Soldat (Spielerpartei in diesen Tests).
func german(position: Vector3, stance: Stance.Id = Stance.Id.STAND) -> Soldier:
	var soldier := lone_soldier(Faction.Id.GERMAN, position, Vector3.FORWARD)
	soldier.set_stance_override(stance)
	return soldier


## Einzelner sowjetischer Soldat.
func soviet(position: Vector3, stance: Stance.Id = Stance.Id.STAND) -> Soldier:
	var soldier := lone_soldier(Faction.Id.SOVIET, position, Vector3.BACK)
	soldier.set_stance_override(stance)
	return soldier


## Sieht der Trupp von [param viewer] gerade [param target]?
func sees(viewer: Soldier, target: Soldier) -> bool:
	return viewer.get_squad().get_knowledge().is_current(target, VisionService.now())


## Wartet, bis der Trupp von [param viewer] das Ziel sieht.
func wait_seen(viewer: Soldier, target: Soldier, timeout: float = 0.6) -> bool:
	return await wait_until(func() -> bool: return sees(viewer, target), timeout)


## Schaltet das Entdecken ganz ab (Lagebilder bleiben leer, bis ein Test sie füllt).
func blind_vision() -> void:
	VisionService.set_detection_model(NoDetection.new())


## Entdeckungsmodell, das nie etwas entdeckt.
class NoDetection extends DetectionModel:
	func max_reach(_target: Soldier) -> float:
		return 0.0

	func detection_chance(_distance: float, _target: Soldier, _visibility: float) -> float:
		return 0.0

	func tracking_reach(_target: Soldier) -> float:
		return 0.0


# ================================================================ Kamera und HUD

## Kamera [param height] Meter senkrecht über [param center], Norden (−Z) ist oben.
func add_camera(center: Vector3 = Vector3.ZERO, height: float = 80.0) -> Camera3D:
	cam = Camera3D.new()
	sandbox.add_child(cam)
	cam.global_position = center + Vector3(0, height, 0.01)
	cam.look_at(center, Vector3.FORWARD)
	cam.current = true
	return cam


## Bildschirmpunkt eines Soldaten (wie UnitPicker: 1 m über dem Boden).
func screen_of(soldier: Soldier) -> Vector2:
	return cam.unproject_position(soldier.global_position + Vector3.UP)


## Bildschirmpunkt eines Bodenpunkts.
func screen_of_ground(point: Vector3) -> Vector2:
	return cam.unproject_position(point)


## Baut HUD und Spielersteuerung wie in test_map.tscn auf (Knoten HUD/SelectionBox und
## PlayerController als Geschwister) und wartet, bis CommandBar und SquadIconLayer
## angelegt sind.
func add_player_rig() -> PlayerController:
	if cam == null:
		add_camera()
	hud = Control.new()
	hud.name = "HUD"
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sandbox.add_child(hud)
	var box := SelectionBox.new()
	box.name = "SelectionBox"
	hud.add_child(box)
	controller = PlayerController.new()
	controller.name = "PlayerController"
	sandbox.add_child(controller)
	await wait_frames(3)
	return controller


func command_bar() -> CommandBar:
	return hud.get_node("CommandBar")


func icon_layer() -> SquadIconLayer:
	return hud.get_node("SquadIcons")


## Liefert den Knopf der Befehlsleiste mit der Beschriftung [param text].
func bar_button(text: String) -> Button:
	for button: Button in command_bar()._all_buttons:
		if button.text == text:
			return button
	return null


## Drückt einen Knopf der Befehlsleiste wie ein Mausklick (gesperrte Knöpfe reagieren nicht).
func press(text: String) -> void:
	var button := bar_button(text)
	if button == null:
		fail("Knopf „%s“ fehlt in der Befehlsleiste" % text)
		return
	if button.disabled:
		return
	if button.toggle_mode:
		button.button_pressed = not button.button_pressed
	button.pressed.emit()


# ================================================================ Eingabe

## Tastendruck (drücken und loslassen) an die Spielersteuerung.
func key(keycode: Key) -> void:
	var down := InputEventKey.new()
	down.physical_keycode = keycode
	down.keycode = keycode
	down.pressed = true
	controller._unhandled_input(down)
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	controller._unhandled_input(up)


## Mausklick an die Spielersteuerung; [param double] = zweiter Klick eines Doppelklicks.
func click(button: MouseButton, pos: Vector2, double: bool = false, shift: bool = false,
		release_pos: Vector2 = Vector2(-1, -1), alt: bool = false) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = button
	down.position = pos
	down.pressed = true
	down.double_click = double
	down.shift_pressed = shift
	down.alt_pressed = alt
	controller._unhandled_input(down)
	var end := pos if release_pos.x < 0 else release_pos
	if end != pos:
		var motion := InputEventMouseMotion.new()
		motion.position = end
		controller._unhandled_input(motion)
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	up.double_click = false
	up.position = end
	controller._unhandled_input(up)


## Art des zuletzt ausgeführten Befehls der Spielersteuerung (oder &"").
func last_order_kind() -> StringName:
	var history := controller.get_invoker().get_history()
	return history.back().get_order_kind() if not history.is_empty() else &""
