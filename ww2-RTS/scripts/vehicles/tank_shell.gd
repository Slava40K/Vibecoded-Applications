class_name TankShell
extends Node3D
## Eine Granate im Flug von der Mündung zum Einschlag.
##
## Kugeln der Handwaffen treffen sofort; eine Granate braucht auf 300 m rund
## eine halbe Sekunde. So lange lebt dieser Knoten, dann wendet er seine
## Wirkung an ([ShellEffect], Strategy) und entfernt sich. Wohin die Granate
## fliegt, steht beim Abschuss fest ([TankMainGun]); wer bis zum Einschlag
## weggelaufen ist, ist der Sprengwirkung entkommen.
##
## Die Leuchtspur zeichnet wie bei Kugeln der Empfänger von
## [signal GameEvents.bullet_path]; dieser Knoten hat keine eigene Optik. Die
## Flugzeit zählt Physikschritte, damit Pausen und beschleunigte Tests stimmen.

## Szenengruppe aller fliegenden Granaten.
const GROUP: StringName = &"tank_shells"

## Start und Ziel der Flugbahn in Weltkoordinaten.
var _from: Vector3
var _to: Vector3
## Gesamte und bereits verstrichene Flugzeit in Sekunden.
var _flight_time: float = 0.0
var _elapsed: float = 0.0
## Wirkung am Ziel oder [code]null[/code] (die Granate verschwindet nur).
var _effect: ShellEffect


## Schießt eine Granate von [param from] nach [param to], die nach
## [param flight_time] Sekunden [param effect] auslöst, und hängt sie an
## [param world].
static func launch(world: Node, from: Vector3, to: Vector3, flight_time: float, effect: ShellEffect) -> TankShell:
	var shell := TankShell.new()
	shell._from = from
	shell._to = to
	shell._flight_time = maxf(flight_time, 0.0)
	shell._effect = effect
	world.add_child(shell)
	shell.global_position = from
	return shell


## Meldet die Granate in ihrer Gruppe an.
func _ready() -> void:
	add_to_group(GROUP)


## Liefert den Punkt, an dem die Granate einschlägt.
func get_impact_point() -> Vector3:
	return _to


## Liefert die verbleibende Flugzeit in Sekunden.
func get_time_left() -> float:
	return maxf(_flight_time - _elapsed, 0.0)


## Bewegt die Granate und löst am Ziel ihre Wirkung aus.
func _physics_process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < _flight_time:
		global_position = _from.lerp(_to, _elapsed / _flight_time)
		return
	global_position = _to
	set_physics_process(false)
	if _effect:
		var path := _to - _from
		_effect.apply(_to, path.normalized() if path.length_squared() > 0.0001 else Vector3.FORWARD, self)
	queue_free()
