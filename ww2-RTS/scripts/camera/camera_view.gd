class_name CameraView
extends RefCounted
## Auskunft, ob ein Punkt im Bild der aktuellen Kamera liegt (oder knapp daneben).
##
## Dient der Leistung: Was niemand sieht, muss nicht in jedem Bild animiert
## werden (z. B. [method Soldier._pose_is_due]). Die sechs Ebenen des
## Sichtkegels werden einmal je Physikbild von der Kamera geholt; jede Abfrage
## kostet danach nur sechs Abstandsrechnungen. Ohne Kamera (z. B. in Tests)
## gilt jeder Punkt als sichtbar, damit sich dort nichts ändert.
##
## Reine Hilfsklasse, wird nie instanziiert.

## Physikbild, für das [member _planes] gilt.
static var _frame: int = -1
## Ebenen des Sichtkegels (Normale zeigt nach außen); leer = keine Kamera.
static var _planes: Array[Plane] = []


## Liefert [code]true[/code], wenn [param point] (Weltkoordinaten) im Bild der
## aktuellen Kamera von [param viewer] liegt oder höchstens [param margin]
## Meter außerhalb. Ohne Kamera immer [code]true[/code].
static func is_near_view(viewer: Node, point: Vector3, margin: float) -> bool:
	_refresh(viewer)
	for plane in _planes:
		if plane.distance_to(point) > margin:
			return false
	return true


## Holt die Ebenen des Sichtkegels einmal je Physikbild.
static func _refresh(viewer: Node) -> void:
	var frame := Engine.get_physics_frames()
	if frame == _frame:
		return
	_frame = frame
	var camera := viewer.get_viewport().get_camera_3d() if viewer.is_inside_tree() else null
	_planes = camera.get_frustum() if camera else ([] as Array[Plane])
