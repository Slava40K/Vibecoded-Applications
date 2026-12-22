class_name NavSourceCache
extends RefCounted
## Hält die Kollisionsgeometrie für das Navigationsnetz in Stücken vor.
##
## [NavRegion] las früher bei jeder Änderung die ganze Karte neu ein (rund
## 2,4 Mio. Dreiecke, 150 bis 350 ms in einem einzigen Bild) und gab jeder
## Kachel beim Backen die ganze Karte mit. Diese Klasse merkt sich die
## Geometrie stattdessen je Baustein (Entwurfsmuster [b]Cache[/b] mit
## gezielter Erneuerung):
## - Jeder [StaticBody3D] (Haus, Baum, Zaun, Feldstellung) ist ein Stück. Ihn
##   liest der NavigationServer selbst ein, nur eben einzeln.
## - Ein [StaticBody3D], der nur aus Dreiecksformen
##   ([ConcavePolygonShape3D]) besteht, wird je Form ein Stück. Das betrifft
##   das Gelände: ein einziger Körper mit einer Form je Geländekachel.
##
## [method refresh_within] liest nur Stücke neu ein, die einen gemeldeten
## Bereich berühren, neu sind, sich bewegt oder ihre Form gewechselt haben.
## Wer Geometrie an Ort und Stelle ändert, muss den Bereich also melden
## ([signal GameEvents.world_geometry_changed_at]); neue, entfernte,
## verschobene und abgeschaltete Körper erkennt der Abgleich selbst.
## [method source_for] stellt für eine Kachel nur die Stücke zusammen, die
## ihren Backbereich berühren. Das Ergebnis im Backbereich ist dasselbe wie
## beim Einlesen der ganzen Karte, denn was außerhalb liegt, schneidet das
## Backen ohnehin weg.
##
## Voraussetzung: Die Vorlage liest nur Kollisionskörper ein
## ([constant NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS]), und zwar die
## Nachfahren des Wurzelknotens
## ([constant NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN]). So sind
## beide Karten des Spiels eingestellt. Sichtbare Netze, [GridMap] und
## [NavigationObstacle3D] liest diese Klasse nicht ein; bei einer anderen
## Einstellung meldet sie einen Fehler.

## Gruppe, in der kurzzeitig genau der Körper steht, der gerade eingelesen wird.
const SCAN_GROUP: StringName = &"_nav_source_scan"
## Klasse der Knoten, die eingelesen werden.
const BODY_CLASS: String = "StaticBody3D"
## Spielraum in Metern beim Vergleich von Stück und Bereich (Rundungsfehler).
const TOUCH_MARGIN: float = 0.01


## Ein eingelesenes Stück Geometrie mit allem, woran sich erkennen lässt, ob es noch gilt.
class Piece extends RefCounted:
	## Dreiecke des Stücks im Koordinatensystem des Wurzelknotens.
	var geometry: NavigationMeshSourceGeometryData3D
	## Umschließender Quader von [member geometry].
	var bounds: AABB
	## Lage des Körpers (oder der Form) in der Welt beim Einlesen.
	var placement: Transform3D
	## Die eingelesene Form; nur bei Stücken, die eine einzelne Form sind.
	var shape: Shape3D


## Knoten, dessen Nachfahren eingelesen werden.
var _root: Node3D
## Einstellungen zum Einlesen (Kollisionsmaske).
var _settings: NavigationMesh
## Kopie von [member _settings], die nur die Knoten in [constant SCAN_GROUP] einliest.
var _single_body_settings: NavigationMesh
## Kennung des Körpers (bei einzelnen Formen: des Knotens der Form) -> Stück.
var _pieces: Dictionary[int, Piece] = {}


## Legt den Vorrat für die Nachfahren von [param root] an; [param settings]
## bestimmt wie beim NavigationServer, welche Körper zählen.
func _init(root: Node3D, settings: NavigationMesh) -> void:
	_root = root
	_settings = settings
	if settings.geometry_parsed_geometry_type != NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS \
			or settings.geometry_source_geometry_mode != NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN:
		push_error("NavSourceCache liest nur Kollisionskörper unter dem Wurzelknoten ein; die Vorlage verlangt etwas anderes.")
	_single_body_settings = settings.duplicate()
	_single_body_settings.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_EXPLICIT
	_single_body_settings.geometry_source_group_name = SCAN_GROUP


## Liest alles neu ein.
func refresh_all() -> void:
	_pieces.clear()
	_refresh([])


## Liest die Stücke neu ein, die einen der Quader in [param areas] berühren,
## dazu alle neuen, bewegten und solche mit gewechselter Form. Verschwundene
## Stücke fallen weg.
func refresh_within(areas: Array[AABB]) -> void:
	_refresh(areas)


## Geometrie aller Stücke, die [param box] berühren, als Vorlage zum Backen.
## Liefert jedes Mal ein neues Objekt: Ein laufendes Backen im Hintergrund
## liest seines weiter, während hier schon das nächste entsteht.
func source_for(box: AABB) -> NavigationMeshSourceGeometryData3D:
	var result := NavigationMeshSourceGeometryData3D.new()
	var grown := box.grow(TOUCH_MARGIN)
	for piece: Piece in _pieces.values():
		if piece.bounds.intersects(grown):
			result.merge(piece.geometry)
	return result


## Umschließender Quader aller Stücke (leer, wenn es keine gibt).
func get_bounds() -> AABB:
	var result := AABB()
	var first := true
	for piece: Piece in _pieces.values():
		result = piece.bounds if first else result.merge(piece.bounds)
		first = false
	return result


## Anzahl der Stücke (für Diagnose und Tests).
func get_piece_count() -> int:
	return _pieces.size()


## Gleicht den Vorrat mit dem Szenenbaum ab; siehe [method refresh_within].
func _refresh(areas: Array[AABB]) -> void:
	var to_root := _root.global_transform.affine_inverse()
	var mask := _settings.geometry_collision_mask
	var grown: Array[AABB] = []
	for area in areas:
		grown.append(area.grow(TOUCH_MARGIN))
	var current: Dictionary[int, Piece] = {}
	for body: StaticBody3D in _root.find_children("*", BODY_CLASS, true, false):
		if body.collision_layer & mask == 0:
			continue  # Liest auch der NavigationServer nicht ein (z. B. umgestürzter Baum).
		if _is_only_triangle_shapes(body):
			_keep_shapes(body, to_root, grown, current)
		else:
			_keep_body(body, grown, current)
	_pieces = current


## Übernimmt das Stück für [param body] nach [param current]: das gemerkte,
## solange es noch gilt, sonst ein neu eingelesenes. Körper ohne Geometrie
## bekommen kein Stück und werden bei jedem Abgleich neu geprüft.
func _keep_body(body: StaticBody3D, areas: Array[AABB], current: Dictionary[int, Piece]) -> void:
	var key := body.get_instance_id()
	var placement := body.global_transform
	var piece: Piece = _pieces.get(key)
	if piece == null or piece.placement != placement or _touches_any(piece.bounds, areas):
		piece = _make_piece(_read_body(body), placement, null)
	if piece != null:
		current[key] = piece


## Wie [method _keep_body], aber für jede Form von [param body] einzeln.
## [param to_root] rechnet Weltkoordinaten in die des Wurzelknotens um.
func _keep_shapes(body: StaticBody3D, to_root: Transform3D, areas: Array[AABB],
		current: Dictionary[int, Piece]) -> void:
	var body_placement := body.global_transform
	for owner_id in body.get_shape_owners():
		if body.is_shape_owner_disabled(owner_id):
			continue
		var shape := body.shape_owner_get_shape(owner_id, 0) as ConcavePolygonShape3D
		var key := body.shape_owner_get_owner(owner_id).get_instance_id()
		var placement := body_placement * body.shape_owner_get_transform(owner_id)
		var piece: Piece = _pieces.get(key)
		if piece == null or piece.shape != shape or piece.placement != placement \
				or _touches_any(piece.bounds, areas):
			var geometry := NavigationMeshSourceGeometryData3D.new()
			geometry.add_faces(shape.get_faces(), to_root * placement)
			piece = _make_piece(geometry, placement, shape)
		if piece != null:
			current[key] = piece


## Lässt den NavigationServer genau [param body] einlesen (ohne Kindknoten;
## die Formen eines Körpers gehören zum Körper selbst).
func _read_body(body: StaticBody3D) -> NavigationMeshSourceGeometryData3D:
	var geometry := NavigationMeshSourceGeometryData3D.new()
	body.add_to_group(SCAN_GROUP)
	NavigationServer3D.parse_source_geometry_data(_single_body_settings, geometry, _root)
	body.remove_from_group(SCAN_GROUP)
	return geometry


## Baut das Stück zu [param geometry]; [code]null[/code], wenn sie leer ist.
func _make_piece(geometry: NavigationMeshSourceGeometryData3D, placement: Transform3D, shape: Shape3D) -> Piece:
	if not geometry.has_data():
		return null
	var piece := Piece.new()
	piece.geometry = geometry
	piece.bounds = geometry.get_bounds()
	piece.placement = placement
	piece.shape = shape
	return piece


## Besteht [param body] nur aus einzelnen Dreiecksformen (wie das Gelände)?
## Dann lohnt es sich, jede Form für sich vorzuhalten.
func _is_only_triangle_shapes(body: StaticBody3D) -> bool:
	var owners := body.get_shape_owners()
	if owners.size() < 2:
		return false
	for owner_id in owners:
		if body.is_shape_owner_disabled(owner_id):
			continue
		if body.shape_owner_get_shape_count(owner_id) != 1 \
				or not body.shape_owner_get_shape(owner_id, 0) is ConcavePolygonShape3D:
			return false
	return true


## Berührt [param bounds] einen der Quader in [param areas]?
func _touches_any(bounds: AABB, areas: Array[AABB]) -> bool:
	for area in areas:
		if bounds.intersects(area):
			return true
	return false
