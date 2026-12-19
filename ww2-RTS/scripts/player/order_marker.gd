class_name OrderMarker
extends Node3D
## Kurz aufleuchtender Ring mit Pfeil am Zielpunkt eines Bewegungsbefehls.
##
## Entwurfsmuster: [b]Prototype[/b]. Der [PlayerController] baut einmal
## einen Prototyp ([method create_prototype]) und erzeugt für jeden Befehl
## eine Kopie mit [method spawn_copy]. Jede Kopie erhält ein eigenes
## Material, damit das Ausblenden einer Markierung die anderen nicht berührt.

## Farbe der Markierung.
const COLOR: Color = Color(0.5, 1.0, 0.5, 0.9)
## Dauer des Ausblendens in Sekunden.
const FADE_DURATION: float = 0.8
## Höhe über dem Boden in Metern (gegen Flackern).
const GROUND_OFFSET: float = 0.1

## Material der Markierung (pro Kopie eigenständig).
var _material: StandardMaterial3D


## Baut den Prototyp mit Ring und Pfeil auf. Der Prototyp selbst wird nie
## angezeigt, sondern nur kopiert.
static func create_prototype() -> OrderMarker:
	var marker := OrderMarker.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.6
	torus.outer_radius = 1.9
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	ring.mesh = torus
	ring.scale = Vector3(1.0, 0.1, 1.0)
	marker.add_child(ring)

	var box := BoxMesh.new()
	box.size = Vector3(0.25, 0.05, 2.5)
	var arrow := MeshInstance3D.new()
	arrow.name = "Arrow"
	arrow.mesh = box
	arrow.position = Vector3(0.0, 0.05, -2.8)
	marker.add_child(arrow)
	return marker


## Erzeugt eine Kopie dieses Prototyps unter [param parent] an
## [param world_position], ausgerichtet nach [param facing], und blendet sie aus.
func spawn_copy(parent: Node, world_position: Vector3, facing: Vector3) -> OrderMarker:
	var copy := duplicate() as OrderMarker
	copy._apply_unique_material()
	parent.add_child(copy)
	copy.global_position = world_position + Vector3.UP * GROUND_OFFSET
	copy.rotation.y = atan2(-facing.x, -facing.z)
	copy._fade_out()
	return copy


## Weist allen Netzen dieser Kopie ein eigenes, halbtransparentes Material zu.
func _apply_unique_material() -> void:
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_color = COLOR
	for child in get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).material_override = _material


## Blendet die Markierung aus und entfernt sie danach.
func _fade_out() -> void:
	var tween := create_tween()
	tween.tween_property(_material, "albedo_color:a", 0.0, FADE_DURATION)
	tween.tween_callback(queue_free)
