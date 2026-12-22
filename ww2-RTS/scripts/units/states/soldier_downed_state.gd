class_name SoldierDownedState
extends SoldierState
## Zustand "Schwer verwundet": Der Soldat liegt am Boden, windet sich vor
## Schmerzen und verblutet nach [constant SoldierHealth.BLEED_OUT_TIME]. Er
## bewegt sich nicht und kämpft nicht. Heraus führen der Tod oder die
## Versorgung durch Sanitäter ([SoldierMedic], [method Soldier.treat]).


## Keine Bewegung; die Zeit bis zum Verbluten läuft.
func physics_update(delta: float) -> Vector3:
	_soldier.bleed(delta)
	return Vector3.ZERO


## Ein schwer Verwundeter liegt.
func get_automatic_stance() -> Stance.Id:
	return Stance.Id.PRONE


## Schwer Verwundete kämpfen nicht.
func can_engage() -> bool:
	return false


## Liefert den Zustandsnamen.
func get_state_name() -> String:
	return "Schwer verwundet"
