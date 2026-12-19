class_name SoldierIdleState
extends SoldierState
## Zustand "Bereit": Der Soldat steht im offenen Gelände an seinem Platz.
##
## Automatische Haltung: stehen. Er dreht sich zur befohlenen Blickrichtung
## (das übernimmt der [Soldier] anhand von [method is_moving]).


## Keine Bewegung.
func physics_update(_delta: float) -> Vector3:
	return Vector3.ZERO


## Im offenen Gelände steht der Soldat.
func get_automatic_stance() -> Stance.Id:
	return Stance.Id.STAND


## Liefert den Zustandsnamen.
func get_state_name() -> String:
	return "Bereit"
