class_name WoundedMarkerLayer
extends Control
## Ebene im HUD mit einem kleinen Zeichen über dem Kopf jedes schwer
## verwundeten eigenen Soldaten: weißes Kreuz auf dunkelrotem Grund, außen ein
## Ring, der mit der Zeit bis zum Verbluten abläuft. Kümmert sich ein Sanitäter
## um ihn, ist der Ring grün.
##
## Die Zeichen haben auf dem Bildschirm immer dieselbe Größe, damit Verwundete
## auch aus der Ferne und im Gras auffallen. Verwundete Gegner bekommen keins.

## Radius des Zeichens in Pixeln.
const RADIUS: float = 11.0
## Höhe des Zeichens über dem Kopf in Metern.
const HEIGHT: float = 1.0
## Farben: Grund, Rand, Kreuz und Ring (läuft ab / wird versorgt).
const FILL_COLOR: Color = Color(0.5, 0.06, 0.05, 0.95)
const EDGE_COLOR: Color = Color(0.05, 0.04, 0.04, 0.9)
const CROSS_COLOR: Color = Color(0.96, 0.94, 0.88)
const TIME_COLOR: Color = Color(1.0, 0.78, 0.3)
const CARE_COLOR: Color = Color(0.45, 0.9, 0.45)


## Erzeugt die Ebene. Sie nimmt keine Klicks an.
func _init() -> void:
	name = "WoundedMarkers"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Zeichnet jedes Bild neu (Kamera und Restzeit ändern sich laufend).
func _process(_delta: float) -> void:
	queue_redraw()


## Zeichnet alle Zeichen.
func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	for soldier in get_marked_soldiers():
		var point := soldier.get_model().get_head_position() + Vector3.UP * HEIGHT
		if not camera.is_position_behind(point):
			_draw_marker(camera.unproject_position(point), soldier)


## Liefert die Soldaten, die gerade ein Zeichen bekommen: schwer Verwundete aus
## Trupps des Spielers.
func get_marked_soldiers() -> Array[Soldier]:
	var result: Array[Soldier] = []
	for node in get_tree().get_nodes_in_group(Soldier.DOWNED_GROUP):
		var soldier := node as Soldier
		if soldier and is_instance_valid(soldier.get_squad()) and soldier.get_squad().is_player_controlled():
			result.append(soldier)
	return result


## Zeichnet das Zeichen von [param soldier] mit der Mitte [param center].
func _draw_marker(center: Vector2, soldier: Soldier) -> void:
	draw_circle(center, RADIUS + 1.5, EDGE_COLOR)
	draw_circle(center, RADIUS - 2.0, FILL_COLOR)
	var arm := RADIUS * 0.5
	draw_line(center - Vector2(arm, 0.0), center + Vector2(arm, 0.0), CROSS_COLOR, 3.5)
	draw_line(center - Vector2(0.0, arm), center + Vector2(0.0, arm), CROSS_COLOR, 3.5)
	var share := soldier.get_bleed_time_left() / SoldierHealth.BLEED_OUT_TIME
	var color := CARE_COLOR if soldier.get_caretaker() else TIME_COLOR
	draw_arc(center, RADIUS - 0.5, -PI / 2.0, -PI / 2.0 + TAU * share, 32, color, 2.5, true)
