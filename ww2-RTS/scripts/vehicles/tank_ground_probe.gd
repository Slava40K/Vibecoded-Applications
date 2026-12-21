class_name TankGroundProbe
extends RefCounted
## Tastet den Boden unter einem Panzer ab und liefert Höhe und Neigung.
##
## Vier Messpunkte liegen unter den Enden beider Ketten. Gemessen wird mit
## Strahlen nach unten; es zählt nur Gelände (Gruppen [code]terrain[/code] und
## [code]ground[/code]), damit der Panzer nicht auf Sandsäcke, Wracks oder
## Häuser klettert. Über schmalen Gräben trägt jeweils die höhere Kette.

## Die Strahlen beginnen so weit (m) über dem Panzer und reichen so tief.
const PROBE_UP: float = 2.5
const PROBE_DOWN: float = 6.0
## Messpunkte in Längsrichtung: Anteil der halben Wannenlänge.
const LENGTH_FRACTION: float = 0.8
## Gruppen der Kollisionskörper, die als Boden zählen.
const GROUND_GROUPS: Array[StringName] = [&"terrain", &"ground"]

## Halbe Spurweite und halbe Messlänge in Metern.
var _half_width: float
var _half_length: float
## Körper, die die Strahlen übergehen (der eigene Panzer).
var _exclude: Array[RID] = []


## Erzeugt den Taster für einen Panzer mit dem Bauplan [param blueprint];
## [param own_body] wird von den Strahlen übergangen.
func _init(blueprint: TankBlueprint, own_body: CollisionObject3D = null) -> void:
	_half_width = blueprint.track_center
	_half_length = blueprint.hull_length * 0.5 * LENGTH_FRACTION
	if own_body:
		_exclude.append(own_body.get_rid())


## Liefert die Lage einer Wanne am Ort [param position] mit der Fahrtrichtung
## [param yaw] (Bogenmaß, 0 = nach −Z): Der Ursprung liegt auf dem Boden, die
## Basis ist nach dem Gelände geneigt. Findet kein Strahl Boden, bleibt die
## Höhe von [param position] und die Wanne steht waagerecht.
func pose_at(space: PhysicsDirectSpaceState3D, position: Vector3, yaw: float) -> Transform3D:
	var heading := Basis(Vector3.UP, yaw)
	var front := -heading.z * _half_length
	var right := heading.x * _half_width
	var fl := _height(space, position + front - right, position.y)
	var fr := _height(space, position + front + right, position.y)
	var rl := _height(space, position - front - right, position.y)
	var rr := _height(space, position - front + right, position.y)
	var front_height := maxf(fl, fr)
	var rear_height := maxf(rl, rr)
	var pitch := atan2(front_height - rear_height, _half_length * 2.0)
	var roll := atan2(maxf(fr, rr) - maxf(fl, rl), _half_width * 2.0)
	var basis := heading * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)
	return Transform3D(basis, Vector3(position.x, (front_height + rear_height) * 0.5, position.z))


## Liefert die Bodenhöhe unter [param point] oder [param fallback], wenn dort
## kein Gelände liegt.
func _height(space: PhysicsDirectSpaceState3D, point: Vector3, fallback: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * PROBE_UP, point + Vector3.DOWN * PROBE_DOWN,
			PhysicsLayers.WORLD)
	var exclude := _exclude.duplicate()
	for attempt in 4:
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return fallback
		var collider := hit["collider"] as Node
		if collider and is_ground(collider):
			return (hit["position"] as Vector3).y
		exclude.append(hit["rid"])   # kein Boden: darunter weitersuchen
	return fallback


## Liefert [code]true[/code], wenn [param collider] zum Gelände gehört.
static func is_ground(collider: Node) -> bool:
	for group in GROUND_GROUPS:
		if collider.is_in_group(group):
			return true
	return false
