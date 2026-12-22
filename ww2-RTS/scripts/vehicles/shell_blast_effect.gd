class_name ShellBlastEffect
extends ShellEffect
## Sprenggranate: explodiert am Einschlag.
##
## Die Wirkung rechnet [GrenadeBlast] mit denselben Regeln wie bei
## Handgranaten (Todesradius, Splitter, Niederhaltung, Schutz durch Gelände
## und Mauern, umfallende Bäume und Zäune), nur mit den größeren Radien der
## Granate. Die Splitter treffen jede Partei.

## Höhe des Sprengpunkts über dem Einschlag in Metern, damit der Boden am
## Einschlag die Splitter nicht selbst abfängt.
const BURST_HEIGHT: float = 0.3

## Wirkung der Granate.
var _data: GrenadeData
## Zufallsgenerator der Wirkung.
var _rng: RandomNumberGenerator


## Erzeugt die Wirkung für die Sprengladung [param data].
func _init(data: GrenadeData, rng: RandomNumberGenerator = null) -> void:
	_data = data
	_rng = rng


## Der Aufschlagzünder löst auch an einem Körper aus.
func triggers_on_body() -> bool:
	return true


## Meldet die Explosion und verteilt den Schaden.
func apply(point: Vector3, _direction: Vector3, world: Node3D) -> void:
	var center := point + Vector3.UP * BURST_HEIGHT
	GameEvents.explosion.emit(center, _data.power)
	GrenadeBlast.new(world.get_world_3d().direct_space_state, _rng).apply(center, _data, world.get_tree())
