class_name FortificationSite
extends EngineeringWork
## Baustelle einer Feldstellung der Pioniere: Nach [constant BUILD_TIME]
## Sekunden entstehen zwei Sandsackstellungen nebeneinander (je drei
## Deckungsplätze, Szene von "Graphics-Modelling"), mit der Front in
## Feindrichtung. Die Wegfindung wird dort neu berechnet
## ([signal GameEvents.world_geometry_changed_at]).
##
## Bis dahin wächst ein Erdwall als Platzhalter mit dem Fortschritt.

## Bauzeit in Sekunden.
const BUILD_TIME: float = 20.0
## Szene einer Sandsackstellung (lokale −Z zum Feind, Deckung dahinter).
const SANDBAG_SCENE: String = "res://scenes/environment/sandbags.tscn"
## Seitlicher Abstand der beiden Stellungen von der Mitte (m).
const SEGMENT_OFFSET: float = 1.6
## Größe des Platzhalter-Erdwalls (m).
const MOUND_SIZE: Vector3 = Vector3(6.2, 0.9, 0.7)

## Richtung zum Feind (waagerecht, normiert).
var _facing: Vector3
## Platzhalter-Erdwall.
var _mound: MeshInstance3D


## Erzeugt die Baustelle für [param squad] mit Front nach [param facing].
func _init(squad: Squad, facing: Vector3) -> void:
	super(squad)
	duration = BUILD_TIME
	var flat := Vector3(facing.x, 0.0, facing.z)
	_facing = flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD


## Richtet die Baustelle aus und legt den Erdwall an.
func _ready() -> void:
	super()
	look_at(global_position + _facing, Vector3.UP)
	_mound = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = MOUND_SIZE
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.42, 0.34, 0.24)
	box.material = material
	_mound.mesh = box
	add_child(_mound)
	_update_progress_visual()


## Liefert die Richtung zum Feind.
func get_facing() -> Vector3:
	return _facing


## Siehe [method EngineeringWork._get_title].
func _get_title() -> String:
	return "Feldstellung"


## Lässt den Erdwall mit dem Fortschritt wachsen.
func _update_progress_visual() -> void:
	if _mound:
		var height := maxf(0.05, MOUND_SIZE.y * _progress)
		_mound.scale = Vector3(1.0, height / MOUND_SIZE.y, 1.0)
		_mound.position.y = height / 2.0


## Setzt die Sandsackstellungen unter die Wegfindung und meldet die Änderung.
func _complete() -> void:
	var nav := get_tree().get_first_node_in_group(NavRegion.GROUP) as Node3D
	var parent: Node = nav if nav else get_parent()
	var scene := load(SANDBAG_SCENE) as PackedScene
	if scene == null:
		return
	var side := _facing.cross(Vector3.UP).normalized()
	for offset in [-SEGMENT_OFFSET, SEGMENT_OFFSET]:
		var segment := scene.instantiate() as Node3D
		segment.name = "Feldstellung"
		parent.add_child(segment, true)
		segment.global_position = global_position + side * offset
		segment.look_at(segment.global_position + _facing, Vector3.UP)
	var half := Vector3(5.0, 2.0, 5.0)
	GameEvents.world_geometry_changed_at.emit(AABB(global_position - half, half * 2.0))
