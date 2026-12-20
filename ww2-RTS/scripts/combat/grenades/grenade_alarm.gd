class_name GrenadeAlarm
extends RefCounted
## Warnt Soldaten vor einer gelandeten Granate.
##
## Wer die Landestelle sehen kann (oder sie aus nächster Nähe hört) und im
## Gefahrenbereich ist, reagiert nach einer kurzen Schrecksekunde und sucht
## Deckung ([method Soldier.notice_grenade], Ziel: [GrenadeEscape]). Das gilt
## für beide Parteien, also auch für Kameraden des Werfers.

## Über den Splitterradius hinaus reagieren Soldaten noch in diesem Abstand (m).
const NOTICE_MARGIN: float = 4.0
## So nah (m) wird eine Granate immer bemerkt (Aufschlag, Klappern).
const ALWAYS_NOTICE_DISTANCE: float = 3.0
## Schrecksekunde: kürzeste und längste Reaktionszeit (s).
const REACTION_MIN: float = 0.3
const REACTION_MAX: float = 0.9
## Die Landestelle wird so hoch über dem Boden angepeilt (m).
const SIGHT_POINT_HEIGHT: float = 0.15

## Sichtlinien-Dienst.
var _los: LineOfSight
## Zufallsgenerator für die Reaktionszeit.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Erzeugt den Dienst für den Physikraum [param space].
func _init(space: PhysicsDirectSpaceState3D) -> void:
	_los = LineOfSight.new(space)
	_rng.randomize()


## Warnt alle Soldaten, die [param grenade] bemerken.
func raise(grenade: Grenade) -> void:
	var data := grenade.get_data()
	var point := grenade.global_position
	var reach := data.wound_radius + NOTICE_MARGIN
	for node in grenade.get_tree().get_nodes_in_group(&"soldiers"):
		var soldier := node as Soldier
		if soldier == null or not soldier.is_alive():
			continue
		var distance := Vector2(soldier.global_position.x - point.x, soldier.global_position.z - point.z).length()
		if distance > reach:
			continue
		if distance > ALWAYS_NOTICE_DISTANCE and not _sees(soldier, point):
			continue
		var delay := _rng.randf_range(REACTION_MIN, REACTION_MAX)
		if delay < grenade.get_fuse_left():
			soldier.notice_grenade(point, data, grenade.get_fuse_left(), delay)


## Liefert [code]true[/code], wenn [param soldier] die Stelle [param point] sieht.
func _sees(soldier: Soldier, point: Vector3) -> bool:
	var target := point + Vector3.UP * SIGHT_POINT_HEIGHT
	var hit := _los.trace_between(LineOfSight.eye_of(soldier), target, LineOfSight.peek_radius_of(soldier), 0.3)
	return not hit.is_hit or hit.collider is Destructible
