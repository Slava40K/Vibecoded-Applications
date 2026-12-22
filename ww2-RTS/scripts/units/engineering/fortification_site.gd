class_name FortificationSite
extends EngineeringWork
## Baustelle einer Feldstellung der Pioniere: Nach [constant BUILD_TIME]
## Sekunden entstehen zwei Sandsackstellungen nebeneinander (je drei
## Deckungsplätze, Szene von "Graphics-Modelling"), mit der Front in
## Feindrichtung. Die Wegfindung wird dort neu berechnet
## ([signal GameEvents.world_geometry_changed_at]).
##
## Bis dahin entstehen die Säcke mit dem Fortschritt Lage für Lage, beide
## Stellungen abwechselnd, genau dort und so, wie sie fertig liegen werden.

## Bauzeit in Sekunden.
const BUILD_TIME: float = 20.0
## Szene einer Sandsackstellung (lokale −Z zum Feind, Deckung dahinter).
const SANDBAG_SCENE: String = "res://scenes/environment/sandbags.tscn"
## Seitlicher Abstand der beiden Stellungen von der Mitte (m).
const SEGMENT_OFFSET: float = 1.6

## Richtung zum Feind (waagerecht, normiert).
var _facing: Vector3
## Halbfertige Stellungen, je Stellung ein Modell (links, rechts).
var _segments: Array[MeshInstance3D] = []
## Form je Stellung ([SandbagMeshLibrary]), wie sie später die fertige Stellung wählt.
var _variants: Array[int] = []
## Zahl der sichtbaren Säcke je Stellung (-1 = noch nicht gebaut).
var _shown: Array[int] = []


## Erzeugt die Baustelle für [param squad] mit Front nach [param facing].
func _init(squad: Squad, facing: Vector3) -> void:
	super(squad)
	duration = BUILD_TIME
	var flat := Vector3(facing.x, 0.0, facing.z)
	_facing = flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD


## Richtet die Baustelle aus und legt die (noch leeren) Stellungen an.
func _ready() -> void:
	super()
	look_at(global_position + _facing, Vector3.UP)
	for offset in _segment_offsets():
		var segment := MeshInstance3D.new()
		segment.name = "Sandsaecke"
		segment.position = Vector3(offset, 0.0, 0.0)   # lokale X = seitlich (wie in _complete)
		add_child(segment)
		_segments.append(segment)
		_variants.append(SandbagMeshLibrary.choose(global_position + _side() * offset))
		_shown.append(-1)
	_update_progress_visual()


## Liefert die Richtung zum Feind.
func get_facing() -> Vector3:
	return _facing


## Siehe [method EngineeringWork._get_title].
func _get_title() -> String:
	return "Feldstellung"


## Zahl der Säcke, die bei [param progress] (0–1) insgesamt liegen.
static func bags_at(progress: float, segments: int = 2) -> int:
	return clampi(floori(clampf(progress, 0.0, 1.0) * float(SandbagMeshLibrary.bag_count() * segments)),
			0, SandbagMeshLibrary.bag_count() * segments)


## Liefert die Zahl der sichtbaren Säcke je Stellung (für Tests und Anzeige).
func get_visible_bags() -> Array[int]:
	var result: Array[int] = []
	for count in _shown:
		result.append(maxi(count, 0))
	return result


## Legt Sack für Sack auf, beide Stellungen abwechselnd: So wachsen sie
## gemeinsam Lage für Lage, wie die Prozentanzeige.
func _update_progress_visual() -> void:
	var total := bags_at(_progress, _segments.size())
	for index in _segments.size():
		# Sack Nr. 0, 2, 4 … links, 1, 3, 5 … rechts
		var count := (total - index + _segments.size() - 1) / _segments.size()
		if count == _shown[index]:
			continue
		_shown[index] = count
		_segments[index].mesh = SandbagMeshLibrary.build(_variants[index], count).commit(PropMaterials.get_material) \
				if count > 0 else null


## Seitliche Richtung der Baustelle (waagerecht, normiert).
func _side() -> Vector3:
	return _facing.cross(Vector3.UP).normalized()


## Seitliche Abstände der Stellungen von der Mitte.
func _segment_offsets() -> Array[float]:
	return [-SEGMENT_OFFSET, SEGMENT_OFFSET]


## Setzt die Sandsackstellungen unter die Wegfindung und meldet die Änderung.
func _complete() -> void:
	var nav := get_tree().get_first_node_in_group(NavRegion.GROUP) as Node3D
	var parent: Node = nav if nav else get_parent()
	var scene := load(SANDBAG_SCENE) as PackedScene
	if scene == null:
		return
	var side := _side()
	for offset in _segment_offsets():
		var segment := scene.instantiate() as Node3D
		segment.name = "Feldstellung"
		# Lage vor dem Einfügen setzen: Das Modell wählt seine Form beim Eintritt
		# in die Szene nach der Position, also dieselbe wie auf der Baustelle.
		var world := Transform3D(Basis.looking_at(_facing, Vector3.UP), global_position + side * offset)
		var parent_3d := parent as Node3D
		segment.transform = parent_3d.global_transform.affine_inverse() * world if parent_3d else world
		parent.add_child(segment, true)
	var half := Vector3(5.0, 2.0, 5.0)
	GameEvents.world_geometry_changed_at.emit(AABB(global_position - half, half * 2.0))
