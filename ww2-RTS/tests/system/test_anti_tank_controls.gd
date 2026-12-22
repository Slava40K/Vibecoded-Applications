extends "res://tests/framework/map_case.gd"
## Systemtests: Angriffsbefehl der Trupps auf einen feindlichen Panzer über
## echte Maus-Ereignisse auf der Testkarte (Rechtsklick und Befehlsleiste).
## Anlass: Ein Rechtsklick auf einen T-34 schickte den Trupp nur dorthin,
## der Angriff aus der Befehlsleiste wartete ewig auf einen Zieltrupp.

var _tank: Tank


func before_each() -> void:
	player_controller().cancel_pending_order()
	player_controller().get_selection().clear()
	for squad in enemy_squads():
		squad.execute_fire_mode(true)
	var squad := player_squads()[0]
	var spot := squad.get_center() + Vector3(0, 0, -30)
	_tank = Tank.create(TankBlueprint.Kind.T34, 0)
	_tank.position = Vector3(spot.x, _ground_height(spot), spot.z)
	scene.add_child(_tank)
	_tank.set_hold_fire(true)
	await _look_at_point(_tank.global_position)
	await wait_frames(5)


func after_each() -> void:
	for squad in player_squads():
		squad.execute_attack(null)
		squad.execute_fire_mode(true)
	if is_instance_valid(_tank):
		_tank.free()
	await wait_frames(2)


## Höhe des Geländes unter [param point].
func _ground_height(point: Vector3) -> float:
	var space := scene.get_viewport().world_3d.direct_space_state
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 200.0, point + Vector3.DOWN * 200.0, PhysicsLayers.GROUND_PICK)
	var hit := space.intersect_ray(query)
	return (hit["position"] as Vector3).y if hit else point.y


func _look_at_point(p: Vector3) -> void:
	var rig := camera().get_parent().get_parent() as Node3D
	rig.global_position = Vector3(p.x, rig.global_position.y, p.z + 40.0)
	await wait_frames(3)


func _click(button: MouseButton, pos: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = button
	down.position = pos
	down.pressed = true
	player_controller()._unhandled_input(down)
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	player_controller()._unhandled_input(up)


func _tank_on_screen() -> Vector2:
	return camera().unproject_position(_tank.get_aim_point())


func test_right_click_on_enemy_tank_orders_attack() -> void:
	var squad := player_squads()[0]
	player_controller().get_selection().select_only(squad)
	_click(MOUSE_BUTTON_RIGHT, _tank_on_screen())
	var cmd: UnitCommand = player_controller().get_invoker().get_history().back()
	assert_true(cmd is AttackTankCommand, "Rechtsklick auf feindlichen Panzer = Angriff (%s)" % cmd.describe())
	assert_true(squad.get_focus_tank() == _tank, "Zielpanzer gesetzt")
	assert_false(squad.is_holding_fire(), "Feuer frei")


func test_attack_button_accepts_enemy_tank() -> void:
	var squad := player_squads()[0]
	player_controller().get_selection().select_only(squad)
	player_controller().request_pending_order(&"attack")
	_click(MOUSE_BUTTON_LEFT, _tank_on_screen())
	assert_eq(player_controller().get_pending_order(), &"", "Befehl ausgeführt, wartet nicht mehr")
	assert_true(squad.get_focus_tank() == _tank, "Zielpanzer aus der Befehlsleiste gesetzt")
