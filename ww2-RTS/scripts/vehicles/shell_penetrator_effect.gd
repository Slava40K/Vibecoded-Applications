class_name ShellPenetratorEffect
extends ShellEffect
## Panzergranate, die einen Panzer trifft: Die Panzerung entscheidet, ob sie
## durchschlägt ([method Tank.receive_shell]).

## Der getroffene Panzer. Untypisiert, weil er während des Flugs gelöscht
## worden sein kann.
var _target: Variant
## Durchschlag in Millimetern.
var _penetration: float


## Erzeugt die Wirkung auf [param target] mit [param penetration] Millimetern
## Durchschlag.
func _init(target: Tank, penetration: float) -> void:
	_target = target
	_penetration = penetration


## Übergibt den Treffer an den Panzer. Gibt es ihn nicht mehr, schlägt die
## Granate nur ein.
func apply(point: Vector3, direction: Vector3, _world: Node3D) -> void:
	if is_instance_valid(_target):
		(_target as Tank).receive_shell(_penetration, direction, point)
	else:
		GameEvents.bullet_impact.emit(point, Surface.GROUND)
