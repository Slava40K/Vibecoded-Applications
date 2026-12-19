class_name PlayerController
extends Node
## Auswahl und Befehle des Spielers.
##   Linksklick auf Soldat: dessen Trupp wählen (Shift: hinzufügen)
##   Linke Maustaste ziehen: Auswahlrahmen
##   Rechtsklick: hingehen, Deckung in der Nähe wird automatisch besetzt
##   Rechte Maustaste ziehen: Blickrichtung festlegen
##   Alt + Rechtsklick: ohne Deckungssuche, nur Formation
##   V / C / X: stehen / hocken / liegen     1-4: Trupp wählen

signal selection_changed

const DRAG_THRESHOLD_PX: float = 6.0
const PICK_RADIUS_PX: float = 22.0
const FACING_DRAG_MIN_M: float = 2.0
const MULTI_SQUAD_SPACING: float = 18.0
const MASK_GROUND: int = 1 | 4

@export var selection_box_path: NodePath = ^"../HUD/SelectionBox"

@onready var selection_box: SelectionBox = get_node(selection_box_path)

var selected: Array[Squad] = []

var _left_down: bool = false
var _drag_start: Vector2
var _right_down: bool = false
var _right_start_world: Vector3


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_handle_left(mb)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_handle_right(mb)
	elif event is InputEventMouseMotion and _left_down:
		var pos := (event as InputEventMouseMotion).position
		if pos.distance_to(_drag_start) >= DRAG_THRESHOLD_PX:
			selection_box.show_box(Rect2(_drag_start, pos - _drag_start).abs())
	elif event.is_action_pressed("stance_stand"):
		_order_stance(Soldier.Stance.STAND)
	elif event.is_action_pressed("stance_crouch"):
		_order_stance(Soldier.Stance.CROUCH)
	elif event.is_action_pressed("stance_prone"):
		_order_stance(Soldier.Stance.PRONE)
	else:
		for i in 4:
			if event.is_action_pressed("select_squad_%d" % (i + 1)):
				var squads := get_player_squads()
				if i < squads.size():
					select_only(squads[i])


# ---------------------------------------------------------------- Auswahl

func get_player_squads() -> Array[Squad]:
	var result: Array[Squad] = []
	for node in get_tree().get_nodes_in_group(&"squads"):
		var sq := node as Squad
		if sq and sq.is_player:
			result.append(sq)
	return result


func select_only(squad: Squad) -> void:
	_set_selection([squad])


func toggle(squad: Squad) -> void:
	var list := selected.duplicate()
	if list.has(squad):
		list.erase(squad)
	else:
		list.append(squad)
	_set_selection(list)


func clear_selection() -> void:
	_set_selection([])


func _set_selection(list: Array) -> void:
	for sq in selected:
		if is_instance_valid(sq):
			sq.set_selected(false)
	selected.clear()
	for sq in list:
		selected.append(sq)
		sq.set_selected(true)
	selection_changed.emit()


func _handle_left(mb: InputEventMouseButton) -> void:
	if mb.pressed:
		if mb.ctrl_pressed:
			return  # Strg + Klick gehört dem Testwerkzeug
		_left_down = true
		_drag_start = mb.position
		return
	if not _left_down:
		return
	_left_down = false
	selection_box.hide_box()
	if mb.position.distance_to(_drag_start) < DRAG_THRESHOLD_PX:
		_click_select(mb.position, mb.shift_pressed)
	else:
		_box_select(Rect2(_drag_start, mb.position - _drag_start).abs(), mb.shift_pressed)


func _click_select(screen_pos: Vector2, additive: bool) -> void:
	var cam := get_viewport().get_camera_3d()
	var best: Soldier = null
	var best_dist := PICK_RADIUS_PX
	for sq in get_player_squads():
		for s in sq.alive_soldiers():
			var p := s.global_position + Vector3.UP
			if cam.is_position_behind(p):
				continue
			var d := cam.unproject_position(p).distance_to(screen_pos)
			if d < best_dist:
				best_dist = d
				best = s
	if best == null:
		if not additive:
			clear_selection()
		return
	if additive:
		toggle(best.squad)
	else:
		select_only(best.squad)


func _box_select(rect: Rect2, additive: bool) -> void:
	var cam := get_viewport().get_camera_3d()
	var list: Array = selected.duplicate() if additive else []
	for sq in get_player_squads():
		if list.has(sq):
			continue
		for s in sq.alive_soldiers():
			var p := s.global_position + Vector3.UP
			if not cam.is_position_behind(p) and rect.has_point(cam.unproject_position(p)):
				list.append(sq)
				break
	_set_selection(list)


# ---------------------------------------------------------------- Befehle

func _handle_right(mb: InputEventMouseButton) -> void:
	if mb.pressed:
		var hit := _ray_ground(mb.position)
		_right_down = not hit.is_empty()
		if _right_down:
			_right_start_world = hit["position"]
		return
	if not _right_down:
		return
	_right_down = false
	if selected.is_empty():
		return

	var target := _right_start_world
	var facing := Vector3.ZERO
	var end_hit := _ray_ground(mb.position)
	if not end_hit.is_empty():
		var drag: Vector3 = end_hit["position"] - target
		drag.y = 0.0
		if drag.length() >= FACING_DRAG_MIN_M:
			facing = drag.normalized()
	if facing == Vector3.ZERO:
		facing = selected[0].enemy_direction

	var right := Vector3(-facing.z, 0.0, facing.x)
	var n := selected.size()
	for i in n:
		var offset := right * (i - (n - 1) / 2.0) * MULTI_SQUAD_SPACING
		selected[i].order_move(target + offset, facing, not mb.alt_pressed)
	_spawn_order_marker(target, facing)


func _order_stance(value: Soldier.Stance) -> void:
	for sq in selected:
		sq.order_stance(value)


func _ray_ground(screen_pos: Vector2) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return {}
	var from := cam.project_ray_origin(screen_pos)
	var to := from + cam.project_ray_normal(screen_pos) * 3000.0
	var query := PhysicsRayQueryParameters3D.create(from, to, MASK_GROUND)
	return cam.get_world_3d().direct_space_state.intersect_ray(query)


## Kurzer Ring mit Pfeil am Zielpunkt als Rückmeldung.
func _spawn_order_marker(pos: Vector3, facing: Vector3) -> void:
	var marker := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.5, 1.0, 0.5, 0.9)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.6
	torus.outer_radius = 1.9
	torus.material = mat
	ring.mesh = torus
	ring.scale = Vector3(1.0, 0.1, 1.0)
	marker.add_child(ring)

	var arrow := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.25, 0.05, 2.5)
	box.material = mat
	arrow.mesh = box
	arrow.position = Vector3(0.0, 0.05, -2.8)
	marker.add_child(arrow)

	get_tree().current_scene.add_child(marker)
	marker.global_position = pos + Vector3.UP * 0.1
	marker.rotation.y = atan2(-facing.x, -facing.z)

	var tween := marker.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.8)
	tween.tween_callback(marker.queue_free)
