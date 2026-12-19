extends Node
## Vorübergehende Testwerkzeuge, bis es echten Beschuss gibt.
##   Strg + Linksklick auf Baum oder Zaun: umwerfen
##   F1: Hilfe ein-/ausblenden

@export var help_panel_path: NodePath = ^"../HUD/Help"

@onready var help_panel: CanvasItem = get_node_or_null(help_panel_path)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_help") and help_panel:
		help_panel.visible = not help_panel.visible
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and mb.ctrl_pressed:
			_knock_down_at(mb.position)


func _knock_down_at(screen_pos: Vector2) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var from := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 2000.0)
	var hit: Dictionary = cam.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var collider: Object = hit["collider"]
	if collider is Destructible:
		(collider as Destructible).knock_down(dir)
