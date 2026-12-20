class_name SoldierHealth
extends RefCounted
## Gesundheitszustand eines Soldaten: gesund, verwundet oder tot.
##
## Ein Treffer ist oft tödlich ([constant LETHAL_CHANCE], seit dem Balancing vom
## 19.12.2026 "insgesamt weniger tödlich" 50 % statt 70 %); sonst
## ist der Soldat verwundet (langsamer, ungenauer). Ein weiterer Treffer tötet.

## Der Soldat wurde verwundet.
signal wounded
## Der Soldat ist gefallen.
signal died

## Mögliche Zustände.
enum Condition {
	HEALTHY,  ## unverletzt
	WOUNDED,  ## verwundet
	DEAD,     ## gefallen
}

## Wahrscheinlichkeit, dass der erste Treffer tödlich ist.
const LETHAL_CHANCE: float = 0.5

## Aktueller Zustand.
var _condition: Condition = Condition.HEALTHY


## Verarbeitet einen Treffer; [param roll] ist eine Zufallszahl von 0 bis 1.
## Liefert den neuen Zustand.
func apply_hit(roll: float) -> Condition:
	match _condition:
		Condition.HEALTHY:
			if roll < LETHAL_CHANCE:
				_change_to(Condition.DEAD)
			else:
				_change_to(Condition.WOUNDED)
		Condition.WOUNDED:
			_change_to(Condition.DEAD)
	return _condition


## Tötet sofort (z. B. Explosion aus nächster Nähe).
func kill() -> void:
	if _condition != Condition.DEAD:
		_change_to(Condition.DEAD)


## Liefert den aktuellen Zustand.
func get_condition() -> Condition:
	return _condition


## Liefert [code]true[/code], solange der Soldat lebt.
func is_alive() -> bool:
	return _condition != Condition.DEAD


## Liefert [code]true[/code], wenn der Soldat verwundet ist.
func is_wounded() -> bool:
	return _condition == Condition.WOUNDED


## Setzt den Zustand und sendet das passende Signal.
func _change_to(next: Condition) -> void:
	_condition = next
	if next == Condition.WOUNDED:
		wounded.emit()
	elif next == Condition.DEAD:
		died.emit()
