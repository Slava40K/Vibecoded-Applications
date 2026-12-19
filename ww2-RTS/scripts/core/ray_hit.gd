class_name RayHit
extends RefCounted
## Unveränderliches Ergebnis eines Strahltests (Wertobjekt).
##
## Ersetzt das untypisierte [Dictionary] von
## [method PhysicsDirectSpaceState3D.intersect_ray], damit Aufrufer mit
## klar benannten, typisierten Eigenschaften arbeiten.

## [code]true[/code], wenn der Strahl etwas getroffen hat.
var is_hit: bool:
	get:
		return _collider != null

## Getroffener Punkt in Weltkoordinaten (nur gültig, wenn [member is_hit]).
var position: Vector3:
	get:
		return _position

## Getroffenes Objekt oder [code]null[/code].
var collider: Object:
	get:
		return _collider

## Richtung des Strahls (normiert), nützlich z. B. als Fallrichtung.
var direction: Vector3:
	get:
		return _direction

var _position: Vector3
var _collider: Object
var _direction: Vector3


## Erzeugt ein Ergebnis. Ein leeres [param result] bedeutet "kein Treffer".
func _init(result: Dictionary = {}, ray_direction: Vector3 = Vector3.ZERO) -> void:
	_direction = ray_direction
	if result.is_empty():
		return
	_position = result["position"]
	_collider = result["collider"]
