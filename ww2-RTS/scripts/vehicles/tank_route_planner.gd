class_name TankRoutePlanner
extends RefCounted
## Plant den Fahrweg eines Panzers.
##
## Der Weg kommt aus dem Wegenetz der Infanterie (NavigationServer). Zwei
## Schritte passen ihn an den Panzer an:
## - [method straighten]: Das Wegenetz führt um Zäune und Bäume herum, die ein
##   Panzer niederwalzt. Zwischenpunkte entfallen deshalb, wenn die gerade
##   Strecke frei von festen Hindernissen ist ([method is_segment_free]).
## - [method widen_corners]: Weil ein Panzer viel breiter ist als ein Soldat,
##   werden die verbleibenden Ecken nach außen geschoben. Ein Weg biegt immer
##   um das Hindernis herum ab, das auf der Innenseite der Kurve liegt.
## Ohne Wegenetz fährt der Panzer die gerade Strecke.

## So weit (m) werden Ecken des Wegs vom Hindernis weggeschoben.
const CORNER_CLEARANCE: float = 2.4
## Wegpunkte, die näher (m) am vorigen liegen, entfallen.
const MIN_SEGMENT: float = 1.5
## Unterhalb dieser Länge der Summe beider Schenkelrichtungen gilt ein
## Wegpunkt als gerade durchfahren (keine Ecke).
const STRAIGHT_LIMIT: float = 0.2
## Breite (m) des Korridors ohne Angabe und Zuschlag auf die Wannenbreite.
const DEFAULT_WIDTH: float = 3.6
const WIDTH_MARGIN: float = 0.6
## Der Korridor wird in Abschnitten dieser Länge (m) geprüft.
const CORRIDOR_STEP: float = 12.0
## Der Korridor reicht so weit (m) unter und über die Verbindungslinie, damit
## Bodenwellen kein Hindernis verbergen.
const CORRIDOR_BELOW: float = 1.5
const CORRIDOR_ABOVE: float = 3.5
## Höchstzahl der Körper je Abschnitt.
const CORRIDOR_HITS: int = 32

## Breite des freizuhaltenden Korridors (m).
var _width: float
## Körper, die nicht als Hindernis zählen (der eigene Panzer).
var _ignored: Array[RID]


## Erzeugt den Planer für ein Fahrzeug der Breite [param vehicle_width];
## [param ignored] sind die Körper des Fahrzeugs selbst.
func _init(vehicle_width: float = DEFAULT_WIDTH - WIDTH_MARGIN, ignored: Array[RID] = []) -> void:
	_width = vehicle_width + WIDTH_MARGIN
	_ignored = ignored


## Liefert den Fahrweg von [param from] nach [param to] in der Welt von
## [param node] als Folge von Wegpunkten (der Start ist nicht enthalten, das
## Ziel ist der letzte Punkt).
func plan(node: Node3D, from: Vector3, to: Vector3) -> PackedVector3Array:
	var path := PackedVector3Array()
	var map := node.get_world_3d().navigation_map
	if map.is_valid() and NavigationServer3D.map_get_iteration_id(map) != 0:
		path = NavigationServer3D.map_get_path(map, from, to, true)
	if path.size() < 2:
		return PackedVector3Array([to])
	var space := node.get_world_3d().direct_space_state
	var is_free := func(a: Vector3, b: Vector3) -> bool: return is_segment_free(space, a, b)
	path = widen_corners(straighten(simplify(path, MIN_SEGMENT), is_free), CORNER_CLEARANCE)
	path.remove_at(0)
	return path


## Liefert [code]true[/code], wenn der Korridor von [param a] nach [param b]
## frei von festen Hindernissen ist. Gelände zählt nicht, ebenso wenig Zäune
## und Bäume ([Destructible]), die der Panzer niederwalzt.
func is_segment_free(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	var flat := _flat(b - a)
	var length := flat.length()
	if length < 0.01:
		return true
	var heading := Basis.looking_at(flat / length, Vector3.UP)
	var shape := BoxShape3D.new()
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = PhysicsLayers.WORLD | PhysicsLayers.DESTRUCTIBLE
	query.exclude = _ignored
	var done := 0.0
	while done < length:
		var piece := minf(CORRIDOR_STEP, length - done)
		var middle := a.lerp(b, (done + piece * 0.5) / length)
		middle.y += (CORRIDOR_ABOVE - CORRIDOR_BELOW) * 0.5
		shape.size = Vector3(_width, CORRIDOR_ABOVE + CORRIDOR_BELOW, piece)
		query.transform = Transform3D(heading, middle)
		for hit in space.intersect_shape(query, CORRIDOR_HITS):
			var collider := hit["collider"] as Node
			if collider and not collider is Destructible and not TankGroundProbe.is_ground(collider):
				return false
		done += piece
	return true


## Kürzt [param path] ab: Von jedem Punkt geht es direkt zum fernsten späteren
## Punkt, zu dem [param is_free] (Aufruf mit zwei Punkten, liefert
## [code]bool[/code]) die gerade Strecke freigibt. Start und Ziel bleiben.
static func straighten(path: PackedVector3Array, is_free: Callable) -> PackedVector3Array:
	if path.size() <= 2:
		return path
	var result := PackedVector3Array([path[0]])
	var at := 0
	while at < path.size() - 1:
		var next := at + 1
		for candidate in range(path.size() - 1, at + 1, -1):
			if is_free.call(path[at], path[candidate]):
				next = candidate
				break
		result.append(path[next])
		at = next
	return result


## Entfernt aus [param path] Wegpunkte, die näher als [param min_segment]
## Meter am vorigen liegen. Start und Ziel bleiben erhalten.
static func simplify(path: PackedVector3Array, min_segment: float) -> PackedVector3Array:
	if path.size() <= 2:
		return path
	var result := PackedVector3Array([path[0]])
	for i in range(1, path.size() - 1):
		if _flat(path[i] - result[result.size() - 1]).length() >= min_segment:
			result.append(path[i])
	var last := path[path.size() - 1]
	if result.size() > 1 and _flat(last - result[result.size() - 1]).length() < min_segment:
		result.remove_at(result.size() - 1)  # der letzte Zwischenpunkt liegt schon am Ziel
	result.append(last)
	return result


## Schiebt jede Ecke von [param path] um bis zu [param clearance] Meter zur
## Außenseite der Kurve. Start, Ziel und gerade durchfahrene Punkte bleiben.
static func widen_corners(path: PackedVector3Array, clearance: float) -> PackedVector3Array:
	var result := path.duplicate()
	for i in range(1, path.size() - 1):
		var back := _flat(path[i - 1] - path[i]).normalized()
		var ahead := _flat(path[i + 1] - path[i]).normalized()
		var inside := back + ahead   # zeigt zwischen beide Schenkel, also zum Hindernis
		var sharpness := inside.length()
		if sharpness < STRAIGHT_LIMIT:
			continue
		result[i] = path[i] - inside / sharpness * clearance * minf(sharpness, 1.0)
	return result


## Liefert [param v] ohne Höhenanteil.
static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
