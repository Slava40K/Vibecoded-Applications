class_name SoldierDeadState
extends SoldierState
## Zustand "Gefallen": Der Soldat liegt am Boden, bewegt sich nicht mehr und
## kämpft nicht. Endzustand, es gibt keinen Wechsel heraus.


## Keine Bewegung.
func physics_update(_delta: float) -> Vector3:
	return Vector3.ZERO


## Ein Gefallener liegt.
func get_automatic_stance() -> Stance.Id:
	return Stance.Id.PRONE


## Gefallene kämpfen nicht.
func can_engage() -> bool:
	return false


## Liefert den Zustandsnamen.
func get_state_name() -> String:
	return "Gefallen"
