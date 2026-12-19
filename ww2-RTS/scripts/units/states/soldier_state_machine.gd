class_name SoldierStateMachine
extends RefCounted
## Hält den aktuellen [SoldierState] eines Soldaten und führt Wechsel durch.
##
## Teil des Entwurfsmusters [b]State[/b]: Die Maschine garantiert, dass bei
## jedem Wechsel [method SoldierState.exit] des alten und
## [method SoldierState.enter] des neuen Zustands aufgerufen werden.

## Der Zustand wurde gewechselt (Observer, z. B. für Fehlersuche oder Oberfläche).
signal state_changed(previous: SoldierState, current: SoldierState)

## Aktueller Zustand (nie [code]null[/code], nachdem [method start] lief).
var _current: SoldierState = null


## Setzt den Anfangszustand [param initial] und betritt ihn.
func start(initial: SoldierState) -> void:
	_current = initial
	_current.enter()


## Wechselt in den Zustand [param next].
func transition_to(next: SoldierState) -> void:
	var previous := _current
	if previous:
		previous.exit()
	_current = next
	_current.enter()
	state_changed.emit(previous, next)


## Liefert den aktuellen Zustand.
func get_current() -> SoldierState:
	return _current
