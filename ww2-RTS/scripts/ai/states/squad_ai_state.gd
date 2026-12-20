@abstract
class_name SquadAIState
extends RefCounted
## Basisklasse der Zustände einer [SquadAI] (Entwurfsmuster [b]State[/b]).
##
## [method decide] wird einmal je Entscheidungstakt aufgerufen und liefert
## den nächsten Zustand oder [code]null[/code] (bleiben).

## Sekunden im Zustand.
var _time: float = 0.0


## Wird beim Betreten aufgerufen.
func enter(_ai: SquadAI) -> void:
	pass


## Wird beim Verlassen aufgerufen.
func exit(_ai: SquadAI) -> void:
	pass


## Zählt die Zeit im Zustand weiter.
func add_time(seconds: float) -> void:
	_time += seconds


## Liefert die Sekunden im Zustand.
func get_time() -> float:
	return _time


## Entscheidet und liefert den nächsten Zustand oder [code]null[/code].
@abstract func decide(ai: SquadAI) -> SquadAIState


## Liefert den Namen für Anzeige und Prüfung.
@abstract func get_state_name() -> String


## Liefert [code]true[/code], solange der Trupp in diesem Zustand einen Sprung macht.
func is_bounding(_ai: SquadAI) -> bool:
	return false
