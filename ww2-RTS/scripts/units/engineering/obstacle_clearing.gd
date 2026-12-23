class_name ObstacleClearing
extends EngineeringWork
## Pioniere räumen Hindernisse: Nach [constant CLEAR_TIME] Sekunden fallen
## alle Bäume, Zäune und der Stacheldraht im Umkreis von [constant CLEAR_RADIUS] Metern
## (freies Schussfeld, freier Weg). Die Wegfindung rechnen die umfallenden
## Objekte selbst neu ([method Destructible.knock_down]).

## Räumzeit in Sekunden.
const CLEAR_TIME: float = 8.0
## Umkreis (m), in dem geräumt wird.
const CLEAR_RADIUS: float = 12.0


## Erzeugt die Räumarbeit für [param squad].
func _init(squad: Squad) -> void:
	super(squad)
	duration = CLEAR_TIME


## Siehe [method EngineeringWork._get_title].
func _get_title() -> String:
	return "Räumen"


## Wirft alle Bäume und Zäune im Umkreis um.
func _complete() -> void:
	for group: StringName in [&"trees", &"fences"]:
		for node in get_tree().get_nodes_in_group(group):
			var object := node as Destructible
			if object == null:
				continue
			var away := object.global_position - global_position
			away.y = 0.0
			if away.length() <= CLEAR_RADIUS:
				object.knock_down(away if away.length() > 0.01 else Vector3.FORWARD)
