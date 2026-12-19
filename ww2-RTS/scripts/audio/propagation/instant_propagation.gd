class_name InstantPropagation
extends SoundPropagation
## Schallausbreitung ohne Verzögerung und ohne ferne Schicht.
##
## Für Tests oder als Option "Arcade-Klang" in den Einstellungen.


## Keine Verzögerung.
func get_delay(_distance: float) -> float:
	return 0.0


## Nahe Schicht immer voll.
func get_near_gain_db(_distance: float) -> float:
	return 0.0


## Ferne Schicht nie.
func get_far_gain_db(_distance: float) -> float:
	return SILENT_DB
