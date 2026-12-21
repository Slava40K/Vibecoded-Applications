class_name ShellImpactEffect
extends ShellEffect
## Granate ohne Sprengwirkung, die irgendwo einschlägt: eine Panzergranate,
## die ihr Ziel verfehlt hat oder vorher an einem Hindernis hängen bleibt.
## Sie hinterlässt nur einen Einschlag und wirft einen getroffenen Baum oder
## Zaun um.

## Oberfläche am Einschlag (siehe [Surface]).
var _surface: StringName
## Getroffenes Objekt. Untypisiert, weil es während des Flugs gelöscht worden
## sein kann.
var _collider: Variant


## Erzeugt die Wirkung für einen Einschlag auf [param collider].
func _init(collider: Object) -> void:
	_collider = collider
	_surface = Surface.of(collider) if collider else Surface.GROUND


## Meldet den Einschlag und wirft zerstörbare Objekte um.
func apply(point: Vector3, direction: Vector3, _world: Node3D) -> void:
	GameEvents.bullet_impact.emit(point, _surface)
	if is_instance_valid(_collider) and _collider is Destructible:
		(_collider as Destructible).knock_down(direction)
