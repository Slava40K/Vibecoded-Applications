class_name CaptureCounter
extends RefCounted
## Zählt die lebenden Soldaten je Partei in einem Kreis (Einnahmebereich).
##
## Aus [CapturePoint] herausgelöst (Refactoring [b]Extract Class[/b]), damit
## Flagge und Feldquartier ([FieldHQ]) dieselbe Zählung benutzen: waagerechter
## Abstand höchstens der Radius, Höhenunterschied höchstens
## [constant MAX_HEIGHT_DIFFERENCE]. Panzer zählen nicht, nur Soldaten der
## Gruppe [constant SOLDIER_GROUP].
##
## Der Zähler kennt weder Regeln noch Besitzer; was die Zahlen bedeuten,
## entscheidet das Ziel ([ObjectiveZone]), das ihn benutzt.

## Größter Höhenunterschied (m) zum Mittelpunkt, um mitzuzählen.
const MAX_HEIGHT_DIFFERENCE: float = 6.0
## Gruppe, in der alle Soldaten stehen.
const SOLDIER_GROUP: StringName = &"soldiers"

## Anwesende je Partei bei der letzten Zählung.
var _present: Dictionary = { Faction.Id.GERMAN: 0, Faction.Id.SOVIET: 0 }


## Liefert [code]true[/code], wenn [param point] im Kreis mit [param radius]
## um [param center] liegt (waagerecht gemessen) und der Höhenunterschied
## höchstens [constant MAX_HEIGHT_DIFFERENCE] beträgt.
static func is_inside(center: Vector3, radius: float, point: Vector3) -> bool:
	var offset := point - center
	return Vector2(offset.x, offset.z).length() <= radius and absf(offset.y) <= MAX_HEIGHT_DIFFERENCE


## Zählt die lebenden Soldaten je Partei im Kreis mit [param radius] um
## [param center]. [param tree] ist der Szenenbaum, in dem die Soldaten stehen.
func count(tree: SceneTree, center: Vector3, radius: float) -> void:
	var germans := 0
	var soviets := 0
	for node in tree.get_nodes_in_group(SOLDIER_GROUP):
		var soldier := node as Soldier
		if soldier and soldier.is_alive() and is_inside(center, radius, soldier.global_position):
			if soldier.get_faction() == Faction.Id.GERMAN:
				germans += 1
			else:
				soviets += 1
	set_present(germans, soviets)


## Setzt die Anwesenden je Partei von Hand (für Tests und eigene Zählungen).
func set_present(germans: int, soviets: int) -> void:
	_present[Faction.Id.GERMAN] = germans
	_present[Faction.Id.SOVIET] = soviets


## Liefert die Zahl der Anwesenden von [param faction] bei der letzten Zählung.
func get_present(faction: Faction.Id) -> int:
	return _present[faction]
