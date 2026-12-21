class_name CombatTarget
extends Object
## Ziele der Panzerwaffen einheitlich behandeln: Soldaten und Panzer.
##
## Die Infanterie schießt nur auf [Soldier]. Ein Panzer bekämpft Soldaten und
## andere [Tank]s; diese Hilfsklasse beantwortet für beide dieselben Fragen
## (lebt es noch, wem gehört es, wohin wird gezielt), damit Zielwahl und
## Waffenstationen keine Fallunterscheidungen brauchen.
##
## Die Klasse wird nie instanziiert; sie dient nur als Namensraum.


## Liefert [code]true[/code], wenn [param target] noch bekämpft werden kann.
## Absichtlich untypisiert: Ein bereits gelöschtes Objekt darf erst nach
## [method @GlobalScope.is_instance_valid] angesprochen werden.
static func is_alive(target: Variant) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if target is Soldier:
		return (target as Soldier).is_alive()
	if target is Tank:
		return (target as Tank).is_alive()
	return false


## Liefert die Partei von [param target].
static func faction_of(target: Node3D) -> Faction.Id:
	if target is Tank:
		return (target as Tank).get_faction()
	return (target as Soldier).get_faction()


## Liefert den Punkt, auf den gezielt wird: die Körpermitte eines Soldaten
## bzw. die Mitte eines Panzers.
static func aim_point_of(target: Node3D) -> Vector3:
	if target is Tank:
		return (target as Tank).get_aim_point()
	return LineOfSight.aim_point_of(target as Soldier)


## Liefert den Radius um [param target], in dem Hindernisse die Schusslinie
## nicht sperren: die eigene Deckung eines Soldaten
## ([method LineOfSight.peek_radius_of]) bzw. der Körper eines Panzers.
static func clear_radius_of(target: Node3D) -> float:
	if target is Tank:
		return (target as Tank).get_bounding_radius()
	return LineOfSight.peek_radius_of(target as Soldier)
