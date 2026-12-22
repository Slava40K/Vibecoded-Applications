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
## Steht ein Soldat in der Flugbahn, trifft sie ihn direkt: Der Körper wird
## zerrissen ([method Soldier.receive_direct_hit]). Eine Sprenggranate
## explodiert dabei an ihm, eine Panzergranate fliegt weiter
## ([method ShellEffect.triggers_on_body]). Eigene Soldaten in der Flugbahn
## zählen wie bei Kugeln nicht. Auch für spätere Artilleriegeschosse gedacht.
##
## Die Leuchtspur zeichnet wie bei Kugeln der Empfänger von
## [signal GameEvents.bullet_path]; dieser Knoten hat keine eigene Optik. Die
## Flugzeit zählt Physikschritte, damit Pausen und beschleunigte Tests stimmen.

## Szenengruppe aller fliegenden Granaten.
const GROUP: StringName = &"tank_shells"
## Granate ohne Partei: trifft Soldaten beider Seiten direkt.
const NO_FACTION: int = -1
## Kommt die Granate der Körperachse so nahe (m), trifft sie direkt: Körper
## ([constant ShotResolver.BODY_RADIUS]) plus halbes Kaliber.
const DIRECT_HIT_RADIUS: float = ShotResolver.BODY_RADIUS + 0.04

## Start und Ziel der Flugbahn in Weltkoordinaten.
var _from: Vector3
var _to: Vector3
## Gesamte und bereits verstrichene Flugzeit in Sekunden.
var _flight_time: float = 0.0
var _elapsed: float = 0.0
## Wirkung am Ziel oder [code]null[/code] (die Granate verschwindet nur).
var _effect: ShellEffect
## Partei des Schützen oder [constant NO_FACTION].
var _faction: int = NO_FACTION


## Schießt eine Granate von [param from] nach [param to], die nach
## [param flight_time] Sekunden [param effect] auslöst, und hängt sie an
## [param world]. Soldaten der Partei [param faction] trifft sie im Flug nicht.
static func launch(world: Node, from: Vector3, to: Vector3, flight_time: float, effect: ShellEffect,
		faction: int = NO_FACTION) -> TankShell:
	var shell := TankShell.new()
	shell._from = from
	shell._to = to
	shell._flight_time = maxf(flight_time, 0.0)
	shell._effect = effect
	shell._faction = faction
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


## Bewegt die Granate, trifft Soldaten in der Flugbahn und löst am Ziel (oder
## an einem getroffenen Körper) ihre Wirkung aus.
func _physics_process(delta: float) -> void:
	var before := global_position
	_elapsed += delta
	var arrived := _elapsed >= _flight_time
	global_position = _to if arrived else _from.lerp(_to, _elapsed / _flight_time)
	var triggered := _strike_bodies(before, global_position)
	if not arrived and not triggered:
		return
	set_physics_process(false)
	if _effect:
		_effect.apply(global_position, _direction(), self)
	queue_free()


## Zerreißt die Soldaten, deren Körper auf der Strecke [param from]–[param to]
## liegt, der Reihe nach. Löst die Granate an einem Körper aus, bleibt sie dort
## und die Methode liefert [code]true[/code].
func _strike_bodies(from: Vector3, to: Vector3) -> bool:
	var struck: Array[Soldier] = []
	for node in get_tree().get_nodes_in_group(&"soldiers") + get_tree().get_nodes_in_group(Soldier.DOWNED_GROUP):
		var soldier := node as Soldier
		if soldier and not soldier.is_dead() and soldier.get_faction() != _faction \
				and LineOfSight.distance_to_body(from, to, soldier) <= DIRECT_HIT_RADIUS:
			struck.append(soldier)
	struck.sort_custom(func(a: Soldier, b: Soldier) -> bool:
		return from.distance_squared_to(a.global_position) < from.distance_squared_to(b.global_position))
	for soldier in struck:
		soldier.receive_direct_hit(_direction())
		if _effect and _effect.triggers_on_body():
			global_position = Geometry3D.get_closest_point_to_segment(LineOfSight.aim_point_of(soldier), from, to)
			return true
	return false


## Liefert die Flugrichtung.
func _direction() -> Vector3:
	var path := _to - _from
	return path.normalized() if path.length_squared() > 0.0001 else Vector3.FORWARD
